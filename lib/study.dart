part of 'main.dart';

String _day(DateTime d) => '${d.year}/${d.month}/${d.day}';

class Bookmark extends StatefulWidget {
  const Bookmark(this.learning, this.accent, this.row, {super.key});
  final Learning learning;
  final Accent accent;
  final Entry row;
  @override
  State<Bookmark> createState() => _BookmarkState();
}

class _BookmarkState extends State<Bookmark> {
  bool busy = false;
  Future<void> toggle() async {
    setState(() => busy = true);
    try {
      await widget.learning.toggle(widget.accent, widget.row);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('收藏更新失敗，請重試')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.learning,
    builder: (context, _) {
      final saved = widget.learning.saved(widget.accent, widget.row);
      return IconButton(
        tooltip: saved ? '取消收藏' : '加入收藏',
        onPressed: busy ? null : toggle,
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, color: jade),
      );
    },
  );
}

class StudyHome extends StatefulWidget {
  const StudyHome({super.key, required this.lookup, required this.learning});
  final Lookup lookup;
  final Learning learning;
  @override
  State<StudyHome> createState() => _StudyHomeState();
}

class _StudyHomeState extends State<StudyHome> with WidgetsBindingObserver {
  int tab = 0;
  bool searched = false;
  late Future<void> ready;
  Timer? midnight;
  Learning get book => widget.learning;
  @override
  void initState() {
    super.initState();
    ready = book.load();
    if (_mobile) unawaited(VoicePacks.shared.load());
    WidgetsBinding.instance.addObserver(this);
    scheduleRefresh();
  }

  void scheduleRefresh() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      refresh,
    );
  }

  void refresh() {
    setState(() {});
    scheduleRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
    if (_mobile && state == AppLifecycleState.paused) {
      _player.pause();
      for (final accent in Accent.values) {
        VoicePacks.shared.pause(accent);
      }
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void select(int i) {
    FocusScope.of(context).unfocus();
    setState(() {
      tab = i;
      searched = searched || i == 2;
    });
  }

  void practice(List<StudyCard> cards) {
    _pausePlayback();
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => Deck(book, List.of(cards))),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => setState(() => ready = book.load()),
              child: const Text('學習紀錄讀取失敗，重試'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return Scaffold(
        body: IndexedStack(
          index: tab == 2 ? 1 : 0,
          children: [
            ListenableBuilder(
              listenable: book,
              builder: (context, _) => dashboard(),
            ),
            if (searched) DictionaryPage(lookup: widget.lookup, learning: book),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: select,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.today_outlined),
                  label: '今日複習',
                ),
                NavigationDestination(
                  icon: Icon(Icons.list_alt),
                  label: '單字列表',
                ),
                NavigationDestination(
                  icon: Icon(Icons.travel_explore),
                  label: '字庫搜尋',
                ),
                NavigationDestination(icon: Icon(Icons.history), label: '紀錄'),
              ],
            ),
          ],
        ),
      );
    },
  );

  Widget dashboard() {
    final cards = book.cards;
    final history = book.history;
    final today = history
        .where((e) => DateUtils.isSameDay(e.date, DateTime.now()))
        .length;
    final due = cards.where((c) => c.isDue).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final shown = tab == 0 ? due : cards;
    final records = tab == 3;
    final finished = cards.where((c) => c.due == null).length;
    final count = records ? history.length : shown.length;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView.builder(
            key: ValueKey(tab),
            padding: const EdgeInsets.all(18),
            itemCount: count + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        ['今日複習', '單字列表', '', '學習紀錄'][tab],
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 26,
                        ),
                      ),
                    ),
                    if (_mobile)
                      IconButton(
                        tooltip: "連續播放",
                        icon: const Icon(Icons.queue_music),
                        onPressed: () => _chooseQueue(context, book),
                      ),
                    SettingsButton(book),
                  ],
                );
              }
              if (i == 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (tab == 0 && _mobile) SceneEntry(book),
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 16),
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: ink,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            records
                                ? '累計複習 ${history.length} 次'
                                : tab == 0
                                ? '待複習 ${due.length} 張'
                                : '已收藏 ${cards.length} 張',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '今日已練習 $today 次   ·   完成週期 $finished 張',
                            style: const TextStyle(color: mint, fontSize: 16),
                          ),
                          if (!records && shown.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: mint,
                                foregroundColor: ink,
                              ),
                              onPressed: () => practice(shown),
                              icon: const Icon(Icons.style_outlined),
                              label: Text(tab == 0 ? '開始複習' : '練習全部'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_mobile && tab == 0)
                      VoiceGuide(book, VoicePacks.shared),
                    if (_mobile && tab == 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OutlinedButton.icon(
                          onPressed: () => _chooseQueue(context, book),
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text("連續播放"),
                        ),
                      ),
                    if (tab == 0 || records)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          color: Colors.white,
                          elevation: 0,
                          child: ListTile(
                            leading: const Icon(Icons.headphones, color: jade),
                            title: const Text('聽力測驗與拼音練習'),
                            subtitle: Text(
                              '答對 ${book.correct} / ${book.attempts} 題　·　錯題 ${book.mistakes.length} 題',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => QuizHub(
                                  book: book,
                                  pool: _dictionary.quizPool,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (count == 0) ...[
                      Text(
                        records
                            ? '完成單字卡自評後，這裡會顯示每次練習紀錄。'
                            : cards.isEmpty
                            ? '到字庫搜尋詞目，點選書籤收藏。明天開始第一次複習，也可以先到單字列表練習。'
                            : '今天沒有待複習的單字。可到單字列表提前練習。',
                        style: const TextStyle(fontSize: 17, height: 1.6),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => select(cards.isEmpty ? 2 : 1),
                        child: Text(cards.isEmpty ? '探索字庫' : '查看收藏'),
                      ),
                    ],
                  ],
                );
              }
              if (records) {
                final e = history[i - 2];
                return ListTile(
                  title: Text(e.word),
                  subtitle: Text(
                    '${e.accent.label} · ${_day(e.date)} ${TimeOfDay.fromDateTime(e.date).format(context)}',
                  ),
                  trailing: Text(e.rating.label),
                );
              }
              final c = shown[i - 2];
              return Card(
                color: Colors.white,
                elevation: 0,
                child: ListTile(
                  title: Text(
                    value(c.row, 'word'),
                    style: const TextStyle(
                      fontFamily: 'WenKaiTC',
                      fontSize: 22,
                    ),
                  ),
                  subtitle: Text(
                    '${c.accent.label} · ${c.due == null ? "已完成" : "第 ${c.stage + 1}/8 階 · ${_day(c.due!)}"}',
                  ),
                  onTap: () => practice([c]),
                  leading: IconButton(
                    tooltip: '詞目詳情',
                    icon: const Icon(Icons.menu_book_outlined),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => Detail(
                          row: c.row,
                          accent: c.accent,
                          learning: book,
                        ),
                      ),
                    ),
                  ),
                  trailing: WordActions(book, c.accent, c.row),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class Deck extends StatefulWidget {
  const Deck(this.book, this.cards, {super.key});
  final Learning book;
  final List<StudyCard> cards;
  @override
  State<Deck> createState() => _DeckState();
}

class _DeckState extends State<Deck> {
  int index = 0;
  bool revealed = false, busy = false;
  Future<void> rate(Rating rating) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.book.rate(widget.cards[index], rating);
      if (!mounted) return;
      if (index + 1 == widget.cards.length) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已完成 ${index + 1} 張單字卡')));
      } else {
        setState(() {
          index++;
          revealed = false;
          busy = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('未能儲存進度，請重試')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[index];
    final row = card.row;
    return Scaffold(
      appBar: AppBar(title: Text('單字卡  ${index + 1} / ${widget.cards.length}')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              key: ValueKey(index),
              padding: const EdgeInsets.all(20),
              children: [
                LinearProgressIndicator(
                  value: (index + 1) / widget.cards.length,
                ),
                const SizedBox(height: 18),
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      children: [
                        Text(
                          card.accent.label,
                          style: const TextStyle(color: jade),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          value(row, 'word'),
                          style: const TextStyle(
                            fontFamily: 'WenKaiTC',
                            fontSize: 38,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (revealed) ...[
                          Text(
                            value(row, 'pronunciation', '未收錄音讀'),
                            style: const TextStyle(color: jade, fontSize: 20),
                          ),
                          PracticeButton(widget.book, card.accent, row),
                          const Divider(height: 36),
                          Text(
                            value(row, 'definition', '未收錄釋義'),
                            style: const TextStyle(fontSize: 20),
                          ),
                          if (value(row, 'example').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(
                                value(row, 'example'),
                                style: const TextStyle(fontSize: 17),
                              ),
                            ),
                          const SizedBox(height: 18),
                          Text('教育部《臺灣客語辭典》 #${row["seq"]}'),
                        ] else
                          const Text('試著說出音讀和意思'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (!revealed)
                  FilledButton(
                    onPressed: () => setState(() => revealed = true),
                    child: const Text('翻面看答案'),
                  )
                else ...[
                  if (!card.isDue)
                    const Text('本次自評會更新複習排程。', textAlign: TextAlign.center),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      for (final r in Rating.values)
                        FilledButton.tonal(
                          onPressed: busy ? null : () => rate(r),
                          child: Text(r.label),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
