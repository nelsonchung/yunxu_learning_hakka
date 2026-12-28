import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';

void main() {
  const row = {'seq': 2, 'word': '胞衣', 'definition': '胎盤'};
  late DateTime now;
  late Learning learning;
  setUp(() async {
    now = DateTime(2026, 12, 31, 23, 59);
    learning = Learning(now: () => now);
    await learning.toggle(Accent.hailu, row);
  });
  test('各腔獨立，取消收藏仍保留紀錄，重新加入從頭開始', () async {
    await learning.toggle(Accent.sixian, row);
    expect(learning.cards, hasLength(2));
    final card = learning.cards.first;
    await Future.wait([
      learning.rate(card, Rating.good),
      learning.rate(card, Rating.easy),
    ]);
    expect(learning.history, hasLength(1));
    expect(learning.cards.first.stage, 1);
    await learning.toggle(Accent.sixian, row);
    expect(learning.saved(Accent.sixian, row), isFalse);
    expect(learning.saved(Accent.hailu, row), isTrue);
    expect(learning.history.single.accent, Accent.sixian);
    await learning.toggle(Accent.sixian, row);
    expect(learning.cards.first.stage, 0);
  });
  test('依本機日曆從隔天開始，八次記得後結束', () async {
    expect(learning.cards.single.isDueOn(now), isFalse);
    for (final day in [1, 2, 3, 5, 8, 13, 21, 39]) {
      final card = learning.cards.single;
      now = DateTime(2027, 1, day);
      expect(card.due, now);
      expect(card.isDueOn(now), isTrue);
      await learning.rate(card, Rating.good);
    }
    final finished = learning.cards.single;
    expect(StudyCard.fromMap(finished.toMap()).due, isNull);
    expect(finished.isDueOn(DateTime(2028)), isFalse);
    expect(learning.history, hasLength(8));
    expect(learning.history.first.date, now);
  });
  test('逾期按實際複習日計算，簡單跳級、困難減半、忘記重來', () async {
    now = DateTime(2027, 1, 10, 9);
    expect(learning.cards.single.isDueOn(now), isTrue);
    await learning.rate(learning.cards.single, Rating.easy);
    expect(learning.cards.single.stage, 2);
    expect(learning.cards.single.due, DateTime(2027, 1, 12));
    await learning.rate(learning.cards.single, Rating.hard);
    expect(learning.cards.single.stage, 2);
    expect(learning.cards.single.due, DateTime(2027, 1, 11));
    await learning.rate(learning.cards.single, Rating.forgot);
    expect(learning.cards.single.stage, 0);
    expect(learning.cards.single.due, DateTime(2027, 1, 11));
  });
  test('SQLite 欄位往返保留原文、腔調、進度與自評', () async {
    await learning.rate(learning.cards.single, Rating.good);
    final card = StudyCard.fromMap(learning.cards.single.toMap());
    expect(card.row, row);
    expect(card.stage, 1);
    expect(card.accent, Accent.hailu);
    expect(card.due, DateTime(2027, 1, 1));
    final event = ReviewEvent.fromMap(learning.history.single.toMap());
    expect(event.date, now);
    expect(event.accent, Accent.hailu);
    expect(event.word, '胞衣');
    expect(event.rating, Rating.good);
  });

  test('錯題依腔調、序號及題型分開，重複錯誤移至最前，答對只解除該題', () async {
    final original = learning.cards.single;
    await Future.wait([
      learning.answer(Accent.hailu, row, QuizKind.spelling, false),
      learning.answer(Accent.hailu, row, QuizKind.listening, false),
      learning.answer(Accent.sixian, row, QuizKind.spelling, false),
      learning.answer(Accent.hailu, row, QuizKind.spelling, false),
    ]);
    expect(learning.mistakes, hasLength(3));
    final first = QuizMistake.fromMap(learning.mistakes.first.toMap());
    expect(first.row, row);
    expect(first.misses, 2);
    expect(first.kind, QuizKind.spelling);
    expect(first.accent, Accent.hailu);
    await learning.answer(first.accent, first.row, first.kind, true);
    expect(learning.mistakes, hasLength(2));
    expect(learning.mistakes.first.accent, Accent.sixian);
    expect(learning.mistakes.last.kind, QuizKind.listening);
    expect(learning.attempts, 5);
    expect(learning.correct, 1);
    expect(learning.history, isEmpty);
    expect(learning.cards.single, same(original));
  });

  test('未載入資料庫時寫入失敗，不留下部分成績', () async {
    final book = Learning.persistent();
    await expectLater(
      book.answer(Accent.hailu, row, QuizKind.listening, false),
      throwsStateError,
    );
    expect(book.attempts, 0);
    expect(book.mistakes, isEmpty);
  });

  test('接話自評以本機日曆安排今日、明日、3、7、14 天後', () async {
    for (final (index, days) in [0, 1, 3, 7, 14].indexed) {
      now = DateTime(2026, 12, 31, 23, 59);
      final rating = ReplyRating.values[index];
      await learning.reply('breakfast', rating);
      final reply = learning.replies['breakfast']!;
      expect(reply.rating, rating);
      expect(reply.count, index + 1);
      expect(reply.due, DateTime(2026, 12, 31 + days));
      expect(reply.isDue, days == 0);
      now = reply.due;
      expect(reply.isDue, isTrue);
    }
  });

  test('接話進度依題目獨立，連續自評不影響複習與測驗', () async {
    final card = learning.cards.single;
    await Future.wait([
      learning.reply('a', ReplyRating.again),
      learning.reply('b', ReplyRating.used),
      learning.reply('a', ReplyRating.natural),
    ]);
    expect(learning.replies['a']!.count, 2);
    expect(learning.replies['a']!.rating, ReplyRating.natural);
    expect(learning.replies['b']!.count, 1);
    expect(learning.cards.single, same(card));
    expect(learning.attempts, 0);
    expect(learning.history, isEmpty);
    final book = Learning.persistent();
    await expectLater(book.reply('a', ReplyRating.again), throwsStateError);
    expect(book.replies, isEmpty);
  });
}
