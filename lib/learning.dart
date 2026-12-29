import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'dictionary.dart';
import 'player.dart';

enum Rating {
  forgot('忘記'),
  hard('困難'),
  good('記得'),
  easy('簡單');

  const Rating(this.label);
  final String label;
}

// Calendar arithmetic keeps the due day stable across daylight-saving changes.
DateTime _day(DateTime now, [int offset = 0]) =>
    DateTime(now.year, now.month, now.day + offset);

class StudyCard {
  static const schedule = [1, 2, 3, 5, 8, 13, 21, 39];
  final Accent accent;
  final Entry row;
  final int stage;
  final DateTime? due;

  StudyCard._(this.accent, Entry entry, this.stage, this.due)
    : row = Map.unmodifiable(entry);

  bool get isDue => isDueOn(DateTime.now());
  bool isDueOn(DateTime date) => due != null && !due!.isAfter(_day(date));

  StudyCard reviewed(Rating rating, DateTime now) {
    if (rating == Rating.forgot) {
      return StudyCard._(accent, row, 0, _day(now, 1));
    }
    final current = stage.clamp(0, schedule.length - 1);
    if (rating == Rating.hard) {
      final gap = current + 1 < schedule.length
          ? schedule[current + 1] - schedule[current]
          : schedule[current] - schedule[current - 1];
      return StudyCard._(accent, row, current, _day(now, (gap / 2).ceil()));
    }
    final next = current + (rating == Rating.easy ? 2 : 1);
    if (next >= schedule.length) {
      return StudyCard._(accent, row, schedule.length, null);
    }
    return StudyCard._(
      accent,
      row,
      next,
      _day(now, schedule[next] - schedule[current]),
    );
  }

  Entry toMap() => {
    'accent': accent.name,
    'seq': row['seq'],
    'snapshot': jsonEncode(row),
    'stage': stage,
    'due': due?.toIso8601String(),
  };

  factory StudyCard.fromMap(Entry data) => StudyCard._(
    Accent.values.byName(data['accent'] as String),
    jsonDecode(data['snapshot'] as String) as Entry,
    data['stage'] as int,
    data['due'] == null ? null : DateTime.parse(data['due'] as String),
  );
}

class ReviewEvent {
  final DateTime date;
  final Accent accent;
  final String word;
  final Rating rating;

  const ReviewEvent(this.date, this.accent, this.word, this.rating);

  Entry toMap() => {
    'date': date.toIso8601String(),
    'accent': accent.name,
    'word': word,
    'rating': rating.name,
  };

  factory ReviewEvent.fromMap(Entry data) => ReviewEvent(
    DateTime.parse(data['date'] as String),
    Accent.values.byName(data['accent'] as String),
    data['word'] as String,
    Rating.values.byName(data['rating'] as String),
  );
}

enum QuizKind {
  listening('聽力測驗'),
  spelling('拼音練習');

  const QuizKind(this.label);
  final String label;
}

class QuizMistake {
  final Accent accent;
  final Entry row;
  final QuizKind kind;
  final int misses;

  QuizMistake(this.accent, Entry entry, this.kind, this.misses)
    : row = Map.unmodifiable(entry);

  Entry toMap() => {
    'accent': accent.name,
    'seq': row['seq'],
    'kind': kind.name,
    'snapshot': jsonEncode(row),
    'misses': misses,
  };

  factory QuizMistake.fromMap(Entry data) => QuizMistake(
    Accent.values.byName(data['accent'] as String),
    jsonDecode(data['snapshot'] as String) as Entry,
    QuizKind.values.byName(data['kind'] as String),
    data['misses'] as int,
  );
}

enum ReplyRating {
  again('說不出來', 0),
  hint('需要提示', 1),
  slow('想一下會說', 3),
  natural('自然說出來', 7),
  used('生活中用過', 14);

  const ReplyRating(this.label, this.days);
  final String label;
  final int days;
}

class ReplyProgress {
  final ReplyRating rating;
  final DateTime due;
  final int count;
  final DateTime Function() _now;

  const ReplyProgress._(this.rating, this.due, this.count, this._now);
  bool get isDue => !due.isAfter(_day(_now()));
}

class Learning extends ChangeNotifier {
  final _replies = <String, ReplyProgress>{};
  Map<String, ReplyProgress> get replies => Map.unmodifiable(_replies);

  Future<void> reply(String id, ReplyRating rating) => _run(() async {
    final due = _day(_now(), rating.days);
    final count = (_replies[id]?.count ?? 0) + 1;
    await _database?.insert('scene_replies', {
      'prompt_id': id,
      'rating': rating.name,
      'due': due.toIso8601String(),
      'count': count,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _replies.remove(id);
    _replies[id] = ReplyProgress._(rating, due, count, _now);
    notifyListeners();
  });

  final _mistakes = <(Accent, int, QuizKind), QuizMistake>{};
  int _attempts = 0, _correct = 0;
  int get attempts => _attempts;
  int get correct => _correct;
  List<QuizMistake> get mistakes =>
      _mistakes.values.toList().reversed.toList(growable: false);

  Future<void> answer(Accent accent, Entry row, QuizKind kind, bool right) =>
      _run(() async {
        final key = (accent, row['seq'] as int, kind);
        final mistake = right
            ? null
            : QuizMistake(accent, row, kind, (_mistakes[key]?.misses ?? 0) + 1);
        final nextCorrect = _correct + (right ? 1 : 0);
        await _database?.transaction((txn) async {
          await txn.insert('quiz_totals', {
            'id': 1,
            'attempts': _attempts + 1,
            'correct': nextCorrect,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          if (mistake == null) {
            await txn.delete(
              'quiz_mistakes',
              where: 'accent = ? AND seq = ? AND kind = ?',
              whereArgs: [accent.name, key.$2, kind.name],
            );
          } else {
            await txn.insert('quiz_mistakes', {
              ...mistake.toMap(),
              'last_attempt': _attempts + 1,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        });
        _attempts++;
        _correct = nextCorrect;
        _mistakes.remove(key);
        if (mistake != null) _mistakes[key] = mistake;
        notifyListeners();
      });

  Learning({DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _persistent = false;
  Learning.persistent() : _now = DateTime.now, _persistent = true;
  final DateTime Function() _now;
  final bool _persistent;
  Database? _db;
  PlayOptions _options = const PlayOptions();
  PlayOptions get options => _options;
  Future<void> setOptions(PlayOptions options) => _run(() async {
    await _database?.insert('player_settings', {
      'id': 1,
      'options': jsonEncode(options.toMap()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _options = options;
    notifyListeners();
  });

  bool _guideDismissed = false;
  bool get guideDismissed => _guideDismissed;
  Future<void> dismissGuide() => _run(() async {
    await _database?.insert('preferences', {
      'name': 'voiceGuideDismissed',
      'enabled': 1,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _guideDismissed = true;
    notifyListeners();
  });

  bool _autoReplay = false;
  bool get autoReplay => _autoReplay;
  Future<void> setAutoReplay(bool enabled) => _run(() async {
    await _database?.insert('preferences', {
      'name': 'autoReplay',
      'enabled': enabled ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _autoReplay = enabled;
    notifyListeners();
  });
  final _cards = <(Accent, int), StudyCard>{};
  final _events = <ReviewEvent>[];
  List<StudyCard> get cards =>
      _cards.values.toList().reversed.toList(growable: false);
  List<ReviewEvent> get history => _events.reversed.toList(growable: false);
  bool saved(Accent accent, Entry row) =>
      _cards.containsKey((accent, row['seq']));

  // Serialize taps and reject stale cards after an earlier rating has committed.
  Future<void> _pending = Future.value();
  Future<void> _run(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.catchError((Object _) {});
    return result;
  }

  Future<void> load() => _run(() async {
    if (!_persistent) return;
    final db = await openDatabase(
      'learning.db',
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE cards (
        accent TEXT NOT NULL, seq INTEGER NOT NULL, snapshot TEXT NOT NULL,
        stage INTEGER NOT NULL, due TEXT, PRIMARY KEY (accent,seq))''');
        await db.execute('''CREATE TABLE reviews (
        id INTEGER PRIMARY KEY, date TEXT NOT NULL, accent TEXT NOT NULL,
        word TEXT NOT NULL, rating TEXT NOT NULL)''');
      },
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS preferences (name TEXT PRIMARY KEY, enabled INTEGER NOT NULL)',
    );
    await db.execute(
      '''CREATE TABLE IF NOT EXISTS quiz_totals (
      id INTEGER PRIMARY KEY, attempts INTEGER NOT NULL, correct INTEGER NOT NULL)''',
    );
    await db.execute('''CREATE TABLE IF NOT EXISTS quiz_mistakes (
      accent TEXT NOT NULL, seq INTEGER NOT NULL, kind TEXT NOT NULL,
      snapshot TEXT NOT NULL, misses INTEGER NOT NULL, last_attempt INTEGER NOT NULL,
      PRIMARY KEY (accent,seq,kind))''');
    await db.execute(
      'CREATE TABLE IF NOT EXISTS player_settings(id INTEGER PRIMARY KEY, options TEXT NOT NULL)',
    );
    await db.execute('''CREATE TABLE IF NOT EXISTS scene_replies (
      prompt_id TEXT PRIMARY KEY, rating TEXT NOT NULL,
      due TEXT NOT NULL, count INTEGER NOT NULL)''');
    _replies.clear();
    for (final data in await db.query('scene_replies', orderBy: 'rowid')) {
      _replies[data['prompt_id'] as String] = ReplyProgress._(
        ReplyRating.values.byName(data['rating'] as String),
        DateTime.parse(data['due'] as String),
        data['count'] as int,
        _now,
      );
    }
    final savedOptions = (await db.query(
      'player_settings',
      where: 'id=1',
    )).firstOrNull;
    if (savedOptions != null) {
      _options = PlayOptions.fromMap(
        jsonDecode(savedOptions['options'] as String),
      );
    }
    final totals = (await db.query('quiz_totals', where: 'id = 1')).firstOrNull;
    _attempts = totals?['attempts'] as int? ?? 0;
    _correct = totals?['correct'] as int? ?? 0;
    _mistakes.clear();
    for (final data in await db.query(
      'quiz_mistakes',
      orderBy: 'last_attempt',
    )) {
      final item = QuizMistake.fromMap(data);
      _mistakes[(item.accent, data['seq'] as int, item.kind)] = item;
    }
    _guideDismissed =
        (await db.query(
          'preferences',
          where: "name = 'voiceGuideDismissed'",
        )).firstOrNull?['enabled'] ==
        1;
    _autoReplay =
        (await db.query(
          'preferences',
          where: "name = 'autoReplay'",
        )).firstOrNull?['enabled'] ==
        1;
    final rows = (await db.query(
      'cards',
      orderBy: 'rowid',
    )).map(StudyCard.fromMap).toList();
    final events = (await db.query(
      'reviews',
      orderBy: 'id',
    )).map(ReviewEvent.fromMap).toList();
    _cards
      ..clear()
      ..addEntries(
        rows.map(
          (card) => MapEntry((card.accent, card.row['seq'] as int), card),
        ),
      );
    _events
      ..clear()
      ..addAll(events);
    _db = db;
    notifyListeners();
  });

  Database? get _database {
    if (_persistent && _db == null) throw StateError('學習資料尚未載入');
    return _db;
  }

  Future<void> toggle(Accent accent, Entry row) => _run(() async {
    final key = (accent, row['seq'] as int);
    if (_cards.containsKey(key)) {
      await _database?.delete(
        'cards',
        where: 'accent = ? AND seq = ?',
        whereArgs: [accent.name, key.$2],
      );
      _cards.remove(key);
    } else {
      final card = StudyCard._(accent, row, 0, _day(_now(), 1));
      await _database?.insert('cards', card.toMap());
      _cards[key] = card;
    }
    notifyListeners();
  });

  Future<void> rate(StudyCard card, Rating rating) => _run(() async {
    final key = (card.accent, card.row['seq'] as int);
    if (_cards[key] != card) return;
    final now = _now();
    final next = card.reviewed(rating, now);
    final event = ReviewEvent(
      now,
      card.accent,
      card.row['word'] as String,
      rating,
    );
    await _database?.transaction((txn) async {
      final count = await txn.update(
        'cards',
        next.toMap(),
        where: 'accent = ? AND seq = ?',
        whereArgs: [card.accent.name, key.$2],
      );
      if (count != 1) throw StateError('找不到單字卡');
      await txn.insert('reviews', event.toMap());
    });
    _cards[key] = next;
    _events.add(event);
    notifyListeners();
  });
}
