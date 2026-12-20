import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/main.dart';

void main() {
  const row = {
    'seq': 2,
    'word': '胞衣',
    'definition': '胎盤',
    'pronunciation': 'bau53 rhi53',
  };
  testWidgets('收藏、提前練習、自評、紀錄與取消收藏', (tester) async {
    final book = Learning();
    await tester.pumpWidget(
      HakkaApp(learning: book, lookup: (a, q, o) async => [row]),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('字庫搜尋');
    await tester.tap(find.byTooltip('加入收藏'));
    await tester.pumpAndSettle();
    await tap('單字列表');
    await tap('胞衣');
    expect(find.text('胎盤'), findsNothing);
    await tap('翻面看答案');
    expect(find.text('胎盤'), findsOneWidget);
    await tap('記得');
    expect(book.cards.single.stage, 1);
    await tap('紀錄');
    expect(find.text('記得'), findsOneWidget);
    await tap('單字列表');
    await tester.tap(find.byTooltip('取消收藏'));
    await tester.pumpAndSettle();
    expect(book.cards, isEmpty);
    expect(book.history, hasLength(1));
  });
  testWidgets('今日複習只列出到期卡，自評後移出', (tester) async {
    var now = DateTime.now().subtract(const Duration(days: 3));
    final book = Learning(now: () => now);
    await book.toggle(Accent.hailu, row);
    now = DateTime.now();
    await book.toggle(Accent.sixian, row);
    await tester.pumpWidget(
      HakkaApp(learning: book, lookup: (a, q, o) async => []),
    );
    await tester.pumpAndSettle();
    expect(find.text('待複習 1 張'), findsOneWidget);
    for (final label in ['開始複習', '翻面看答案', '忘記']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(find.text('待複習 0 張'), findsOneWidget);
    expect(book.history.single.accent, Accent.hailu);
  });
}
