// Standalone iOS / Android test. Uses only an isolated temporary subdirectory.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/voice_packs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hakka/voice');
  final root = Directory(
    (await channel.invokeMethod<String>('packDirectory'))!,
  );
  final temp = await root.createTemp('check-');
  var code = 1;
  try {
    // Use non-bundled entries so the test cannot fall back to sample assets.
    final index = jsonDecode(
      await rootBundle.loadString('assets/voice/packs.json'),
    ) as Map;
    final catalog = <String, dynamic>{};
    final dictionary = Dictionary();
    final rows = <Accent, Entry>{};
    for (final a in Accent.values) {
      final selected = <String, dynamic>{};
      for (final word in ['鴨仔', '斑鳩']) {
        final row = (await dictionary.search(a, word, 0)).first;
        rows.putIfAbsent(a, () => row);
        final filename = '${(row['audio'] as String).trim()}.mp3';
        selected[filename] = index[a.name][filename]!;
      }
      catalog[a.name] = selected;
    }
    VoicePacks open() => VoicePacks(
      storage: () async => temp,
      index: () async => jsonEncode(catalog),
    );
    final packs = open();
    await packs.load();
    for (final a in Accent.values) {
      await packs.download(a);
      final result = packs.status(a);
      if (!result.installed) throw StateError('${a.name} ${result.error}');
      stdout.writeln('PASS ${a.name} verified ${result.used} bytes');
    }
    final reopened = open();
    await reopened.load();
    for (final a in Accent.values) {
      final name = reopened.available(a, rows[a]!).single;
      final path = await reopened.playbackPath(a, name);
      await channel
          .invokeMethod<void>('sample', path)
          .timeout(const Duration(seconds: 12));
      stdout.writeln('PASS ${a.name} local playback');
    }
    await reopened.remove(Accent.hailu);
    if (reopened.status(Accent.hailu).used != 0 ||
        !reopened.status(Accent.sixian).installed) {
      throw StateError('Cross-accent delete error');
    }
    stdout.writeln('PASS independent deletion');
    code = 0;
  } catch (error, stack) {
    stderr.writeln('$error\n$stack');
  } finally {
    await temp.delete(recursive: true);
  }
  exit(code);
}
