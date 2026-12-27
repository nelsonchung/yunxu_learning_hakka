import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/quiz.dart';

void main() {
  Entry entry(int seq, String word, String sound) => {
    'seq': seq,
    'word': word,
    'pronunciation': sound,
  };
  final pool = [
    entry(1, '多謝', 'do53 cia11　'),
    entry(2, '謝謝', 'do53 cia11'),
    entry(3, '阿爸', 'a53 ba11'),
    entry(4, '阿婆', 'a53 po55'),
    entry(5, '茶米', 'ca55 mi24'),
    entry(6, '缺音', ''),
    entry(7, '又讀', 'hi55　又讀hi11'),
    entry(8, '多音', 'da55'),
    entry(9, '多音', 'da11'),
  ];
  test('聽力只用可播放原音，排除同音選項與多音詞', () {
    final quiz = makeQuiz(
      pool,
      QuizKind.listening,
      (row) => row['seq'] == 1 ? 'sample.mp3' : null,
      random: Random(7),
    );
    final q = quiz.single;
    expect(q.file, 'sample.mp3');
    expect(q.answer, '多謝');
    expect(q.choices, unorderedEquals(['多謝', '阿爸', '阿婆', '茶米']));
    expect(makeQuiz(pool, QuizKind.listening, (_) => null), isEmpty);
    expect(
      makeQuiz(pool, QuizKind.listening, (row) => '${row["seq"]}.mp3'),
      hasLength(4),
    );
  });
  test('拼音僅使用單一數字調值音讀，保留原文且不需音檔', () {
    final quiz = makeQuiz(pool, QuizKind.spelling, (_) => fail('不應讀取音檔'));
    expect(quiz, hasLength(5));
    for (final q in quiz) {
      expect(
        q.choices,
        unorderedEquals(['do53 cia11', 'a53 ba11', 'a53 po55', 'ca55 mi24']),
      );
      expect(q.answer, (q.row['pronunciation'] as String).trim());
      expect(q.file, isNull);
    }
    expect(pool.first['pronunciation'], 'do53 cia11　');
  });
  test('錯題只出指定序號與詞目，其他同腔詞可作選項', () {
    final quiz = makeQuiz(
      pool,
      QuizKind.spelling,
      (_) => null,
      mistakes: [pool[2], entry(4, '詞庫已變動', 'a53 po55')],
    );
    expect(quiz.single.row['seq'], 3);
    expect(quiz.single.choices.toSet(), hasLength(4));
    expect(
      makeQuiz(pool, QuizKind.spelling, (_) => null, mistakes: []),
      isEmpty,
    );
  });
  test('題庫不足不出題，單輪不重複且至多十題', () {
    expect(
      makeQuiz(pool.take(4).toList(), QuizKind.spelling, (_) => null),
      isEmpty,
    );
    final rows = List.generate(20, (i) => entry(i, '詞$i', 'a$i'));
    final quiz = makeQuiz([...rows, ...rows], QuizKind.spelling, (_) => null);
    expect(quiz, hasLength(10));
    expect(quiz.map((q) => q.row['word']).toSet(), hasLength(10));
  });
}
