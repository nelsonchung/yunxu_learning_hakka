import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/main.dart';
import 'package:yunxu_learning_hakka/learning.dart';

void main() {
  final lines = (jsonDecode(
    File('assets/replies/index.json').readAsStringSync(),
  ) as Map).cast<String, Entry>();
  test('兩腔每回合均有原音，複習鍵唯一', () {
    final ids = <String>{};
    final clips = <String>{};
    for (final a in Accent.values) {
      for (final turn in lessons.values.expand((l) => l)) {
        expect(ids.add(replyKey(a, turn)), isTrue);
        for (final n in [turn.prompt, turn.answer]) {
          final k = '${a == Accent.hailu ? 2 : 1}-$n';
          clips.add(k);
          expect(lines[k]!['word'], isNotEmpty);
          expect(File('assets/replies/$k.mp3').lengthSync(), greaterThan(1000));
        }
      }
    }
    expect(clips, lines.keys.toSet());
  });
  testWidgets('先聽再說、逐步提示、參考回答及自評', (t) async {
    final book = Learning();
    final log = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: ReplyLesson(
          title: '早餐',
          book: book,
          accent: Accent.hailu,
          turns: [lessons.values.first.first],
          lines: lines,
          play: (k) async => log.add(k),
        ),
      ),
    );
    await t.pump();
    expect(log, ['2-1']);
    expect(find.textContaining('吃早餐了沒'), findsNothing);
    expect(find.textContaining('5 秒'), findsOneWidget);
    for (final label in ['看華語提示', '提示第一個字', '顯示完整接話', '聽參考回答', '需要提示']) {
      await t.ensureVisible(find.text(label));
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(log, ['2-1', '2-8']);
    expect(book.replies.values.single.rating, ReplyRating.hint);
    expect(find.text('返回家庭接話'), findsOneWidget);
  });
  testWidgets('四縣腔五秒後自動示範，再留五秒', (t) async {
    final log = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: ReplyLesson(
          title: '早餐',
          book: Learning(),
          accent: Accent.sixian,
          turns: lessons.values.first,
          lines: lines,
          play: (k) async => log.add(k),
        ),
      ),
    );
    await t.pump();
    await t.tap(find.text('留白後自動播放參考回答'));
    await t.pump(const Duration(seconds: 4));
    expect(log, ['1-1']);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(log, ['1-1', '1-8']);
    expect(find.textContaining('5 秒'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
