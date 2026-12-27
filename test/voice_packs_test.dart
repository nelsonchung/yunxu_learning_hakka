import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/voice_packs.dart';

void main() {
  const a = Accent.hailu;
  const b = Accent.sixian;
  const row = {'seq': 20, 'audio': 'first　second.mp3　', 'word': '詞'};
  final hash = 'a' * 64;
  final track = [
    3,
    hash,
    [
      [20, '詞'],
    ],
  ];
  late HttpServer server;
  late Directory root;
  late VoicePacks packs;
  final calls = <String>[];
  final errors = <String, int>{};
  final contents = <String, String>{};
  Future<void> Function(String)? onRequest;

  VoicePacks create() => VoicePacks(
    storage: () async => root,
    index: () async => jsonEncode({
      'hailu': {'first.mp3': track, 'second.mp3': track},
      'sixian': {'other.mp3': track},
    }),
    base: 'http://127.0.0.1:${server.port}/',
    sha: (file) async => (await file.readAsString()) == 'mp3' ? hash : 'b' * 64,
  );
  setUp(() async {
    calls.clear();
    errors.clear();
    contents.clear();
    onRequest = null;
    root = await Directory.systemTemp.createTemp('voice-packs-test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final name = request.uri.pathSegments.last;
      calls.add(name);
      await onRequest?.call(name);
      request.response.statusCode = errors[name] ?? 200;
      request.response.write(contents[name] ?? 'mp3');
      await request.response.close();
    });
    packs = create();
    await Future.wait([packs.load(), packs.load()]);
    expect(packs.ready, isTrue);
  });
  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  test('正式索引可載入，顯示額外下載量，未要求下載前不發送請求', () async {
    final report = jsonDecode(
      await File('hakka-poc/reports/voice_packs.json').readAsString(),
    );
    final actual = VoicePacks(
      storage: () async => root,
      index: () => File('assets/voice/packs.json').readAsString(),
      base: 'http://127.0.0.1:${server.port}/',
    );
    await actual.load();
    expect(actual.ready, isTrue);
    for (final accent in Accent.values) {
      final row = report['accents'][accent.name];
      final status = actual.status(accent);
      expect(status.count, row['downloads']);
      expect(status.total, row['download_bytes']);
      expect(status.used, 0);
    }
    expect(calls, isEmpty);
  });
  test('兩腔獨立、同詞多音、重開自動恢復與刪除', () async {
    await Future.wait([
      packs.download(a),
      packs.download(b),
      packs.download(a),
    ]);
    expect(calls, hasLength(3));
    expect(packs.status(a).installed, isTrue);
    expect(packs.status(a).used, 6);
    expect(packs.available(a, row), ['first.mp3', 'second.mp3']);
    expect(packs.available(b, row), isEmpty);
    expect(packs.available(a, {...row, 'seq': 1}), isEmpty);
    expect(packs.available(a, {...row, 'word': '其他'}), isEmpty);
    final path = await packs.playbackPath(a, 'first.mp3');
    expect(await File(path).readAsString(), 'mp3');
    packs = create();
    await packs.load();
    expect(packs.status(a).used, 6);
    await packs.remove(a);
    expect(packs.status(a).used, 0);
    expect(await File(path).exists(), isFalse);
    expect(packs.status(b).used, 3);
    expect(packs.available(a, row), isEmpty);
  });

  test('404 與雜湊不符不落地，重試只取未完成的原音', () async {
    errors['first.mp3'] = 404;
    contents['second.mp3'] = 'bad';
    await packs.download(a);
    expect(packs.status(a).used, 0);
    expect(Directory('${root.path}/hailu').listSync(), isEmpty);
    contents.clear();
    await packs.download(a);
    expect(packs.status(a).used, 3);
    expect(packs.status(a).error, isNotNull);
    expect(packs.available(a, row), ['second.mp3']);
    errors.clear();
    calls.clear();
    await packs.download(a);
    expect(calls, ['first.mp3']);
    expect(packs.status(a).installed, isTrue);
  });

  test('暫停不留下半個檔案，離線重開後續傳', () async {
    final waiting = Completer<void>();
    final done = Completer<void>();
    onRequest = (name) async {
      if (name == 'second.mp3') {
        waiting.complete();
        await done.future;
      }
    };
    final task = packs.download(a);
    await waiting.future;
    packs.pause(a);
    done.complete();
    await task;
    expect(packs.status(a).busy, isFalse);
    expect(packs.status(a).error, isNull);
    expect(packs.status(a).used, 3);
    final part = File('${root.path}/hailu/leftover.part');
    await part.writeAsString('bad');
    packs = create();
    await packs.load();
    expect(await part.exists(), isFalse);
    expect(packs.available(a, row), ['first.mp3']);
    calls.clear();
    onRequest = null;
    await packs.download(a);
    expect(calls, ['second.mp3']);
    expect(packs.status(a).installed, isTrue);
  });

  test('回應限流時停止請求，無法播放損壞的音檔', () async {
    errors['first.mp3'] = 429;
    await packs.download(a);
    expect(calls, ['first.mp3']);
    expect(packs.status(a).error, isNotNull);
    errors.clear();
    await packs.download(a);
    final file = File(await packs.playbackPath(a, 'first.mp3'));
    await file.writeAsString('bad');
    await expectLater(
      packs.playbackPath(a, 'first.mp3'),
      throwsFormatException,
    );
    expect(packs.available(a, row), ['second.mp3']);
    expect(packs.status(a).used, 3);
  });

  test('單詞按需下載共用請求，離線重開後可播放，整包續傳不重抓', () async {
    expect(packs.supports(a, row), isTrue);
    expect(packs.supports(b, row), isFalse);
    expect(await packs.ensureWord(b, row), isNull);
    expect(await packs.ensureWord(a, {...row, 'seq': 88}), isNull);
    expect(calls, isEmpty);
    final paths = await Future.wait([
      packs.ensureWord(a, row),
      packs.ensureWord(a, row),
    ]);
    expect(paths[0], isNotNull);
    expect(paths[1], paths[0]);
    expect(calls, ['first.mp3']);
    expect(packs.status(a).used, 3);
    packs = create();
    expect(await packs.ensureWord(a, row), paths[0]);
    expect(calls, ['first.mp3']);
    await packs.download(a);
    expect(calls, ['first.mp3', 'second.mp3']);
  });

  test('快取損壞會重新取得，不可用的音檔不會寫入', () async {
    final path = await packs.ensureWord(a, row);
    await File(path!).writeAsString('bad');
    contents['first.mp3'] = 'bad';
    errors['second.mp3'] = 404;
    await expectLater(packs.ensureWord(a, row), throwsA(isA<HttpException>()));
    expect(packs.status(a).used, 0);
    expect(Directory('${root.path}/hailu').listSync(), isEmpty);
    contents.clear();
    expect(await packs.ensureWord(a, row), path);
  });

  test('單詞與整包同時請求只取一次', () async {
    final waiting = Completer<void>();
    final release = Completer<void>();
    onRequest = (name) async {
      if (name == 'first.mp3') {
        waiting.complete();
        await release.future;
      }
    };
    final batch = packs.download(a);
    await waiting.future;
    final single = packs.ensureWord(a, row);
    release.complete();
    await batch;
    expect(await single, isNotNull);
    expect(calls, ['first.mp3', 'second.mp3']);
    expect(packs.status(a).used, 6);
  });

  test('刪除中斷單詞下載，不會重建已移除的檔案', () async {
    final waiting = Completer<void>();
    final release = Completer<void>();
    onRequest = (name) async {
      waiting.complete();
      await release.future;
    };
    final single = expectLater(
      packs.ensureWord(a, row),
      throwsA(isA<Exception>()),
    );
    await waiting.future;
    final deletion = packs.remove(a);
    release.complete();
    await Future.wait([single, deletion]);
    expect(packs.status(a).used, 0);
    expect(await Directory('${root.path}/hailu').exists(), isFalse);
  });
}
