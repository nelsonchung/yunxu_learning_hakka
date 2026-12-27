import 'dart:math';

import 'dictionary.dart';
import 'learning.dart';

class Question {
  const Question({
    required this.row,
    required this.kind,
    required this.file,
    required this.choices,
    required this.answer,
  });

  final Entry row;
  final QuizKind kind;
  final String? file;
  final List<String> choices;
  final String answer;
}

final _singleReading = RegExp(r'^[a-z]+[0-9]+(?: [a-z]+[0-9]+)*$');

/// Supply one accent's pool. Mistakes restrict targets only, not options.
List<Question> makeQuiz(
  List<Entry> pool,
  QuizKind kind,
  String? Function(Entry) audioFor, {
  List<Entry>? mistakes,
  Random? random,
}) {
  final rng = random ?? Random();
  final listening = kind == QuizKind.listening;
  final review = mistakes?.map((row) => (row['seq'], row['word'])).toSet();
  final readings = <String, String>{};
  final ambiguous = <String>{};
  final candidates = <Entry>[];

  for (final row in pool) {
    final word = (row['word'] as String? ?? '').trim();
    final sound = (row['pronunciation'] as String? ?? '').trim();
    if (word.isEmpty || row['seq'] == null) continue;
    if (!_singleReading.hasMatch(sound) ||
        readings.putIfAbsent(word, () => sound) != sound) {
      ambiguous.add(word);
      continue;
    }
    candidates.add(row);
  }
  String wordOf(Entry row) => (row['word'] as String).trim();
  candidates.removeWhere((row) => ambiguous.contains(wordOf(row)));
  candidates.shuffle(rng);

  final questions = <Question>[];
  final asked = <String>{};
  for (final row in candidates) {
    final word = wordOf(row);
    final sound = readings[word]!;
    final prompt = listening ? sound : word;
    if (asked.contains(prompt) ||
        (review != null && !review.contains((row['seq'], row['word'])))) {
      continue;
    }
    final file = listening ? audioFor(row) : null;
    if (listening && (file == null || file.isEmpty)) continue;
    final answer = listening ? word : sound;
    final choices = [answer];
    // Avoid homophones among all choices. Prefer matching syllable counts
    // so the learner cannot reliably guess from the length of the prompt.
    final used = {sound};
    final start = rng.nextInt(candidates.length);
    for (final sameLength in [true, false]) {
      for (var i = 0; i < candidates.length && choices.length < 4; i++) {
        final other = wordOf(candidates[(start + i) % candidates.length]);
        final reading = readings[other]!;
        if (sameLength &&
            reading.split(' ').length != sound.split(' ').length) {
          continue;
        }
        if (used.add(reading)) choices.add(listening ? other : reading);
      }
      if (choices.length == 4) break;
    }
    if (choices.length < 4) break;
    asked.add(prompt);
    questions.add(
      Question(
        row: row,
        kind: kind,
        file: file,
        choices: choices..shuffle(rng),
        answer: answer,
      ),
    );
    if (questions.length == 10) break;
  }
  return questions;
}
