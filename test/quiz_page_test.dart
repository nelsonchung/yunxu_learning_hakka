import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/main.dart';
import 'package:yunxu_learning_hakka/quiz.dart';

void main() {
  const row = {
    'seq': 1,
    'word': '多謝',
    'pronunciation': 'do53 cia33',
    'definition': '謝謝',
  };
  const choices = ['do53 cia33', 'ab5 er55', 'a31 ba33', 'da11 ga22'];
  testWidgets('拼音錯題重練答對移出且不改單字卡進度', (t) async {
    final book = Learning();
    await book.answer(Accent.hailu, row, QuizKind.spelling, false);
    await t.pumpWidget(
      MaterialApp(
        home: QuizHub(
          book: book,
          pool: (_) async => [
            row,
            for (var i = 1; i < 4; i++)
              {'seq': i + 1, 'word': '字$i', 'pronunciation': choices[i]},
          ],
        ),
      ),
    );
    Future<void> tap(String s) async {
      await t.ensureVisible(find.text(s));
      await t.tap(find.text(s));
      await t.pumpAndSettle();
    }

    await tap('重練拼音練習');
    await tap(choices.first);
    expect(book.mistakes, isEmpty);
    expect(book.history, isEmpty);
    await tap('查看成績');
    expect(find.text('答對 1 / 1 題'), findsOneWidget);
    await tap('返回每日練習');
    expect(find.text('錯題複習 · 0 題'), findsOneWidget);
  });
  testWidgets('聽完才能選答案，答錯後顯示正解且不重複計分', (t) async {
    final book = Learning();
    const channel = MethodChannel('hakka/voice');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'sample');
      expect(call.arguments, '/sample.mp3');
      return null;
    });
    await t.pumpWidget(
      MaterialApp(
        home: QuizRound(
          book: book,
          accent: Accent.hailu,
          questions: const [
            Question(
              row: row,
              kind: QuizKind.listening,
              file: 'sample.mp3',
              choices: ['多謝', '鴨仔', '斑鳩', '魚'],
              answer: '多謝',
            ),
          ],
          path: (_) async => '/sample.mp3',
        ),
      ),
    );
    await t.tap(find.text('鴨仔'));
    expect(book.attempts, 0);
    await t.tap(find.text('播放原音'));
    await t.pumpAndSettle();
    await t.tap(find.text('鴨仔'));
    await t.pumpAndSettle();
    await t.tap(find.text('多謝'));
    expect(book.attempts, 1);
    expect(book.mistakes.single.kind, QuizKind.listening);
    expect(find.textContaining('正解是'), findsOneWidget);
  });
}
