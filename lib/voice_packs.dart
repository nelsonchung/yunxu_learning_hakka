import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'dictionary.dart';

const _voice = MethodChannel('hakka/voice');

class PackStatus {
  const PackStatus({
    required this.count,
    required this.total,
    this.used = 0,
    this.installed = false,
    this.busy = false,
    this.deleting = false,
    this.completed = 0,
    this.error,
  });
  final int count, total, used, completed;
  final bool installed, busy, deleting;
  final String? error;
}

abstract interface class VoicePackManager implements Listenable {
  Future<void> load();
  String? get loadError;
  bool get ready;
  PackStatus status(Accent accent);
  Future<void> download(Accent accent);
  void pause(Accent accent);
  Future<void> remove(Accent accent);
}

class _Track {
  _Track(this.name, List<dynamic> data)
    : bytes = data[0] as int,
      hash = data[1] as String,
      words = {
        for (final pair in data[2] as List) pair[0] as int: pair[1] as String,
      } {
    if (!RegExp(r'^[a-z0-9-]+\.mp3$').hasMatch(name) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
        bytes <= 0) {
      throw const FormatException('Invalid voice entry');
    }
  }
  final String name, hash;
  final int bytes;
  final Map<int, String> words;
  String get diskName => '$hash-$name';
}

class _Pack {
  _Pack(this.directory, Map<String, dynamic> entries)
    : tracks = {
        for (final e in entries.entries) e.key: _Track(e.key, e.value as List),
      };
  final Directory directory;
  final Map<String, _Track> tracks;
  late final total = tracks.values.fold<int>(0, (n, t) => n + t.bytes);
  final saved = <String>{};
  int used = 0;
  bool busy = false, paused = false, deleting = false;
  String? error;
  HttpClient? client;
  File file(_Track track) => File('${directory.path}/${track.diskName}');

  void accept(_Track track) {
    if (saved.add(track.name)) used += track.bytes;
  }

  Future<void> scan() async {
    saved.clear();
    used = 0;
    if (!await directory.exists()) return;
    // Only files renamed after verification may survive a restart.
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! File) continue;
      final basename = entry.uri.pathSegments.last;
      final track = basename.length > 65
          ? tracks[basename.substring(65)]
          : null;
      if (track != null &&
          track.diskName == basename &&
          await entry.length() == track.bytes) {
        accept(track);
      } else {
        await entry.delete();
      }
    }
  }
}

Future<Directory> _storage() async =>
    Directory((await _voice.invokeMethod<String>('packDirectory'))!);
Future<String> _sha(File f) async =>
    (await _voice.invokeMethod<String>('packSha256', f.path))!;
Future<String> _index() => rootBundle.loadString('assets/voice/packs.json');
Map<Accent, _Pack> _parse((String, String) input) {
  final data = jsonDecode(input.$2) as Map<String, dynamic>;
  return {
    for (final a in Accent.values)
      a: _Pack(Directory('${input.$1}/${a.name}'), data[a.name]),
  };
}

/// Per-accent collections of verified original MP3s. No background download service.
class VoicePacks extends ChangeNotifier implements VoicePackManager {
  VoicePacks({
    this.storage = _storage,
    this.sha = _sha,
    this.index = _index,
    this.base = 'https://hakkadict.moe.edu.tw/static/audio/',
  });
  static final shared = VoicePacks();
  final Future<Directory> Function() storage;
  final Future<String> Function() index;
  final Future<String> Function(File) sha;
  final String base;
  final _packs = <Accent, _Pack>{};
  Future<void>? _loading;
  @override
  String? loadError;
  @override
  bool ready = false;

  @override
  Future<void> load() => ready ? Future.value() : _loading ??= _load();
  Future<void> _load() async {
    loadError = null;
    try {
      final root = await storage();
      final packs = await compute(_parse, (root.path, await index()));
      for (final pack in packs.values) {
        await pack.scan();
      }
      _packs.addAll(packs);
      ready = true;
    } catch (e) {
      loadError = '無法讀取離線語音資料';
      debugPrint('Voice pack load: $e');
    } finally {
      _loading = null;
      notifyListeners();
    }
  }

  @override
  PackStatus status(Accent accent) {
    final p = _packs[accent]!;
    return PackStatus(
      count: p.tracks.length,
      total: p.total,
      used: p.used,
      completed: p.saved.length,
      deleting: p.deleting,
      installed: p.saved.length == p.tracks.length,
      busy: p.busy,
      error: p.error,
    );
  }

  List<String> available(Accent accent, Entry row) {
    if (!ready) return const [];
    final p = _packs[accent]!;
    if (p.deleting) return const [];
    final names = (row['audio'] as String? ?? '').trim().split(RegExp(r'\s+'));
    return [for (final raw in names) raw.endsWith('.mp3') ? raw : '$raw.mp3']
        .where(
          (name) =>
              p.saved.contains(name) &&
              p.tracks[name]!.words[row['seq']] == row['word'],
        )
        .toList();
  }

  Future<String> playbackPath(Accent accent, String name) async {
    final p = _packs[accent]!;
    final t = p.tracks[name]!;
    final file = p.file(t);
    if (!p.saved.contains(name) || p.deleting) throw StateError('未下載');
    if (!await file.exists() || await sha(file) != t.hash) {
      if (await file.exists()) await file.delete();
      if (p.saved.remove(name)) p.used -= t.bytes;
      p.error = '音檔無法使用，請重新下載';
      notifyListeners();
      throw const FormatException('Invalid local recording');
    }
    return file.path;
  }

  @override
  void pause(Accent accent) {
    final p = _packs[accent];
    if (p == null || !p.busy || p.deleting) return;
    p.paused = true;
    p.client?.close(force: true);
  }

  @override
  Future<void> remove(Accent accent) async {
    final p = _packs[accent]!;
    if (p.busy) return;
    p.busy = p.deleting = true;
    p.error = null;
    notifyListeners();
    try {
      if (await p.directory.exists()) await p.directory.delete(recursive: true);
      p.saved.clear();
      p.used = 0;
    } catch (_) {
      p.error = '未能完全刪除，請重試';
      try {
        await p.scan();
      } on FileSystemException {
        loadError = '無法讀取儲存空間';
        ready = false;
      }
    } finally {
      p.busy = p.deleting = false;
      notifyListeners();
    }
  }

  @override
  Future<void> download(Accent accent) async {
    final p = _packs[accent]!;
    if (p.busy || p.saved.length == p.tracks.length) return;
    p.busy = true;
    p.paused = false;
    p.error = null;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    p.client = client;
    notifyListeners();
    final update = Stopwatch()..start();
    var skipped = 0;
    try {
      await p.directory.create(recursive: true);
      for (final t in p.tracks.values) {
        if (p.paused) break;
        if (p.saved.contains(t.name)) continue;
        if (await _fetchWithRetry(client, p, t)) {
          p.accept(t);
        } else if (!p.paused) {
          skipped++;
        }
        if (update.elapsedMilliseconds > 300) {
          notifyListeners();
          update.reset();
        }
      }
      if (skipped > 0) p.error = '$skipped 份原音缺檔或內容變更，已保留驗證成功的檔案。';
    } catch (e) {
      if (!p.paused) {
        p.error = e is FileSystemException || e is PlatformException
            ? '儲存失敗，請檢查可用空間後重試。'
            : '連線中斷或來源暫時無法使用，請稍後重試。';
      }
    } finally {
      client.close(force: true);
      p.client = null;
      p.busy = false;
      notifyListeners();
    }
  }

  // Only retry transient connection failures. HTTP rejections stop the batch.
  Future<bool> _fetchWithRetry(HttpClient client, _Pack p, _Track track) async {
    for (var attempt = 0; !p.paused; attempt++) {
      try {
        return await _fetch(client, p, track);
      } catch (error) {
        if (p.paused) return false;
        if (attempt >= 2 ||
            (error is! SocketException && error is! TimeoutException)) {
          rethrow;
        }
        await Future<void>.delayed(Duration(seconds: 1 << attempt));
      }
    }
    return false;
  }

  Future<bool> _fetch(HttpClient client, _Pack p, _Track t) async {
    const timeout = Duration(seconds: 20);
    final request = await client
        .getUrl(Uri.parse('$base${t.name}'))
        .timeout(timeout);
    request.followRedirects = false;
    final response = await request.close().timeout(timeout);
    if (response.statusCode == 404) {
      await response.drain<void>().timeout(timeout);
      return false;
    }
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      if (p.paused || bytes.length + chunk.length > t.bytes) return false;
      bytes.add(chunk);
    }
    if (p.paused || bytes.length != t.bytes) return false;
    final file = p.file(t);
    final part = File('${file.path}.part');
    try {
      await part.writeAsBytes(bytes.takeBytes());
      if (p.paused || await sha(part) != t.hash) return false;
      await part.rename(file.path);
      return true;
    } finally {
      if (await part.exists()) await part.delete();
    }
  }
}
