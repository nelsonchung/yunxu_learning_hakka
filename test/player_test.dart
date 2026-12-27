import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/player.dart';

void main() {
  const a = (
    accent: Accent.hailu,
    row: <String, Object?>{'word': '甲', 'definition': '1.第一。　2.次義。'},
  );
  const b = (
    accent: Accent.sixian,
    row: <String, Object?>{'word': '乙', 'definition': '第二。'},
  );
  const once = PlayOptions(repeats: 1, mandarin: false, interval: 0, gap: 0);
  final calls = <String>[];
  late Future<String?> Function(Track) resolve;
  late Future<void> Function(String) sample;
  late Future<void> Function(String) speak;
  late Player player;
  setUp(() {
    calls.clear();
    resolve = (t) async => t.row['word'] as String;
    sample = (s) async {
      calls.add(s);
    };
    speak = (s) async {
      calls.add(s);
    };
    player = Player(
      resolve: (t) => resolve(t),
      sample: (s) => sample(s),
      speak: (s) => speak(s),
      halt: () async {
        calls.add('halt');
      },
    );
  });
  tearDown(() => player.dispose());
  test('設定序列化與舊版預設', () {
    const options = PlayOptions(
      mandarinFirst: true,
      shuffle: true,
      loop: true,
      accent: Accent.sixian,
    );
    expect(PlayOptions.fromMap(options.toMap()).toMap(), options.toMap());
    expect(
      PlayOptions.fromMap({'repeats': 0, 'interval': -2}).toMap(),
      const PlayOptions().toMap(),
    );
  });
  testWidgets('預設客華客、第一個句義、間隔與播畢重播', (t) async {
    player.start([a, b], const PlayOptions());
    await t.pump();
    expect(calls, ['甲']);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    expect(calls, ['甲', '第一', '甲']);
    await t.pump(const Duration(seconds: 3));
    expect(player.current, b);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    expect(calls, ['甲', '第一', '甲', '乙', '第二', '乙']);
    expect(player.finished, isTrue);
    player.resume();
    await t.pump();
    expect(calls.last, '甲');
    player.stop();
    await t.pump(const Duration(seconds: 10));
    expect(calls, hasLength(7));
    expect(player.current, isNull);
  });
  testWidgets('華語優先，系統語音缺少仍可連續播放；單詞只播放客語一次', (t) async {
    speak = (s) async {
      calls.add(s);
      throw StateError('unavailable');
    };
    player.start([
      a,
      b,
    ], const PlayOptions(mandarinFirst: true, interval: 0, gap: 0));
    await t.pump();
    await t.pump(Duration.zero);
    expect(calls, ['第一', '甲', '甲', '乙', '乙']);
    expect(player.warning, contains('華語'));
    player.start([a], const PlayOptions(loop: true), single: true);
    await t.pump();
    expect(calls, hasLength(6));
    expect(player.finished, isTrue);
  });
  testWidgets('循環遇到全數缺檔或失敗會結束', (t) async {
    resolve = (track) async {
      if (track == a) return null;
      throw StateError('offline');
    };
    player.start([a, b], const PlayOptions(loop: true));
    await t.pump();
    expect(player.finished, isTrue);
    expect(player.warning, isNotNull);
    expect(calls, isEmpty);
  });
  testWidgets('暫停與快速切換不允許舊的下載或播音回呼繼續', (t) async {
    final load = Completer<String?>();
    final playing = Completer<void>();
    resolve = (track) => load.future;
    player.start([a, b], once);
    await t.pump();
    player.pause();
    resolve = (track) async => track.row['word'] as String;
    load.complete('stale');
    await t.pump();
    expect(calls, isEmpty);
    expect(player.paused, isTrue);
    sample = (s) async {
      calls.add(s);
      if (s == '甲') await playing.future;
    };
    player.resume();
    await t.pump();
    player.next();
    await t.pump();
    playing.complete();
    await t.pump();
    expect(calls, ['甲', 'halt', '乙']);
    expect(player.finished, isTrue);
    player.previous();
    await t.pump();
    expect(player.current, a);
    player.stop();
    await t.pump();
  });
  testWidgets('隨機不改原清單，循環可停止', (t) async {
    final source = [a, b];
    player.start(
      source,
      const PlayOptions(
        loop: true,
        shuffle: true,
        interval: 1,
        mandarin: false,
        repeats: 1,
      ),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(calls, unorderedEquals(['甲', '乙']));
    await t.pump(const Duration(seconds: 1));
    expect(calls.last, calls.first);
    expect(source, [a, b]);
    player.stop();
    await t.pump();
  });
}
