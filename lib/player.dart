import 'dart:async';

import 'package:flutter/foundation.dart';

import 'dictionary.dart';

typedef Track = ({Accent accent, Entry row});

class PlayOptions {
  const PlayOptions({
    this.repeats = 2,
    this.gap = 2,
    this.interval = 3,
    this.mandarin = true,
    this.mandarinFirst = false,
    this.shuffle = false,
    this.loop = false,
    this.accent = Accent.hailu,
  });

  final int repeats, gap, interval;
  final bool mandarin, mandarinFirst, shuffle, loop;
  final Accent accent;

  Map<String, dynamic> toMap() => {
    'repeats': repeats,
    'gap': gap,
    'interval': interval,
    'mandarin': mandarin,
    'mandarinFirst': mandarinFirst,
    'shuffle': shuffle,
    'loop': loop,
    'accent': accent.name,
  };

  factory PlayOptions.fromMap(Map<String, dynamic> data) {
    int number(String key, int fallback) {
      final n = data[key];
      return n is int && n >= (key == 'repeats' ? 1 : 0) ? n : fallback;
    }

    return PlayOptions(
      repeats: number('repeats', 2),
      gap: number('gap', 2),
      interval: number('interval', 3),
      mandarin: data['mandarin'] != false,
      mandarinFirst: data['mandarinFirst'] == true,
      shuffle: data['shuffle'] == true,
      loop: data['loop'] == true,
      accent: data['accent'] == Accent.sixian.name
          ? Accent.sixian
          : Accent.hailu,
    );
  }
}

String _firstMeaning(Entry row) => (row['definition'] as String? ?? '')
    .trim()
    .replaceFirst(RegExp(r'^(?:[0-9０-９]+[.．、]|[（(][0-9０-９]+[）)])\s*'), '')
    .split(RegExp(r'[。！？\r\n]'))
    .first
    .trim();

class Player extends ChangeNotifier {
  Player({
    required this.resolve,
    required this.sample,
    required this.speak,
    required this.halt,
  });
  final Future<String?> Function(Track) resolve;
  final Future<void> Function(String) sample, speak;
  final Future<void> Function() halt;

  List<Track> _tracks = [];
  PlayOptions _options = const PlayOptions();
  int _index = 0;
  bool _paused = false, _finished = false, _canSpeak = true;
  String _status = '';
  String? _warning;
  Track? get current => _tracks.isEmpty ? null : _tracks[_index];
  int get index => _index;
  int get length => _tracks.length;
  bool get paused => _paused;
  bool get finished => _finished;
  String get status => _status;
  String? get warning => _warning;

  // Old callbacks can finish even after a native stop or an in-flight download.
  int _generation = 0;
  bool _audible = false;
  Future<void>? _silence;
  Timer? _timer;
  Completer<void>? _waiting;

  void _cancel() {
    _generation++;
    _timer?.cancel();
    _waiting?.complete();
    _waiting = null;
    if (_audible) {
      _audible = false;
      _silence = Future.sync(halt).catchError((Object e) {
        debugPrint('Playback stop failed: $e');
      });
    }
  }

  void start(List<Track> tracks, PlayOptions options, {bool single = false}) {
    _cancel();
    _tracks = single ? tracks.take(1).toList() : tracks.toList();
    _options = single
        ? const PlayOptions(mandarin: false, repeats: 1)
        : options;
    if (_options.shuffle) _tracks.shuffle();
    _index = 0;
    _warning = null;
    _canSpeak = true;
    if (_tracks.isEmpty) {
      _finish('沒有可播放的詞目');
      return;
    }
    _begin();
  }

  void _begin() {
    _paused = _finished = false;
    _status = '準備播放';
    final token = _generation;
    notifyListeners();
    unawaited(_play(token));
  }

  void _finish([String? message]) {
    _paused = false;
    _finished = true;
    _status = '播放完畢';
    if (message != null) _warning = message;
    notifyListeners();
  }

  void pause() {
    if (current == null || _paused || _finished) return;
    _cancel();
    _paused = true;
    _status = '已暫停';
    notifyListeners();
  }

  void resume() {
    if (current == null || !(_paused || _finished)) return;
    if (_finished) {
      _index = 0;
      _warning = null;
      _canSpeak = true;
    }
    _begin();
  }

  void next() => _move(1);
  void previous() => _move(-1);

  void _move(int delta) {
    if (current == null) return;
    _cancel();
    final target = index + delta;
    if (target >= length && !_options.loop) {
      _finish();
      return;
    }
    _index = _options.loop ? target % length : target.clamp(0, length - 1);
    _begin();
  }

  void stop() {
    _cancel();
    _tracks = [];
    _index = 0;
    _paused = _finished = false;
    _status = '';
    _warning = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  Future<void> _wait(int seconds) {
    final done = _waiting = Completer<void>();
    _timer = Timer(Duration(seconds: seconds), () {
      _waiting = null;
      done.complete();
    });
    return done.future;
  }

  Future<void> _play(int token) async {
    if (_silence != null) await _silence;
    if (token != _generation) return;
    _silence = null;
    var skipped = 0;
    while (token == _generation) {
      final track = current!;
      try {
        _status = '讀取原音';
        notifyListeners();
        if (token != _generation) return;
        final path = await resolve(track);
        if (token != _generation) return;
        if (path == null) {
          _warning = '此詞沒有可播放的原音';
          skipped++;
        } else {
          await _word(token, track, path);
          if (token != _generation) return;
          skipped = 0;
        }
      } catch (_) {
        if (token != _generation) return;
        _audible = false;
        _warning = '原音讀取或播放失敗，請檢查網路與語音包';
        skipped++;
      }
      if (skipped >= length || (!_options.loop && index == length - 1)) {
        _finish();
        return;
      }
      // A zero-length timer still yields to controls when looping.
      if (skipped == 0) {
        _status = '等待下一詞';
        notifyListeners();
        if (token != _generation) return;
        await _wait(_options.interval);
        if (token != _generation) return;
      }
      _index = (index + 1) % length;
    }
  }

  Future<void> _word(int token, Track track, String path) async {
    final text = _options.mandarin && _canSpeak ? _firstMeaning(track.row) : '';
    final parts = List.filled(_options.repeats, false, growable: true);
    if (text.isNotEmpty) parts.insert(_options.mandarinFirst ? 0 : 1, true);
    for (final (i, chinese) in parts.indexed) {
      if (i > 0 && _options.gap > 0) {
        _status = '播放間隔';
        notifyListeners();
        if (token != _generation) return;
        await _wait(_options.gap);
        if (token != _generation) return;
      }
      _status = chinese ? '華語釋義' : track.accent.label;
      notifyListeners();
      if (token != _generation) return;
      _audible = true;
      try {
        if (chinese) {
          await speak(text);
        } else {
          await sample(path);
        }
      } catch (_) {
        if (token != _generation) return;
        if (!chinese) rethrow;
        _canSpeak = false;
        _warning = '無法使用華語語音，改播客語';
      } finally {
        if (token == _generation) _audible = false;
      }
      if (token != _generation) return;
    }
  }
}
