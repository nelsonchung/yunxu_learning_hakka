import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/main.dart';
import 'package:yunxu_learning_hakka/player.dart';

void main() {
  testWidgets('播放設定可儲存腔調、次數與華語偏好', (t) async {
    final book = Learning();
    await t.pumpWidget(MaterialApp(home: PlaybackSettings(book)));
    await t.tap(find.text('四縣腔'));
    await t.tap(find.byTooltip('增加客語重複次數'));
    await t.tap(find.text('朗讀華語釋義'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('儲存設定'));
    await t.tap(find.text('儲存設定'));
    await t.pumpAndSettle();
    expect(book.options.accent, Accent.sixian);
    expect(book.options.repeats, 3);
    expect(book.options.mandarin, false);
    expect(book.history, isEmpty);
  });
  testWidgets('迷你播放器可暫停、切換與關閉', (t) async {
    final pending = Completer<void>();
    final player = Player(
      resolve: (track) async => 'a.mp3',
      sample: (_) => pending.future,
      speak: (_) async {},
      halt: () async {},
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(bottomNavigationBar: MiniPlayer(controller: player)),
      ),
    );
    player.start([
      for (final word in ['甲', '乙'])
        (accent: Accent.hailu, row: <String, Object?>{'word': word}),
    ], const PlayOptions());
    await t.pumpAndSettle();
    expect(find.text('甲'), findsOneWidget);
    for (final tip in ['暫停', '繼續播放', '下一首']) {
      await t.tap(find.byTooltip(tip));
      await t.pumpAndSettle();
    }
    expect(find.text('乙'), findsOneWidget);
    await t.tap(find.byTooltip('關閉播放器'));
    pending.complete();
    await t.pumpAndSettle();
    expect(player.current, isNull);
  });
}
