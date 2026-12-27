import 'dart:io';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

enum Accent {
  hailu('海陸腔'),
  sixian('四縣腔');

  const Accent(this.label);
  final String label;
}

typedef Entry = Map<String, Object?>;
typedef Lookup = Future<List<Entry>> Function(
  Accent accent,
  String query,
  int offset,
);
const pageSize = 40;

class Dictionary {
  Future<Database>? _opening;

  Future<Database> _open() async {
    const folder = 'assets/dictionary';
    final version = (await rootBundle.loadString('$folder/version.txt')).trim();
    final directory = Directory(await getDatabasesPath());
    await directory.create(recursive: true);
    final path = '${directory.path}/hakka-$version.db';
    if (!await File(path).exists()) {
      final data = await rootBundle.load('$folder/hakka.db');
      final staging = File('$path.tmp');
      await staging.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await staging.rename(path);
    }
    return openDatabase(path, readOnly: true);
  }

  Future<Database> _database() async {
    try {
      return await (_opening ??= _open());
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<List<Entry>> quizPool(Accent accent) async {
    final db = await _database();
    return db.query(
      'entries',
      columns: const ['seq', 'word', 'definition', 'pronunciation', 'audio'],
      where: 'accent = ?',
      whereArgs: [accent.name],
      orderBy: 'seq',
    );
  }

  Future<List<Entry>> search(Accent accent, String query, int offset) async {
    final db = await _database();
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return db.query(
        'entries',
        where: 'accent = ?',
        whereArgs: [accent.name],
        orderBy: 'seq',
        limit: pageSize,
        offset: offset,
      );
    }
    final compact = q.replaceAll(RegExp(r'\s+'), '');
    return db.rawQuery(
      '''
      SELECT * FROM entries
      WHERE accent = ? AND (instr(word, ?) OR instr(definition, ?)
        OR instr(lower(pronunciation), ?) OR instr(plain, ?))
      ORDER BY CASE WHEN word = ? THEN 0 WHEN instr(word, ?) = 1 THEN 1
        WHEN instr(word, ?) THEN 2 WHEN plain = ? THEN 3
        WHEN instr(plain, ?) = 1 THEN 4 ELSE 5 END, seq
      LIMIT ? OFFSET ?
    ''',
      [
        accent.name,
        q,
        q,
        q,
        compact,
        q,
        q,
        q,
        compact,
        compact,
        pageSize,
        offset,
      ],
    );
  }
}
