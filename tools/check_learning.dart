import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/player.dart';

// Run only as a standalone native Flutter target. All writes use a fresh folder.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final temp = await Directory.systemTemp.createTemp('hakka-check-');
  var result = 1;
  try {
    await databaseFactory.setDatabasesPath(temp.path);
    final dictionary = Dictionary();
    final book = Learning.persistent();
    await book.load();
    await book.setOptions(
      const PlayOptions(accent: Accent.sixian, repeats: 3, mandarinFirst: true),
    );
    for (final accent in Accent.values) {
      final row = (await dictionary.search(accent, '胞衣', 0)).first;
      if (row['word'] != '胞衣') throw StateError('詞庫查詢失敗');
      await book.toggle(accent, row);
    }
    await book.rate(book.cards.first, Rating.good);
    final row = book.cards.firstWhere((c) => c.accent == Accent.hailu).row;
    await book.answer(Accent.hailu, row, QuizKind.listening, false);
    await book.answer(Accent.hailu, row, QuizKind.spelling, false);
    await book.answer(Accent.hailu, row, QuizKind.listening, true);
    await book.answer(Accent.hailu, row, QuizKind.spelling, false);
    await book.reply('a', ReplyRating.again);
    await book.reply('a', ReplyRating.natural);
    await book.reply('b', ReplyRating.hint);
    final due = book.replies['a']!.due;
    await (await openDatabase('learning.db')).close();
    final restored = Learning.persistent();
    await restored.load();
    if (restored.replies.length != 2 ||
        restored.replies['a']!.rating != ReplyRating.natural ||
        restored.replies['a']!.due != due ||
        restored.replies['a']!.count != 2 ||
        restored.replies['b']!.rating != ReplyRating.hint) {
      throw StateError('接話進度不一致');
    }
    if (restored.options.accent != Accent.sixian ||
        restored.options.repeats != 3 ||
        !restored.options.mandarinFirst) {
      throw StateError('播放設定不一致');
    }
    if (restored.attempts != 4 ||
        restored.correct != 1 ||
        restored.mistakes.single.kind != QuizKind.spelling ||
        restored.mistakes.single.misses != 2 ||
        restored.mistakes.single.row['word'] != '胞衣') {
      throw StateError('測驗成績或錯題不一致');
    }
    if (restored.cards.length != 2 ||
        restored.cards.first.stage != 1 ||
        restored.cards.last.stage != 0 ||
        restored.history.single.rating != Rating.good) {
      throw StateError('學習紀錄不一致');
    }
    stdout.writeln('PASS: native dictionary lookup and learning.db reopen');
    result = 0;
  } catch (error, stack) {
    stderr.writeln('$error\n$stack');
  } finally {
    await temp.delete(recursive: true);
  }
  exit(result);
}
