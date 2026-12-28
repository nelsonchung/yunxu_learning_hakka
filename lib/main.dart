import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dictionary.dart';
import 'learning.dart';
import 'quiz.dart';
import 'player.dart';
import 'voice_packs.dart';
import 'voice_pack_page.dart';

part 'study.dart';
part 'scenes.dart';
part 'quiz_page.dart';
part 'voice.dart';
part 'playback.dart';

const ink = Color(0xff253e43);
const jade = Color(0xff266752);
const mint = Color(0xffb4dfc7);

final _dictionary = Dictionary();

void main() => runApp(
  HakkaApp(lookup: _dictionary.search, learning: Learning.persistent()),
);

class HakkaApp extends StatelessWidget {
  HakkaApp({super.key, required this.lookup, Learning? learning})
    : learning = learning ?? Learning();
  final Learning learning;
  final Lookup lookup;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '每日講客',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: jade,
        primary: jade,
        onSurface: ink,
      ),
      scaffoldBackgroundColor: const Color(0xfff6f8f5),
    ),
    home: StudyHome(lookup: lookup, learning: learning),
  );
}

class DictionaryPage extends StatefulWidget {
  const DictionaryPage({
    super.key,
    required this.lookup,
    required this.learning,
  });
  final Learning learning;
  final Lookup lookup;
  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

class _DictionaryPageState extends State<DictionaryPage> {
  final search = TextEditingController();
  final scroll = ScrollController();
  Accent accent = Accent.hailu;
  final entries = <Entry>[];
  Timer? timer;
  int generation = 0;
  bool loading = false, more = true, failed = false;

  @override
  void initState() {
    super.initState();
    restart();
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  void restart({bool debounce = false}) {
    timer?.cancel();
    generation++;
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      entries.clear();
      loading = true;
      failed = false;
    });
    timer = Timer(
      debounce ? const Duration(milliseconds: 200) : Duration.zero,
      load,
    );
  }

  Future<void> load() async {
    final request = generation;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final rows = await widget.lookup(accent, search.text, entries.length);
      if (!mounted || request != generation) return;
      setState(() {
        entries.addAll(rows);
        more = rows.length == pageSize;
        loading = false;
      });
    } catch (error) {
      debugPrint('Dictionary lookup failed: $error');
      if (mounted && request == generation) {
        setState(() {
          failed = true;
          loading = false;
        });
      }
    }
  }

  Widget footer() {
    if (loading) return const CircularProgressIndicator();
    if (failed) {
      return TextButton.icon(
        onPressed: load,
        icon: const Icon(Icons.refresh),
        label: const Text('讀取失敗，重新載入'),
      );
    }
    if (entries.isEmpty) return const Text('查無詞目，請換個關鍵字或腔調');
    if (more) return OutlinedButton(onPressed: load, child: const Text('載入更多'));
    return Text('共 ${entries.length} 筆');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          controller: scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: Container(
                  color: ink,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.menu_book_rounded,
                              color: mint,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                '每日講客',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 25,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 2,
                                ),
                              ),
                            ),
                            if (_mobile)
                              IconButton(
                                tooltip: '離線語音管理',
                                color: mint,
                                icon: const Icon(
                                  Icons.download_for_offline_outlined,
                                ),
                                onPressed: () =>
                                    openVoicePacks(context, VoicePacks.shared),
                              ),
                            SettingsButton(widget.learning, color: mint),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: search,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => restart(debounce: true),
                          onSubmitted: (_) => restart(),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.white,
                            hintText: '查詞目、華語釋義或拼音',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清除',
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      search.clear();
                                      restart();
                                    },
                                  ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: SegmentedButton<Accent>(
                  expandedInsets: EdgeInsets.zero,
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: mint,
                    selectedForegroundColor: ink,
                    side: const BorderSide(color: Color(0xffb7cfc2)),
                  ),
                  segments: [
                    for (final a in Accent.values)
                      ButtonSegment(value: a, label: Text(a.label)),
                  ],
                  selected: {accent},
                  onSelectionChanged: (values) {
                    accent = values.single;
                    restart();
                  },
                ),
              ),
            ),
            SliverSafeArea(
              top: false,
              bottom: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final row = entries[i];
                    return Card(
                      color: Colors.white,
                      elevation: 0,
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        title: Text(
                          row['word'].toString(),
                          style: const TextStyle(
                            fontFamily: "WenKaiTC",
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value(row, 'pronunciation', '未收錄音讀'),
                              style: const TextStyle(
                                color: jade,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              value(row, 'definition', '未收錄釋義'),
                              style: const TextStyle(
                                fontFamilyFallback: ["WenKaiTC"],
                                fontSize: 16,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                        trailing: WordActions(widget.learning, accent, row),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => Detail(
                              row: row,
                              accent: accent,
                              learning: widget.learning,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: footer()),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String value(Entry row, String key, [String fallback = '']) {
  final text = row[key]?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

class Detail extends StatelessWidget {
  const Detail({
    super.key,
    required this.row,
    required this.accent,
    required this.learning,
  });
  final Learning learning;
  final Entry row;
  final Accent accent;
  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: const MiniPlayer(),
    appBar: AppBar(
      title: Text(accent.label),
      actions: [WordActions(learning, accent, row)],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SelectionArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  value(row, 'word'),
                  style: const TextStyle(
                    fontFamily: "WenKaiTC",
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  value(row, 'pronunciation', '未收錄音讀'),
                  style: const TextStyle(fontSize: 21, color: jade),
                ),
                PracticeButton(learning, accent, row),
                for (final field in const {
                  'pos': '詞性',
                  'dialect': '方言點',
                  'definition': '釋義',
                  'example': '例句',
                  'synonyms': '相似詞',
                  'antonyms': '相反詞',
                  'category': '詞目索引',
                }.entries)
                  if (field.key == 'definition' ||
                      value(row, field.key).isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      field.value,
                      style: const TextStyle(
                        color: jade,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      value(row, field.key, '未收錄釋義'),
                      style: const TextStyle(
                        fontFamilyFallback: ["WenKaiTC"],
                        fontSize: 18,
                        height: 1.6,
                      ),
                    ),
                  ],
                const Divider(height: 48),
                Text('教育部《臺灣客語辭典》 · ${accent.label} #${row['seq']}'),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const SourcesDialog(),
                  ),
                  child: const Text('CC BY-ND 3.0 TW · 資料來源與授權'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SourcesDialog extends StatelessWidget {
  const SourcesDialog({super.key});
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('資料來源與授權'),
    content: const SelectableText(
      '© 中華民國教育部《臺灣客語辭典》\n海陸腔、四縣腔文字與原音\nhttps://hakkadict.moe.edu.tw/directions/\nhttps://hakkadict.moe.edu.tw/resource_download/\n\n創用 CC 姓名標示─禁止改作 3.0 臺灣\nhttps://creativecommons.org/licenses/by-nd/3.0/tw/\n\n原文轉存為離線資料庫。搜尋索引另建。原音未剪輯，原檔來源見跟讀頁。\n\n霞鶩文楷繁體版 © 2022–2026 The LXGW WenKai Project Authors · SIL OFL 1.1',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('關閉'),
      ),
    ],
  );
}
