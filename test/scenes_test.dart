import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/main.dart';
import 'package:yunxu_learning_hakka/learning.dart';

void main() {
  final scenes = parseScenes(
    File("assets/replies/catalog.json").readAsStringSync(),
  );
  final lessons = {for (final s in scenes) s.title: s.turns};
  final lines = (jsonDecode(
    File('assets/replies/index.json').readAsStringSync(),
  ) as Map).cast<String, Entry>();
  test('兩腔每回合均有原音，複習鍵唯一', () {
    expect(scenes.length, 12);
    expect(scenes.map((s) => s.id).toSet(), hasLength(12));
    expect(scenes.every((s) => s.turns.length == 3), isTrue);
    final ids = <String>{};
    final clips = <String>{};
    for (final a in Accent.values) {
      for (final turn in lessons.values.expand((l) => l)) {
        expect(ids.add(replyKey(a, turn)), isTrue);
        for (final n in [turn.prompt, ...turn.answers]) {
          final k = '${a == Accent.hailu ? 2 : 1}-$n';
          clips.add(k);
          expect(lines[k]!['word'], isNotEmpty);
          expect(File('assets/replies/$k.mp3').lengthSync(), greaterThan(1000));
        }
      }
    }
    expect(ids, hasLength(72));
    for (final a in Accent.values) {
      for (final pair
          in '1-8 5-7 9-10 34-84 69-70 81-82 85-86 79-78 77-78 5-6 81-84 67-8'
              .split(' ')) {
        expect(ids, contains('${a.name}:$pair'));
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
      await t.scrollUntilVisible(find.text(label), 120);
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

  testWidgets('篩選場景，先複習再續練，腔調獨立', (t) async {
    final book = Learning();
    await book.reply('hailu:leave.drive', ReplyRating.natural);
    await book.reply('hailu:85-86', ReplyRating.again);
    await t.pumpWidget(MaterialApp(home: SceneMenu(book, lines, scenes)));
    expect(find.text('今日接話複習'), findsOneWidget);
    await t.tap(find.text('在家'));
    await t.pumpAndSettle();
    expect(find.textContaining('繼續・出門前的叮嚀'), findsOneWidget);
    await t.tap(find.text('四縣腔'));
    await t.pumpAndSettle();
    expect(find.text('推薦・早餐桌上'), findsOneWidget);
  });
  testWidgets('切換示範與交換角色仍只記一次自評', (t) async {
    final book = Learning();
    final log = <String>[];
    final turn = lessons['出門前的叮嚀']!.last;
    await t.pumpWidget(
      MaterialApp(
        home: ReplyLesson(
          title: '出門',
          book: book,
          accent: Accent.hailu,
          turns: [turn],
          lines: lines,
          play: (k) async => log.add(k),
        ),
      ),
    );
    await t.pumpAndSettle();
    for (final label in ['回應 2', '聽參考回答', '換我先說', '聽開場示範', '自然說出來']) {
      await t.scrollUntilVisible(find.text(label), 120);
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(log, ['2-v2-18', '2-v2-18', '2-v2-81', '2-v2-18']);
    expect(book.replies['hailu:leave.cold']!.count, 1);
  });
}
