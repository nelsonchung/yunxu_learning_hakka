part of 'main.dart';

class QuizHub extends StatefulWidget {
  const QuizHub({super.key, required this.book, required this.pool});
  final Learning book;
  final Future<List<Entry>> Function(Accent) pool;
  @override
  State<QuizHub> createState() => _QuizHubState();
}

class _QuizHubState extends State<QuizHub> {
  Accent accent = Accent.hailu;
  bool loading = false;
  String? error;
  List<QuizMistake> get misses =>
      widget.book.mistakes.where((m) => m.accent == accent).toList();

  Future<void> start(QuizKind kind, {bool review = false}) async {
    if (loading) return;
    _pausePlayback();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await widget.pool(accent);
      final packs = VoicePacks.shared;
      final listening = kind == QuizKind.listening;
      if (listening) await packs.load();
      final samples = listening ? await _samples : <String, Entry>{};
      if (!mounted) return;
      final questions = makeQuiz(
        rows,
        kind,
        (row) =>
            sampleFor(samples, accent, row) ??
            packs.available(accent, row).firstOrNull,
        mistakes: review
            ? misses.where((m) => m.kind == kind).map((m) => m.row).toList()
            : null,
      );
      if (questions.isEmpty) {
        error = listening ? '目前沒有可播放的題目。請至設定下載對應腔調的原音。' : '目前沒有適合出題的詞目。';
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => QuizRound(
            book: widget.book,
            accent: accent,
            questions: questions,
            review: review,
            path: (q) async => sampleFor(samples, accent, q.row) == q.file
                ? _samplePath(q.file!)
                : packs.playbackPath(accent, q.file!),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Quiz load failed: $e');
      error = '題庫讀取失敗，請重試。';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wrong = misses;
    return Scaffold(
      appBar: AppBar(
        title: const Text('每日練習'),
        actions: [SettingsButton(widget.book)],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                SegmentedButton<Accent>(
                  segments: [
                    for (final a in Accent.values)
                      ButtonSegment(value: a, label: Text(a.label)),
                  ],
                  selected: {accent},
                  onSelectionChanged: loading
                      ? null
                      : (s) => setState(() {
                          accent = s.single;
                          error = null;
                        }),
                ),
                const SizedBox(height: 20),
                const Text('每回最多 10 題，答錯的題目會保留到下次答對。'),
                for (final kind in QuizKind.values)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    child: ListTile(
                      leading: Icon(
                        kind == QuizKind.listening
                            ? Icons.headphones
                            : Icons.spellcheck,
                        color: jade,
                      ),
                      title: Text(kind.label),
                      subtitle: Text(
                        kind == QuizKind.listening
                            ? (_mobile ? '聽真人原音，選出詞目' : '限 iOS 與 Android')
                            : '看詞目與釋義，選出含調值的拼音',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: loading || (!_mobile && kind == QuizKind.listening)
                          ? null
                          : () => start(kind),
                    ),
                  ),
                if (loading) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 22),
                Text(
                  '錯題複習 · ${wrong.length} 題',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (wrong.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('這個腔調目前沒有錯題。'),
                  ),
                for (final kind in QuizKind.values)
                  if (wrong.any((m) => m.kind == kind))
                    OutlinedButton(
                      onPressed:
                          loading || (!_mobile && kind == QuizKind.listening)
                          ? null
                          : () => start(kind, review: true),
                      child: Text('重練${kind.label}'),
                    ),
                for (final m in wrong)
                  ListTile(
                    title: Text(value(m.row, 'word')),
                    subtitle: Text('${m.kind.label} · 答錯 ${m.misses} 次'),
                    trailing: const Icon(Icons.menu_book_outlined),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => Detail(
                          row: m.row,
                          accent: accent,
                          learning: widget.book,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class QuizRound extends StatefulWidget {
  const QuizRound({
    super.key,
    required this.book,
    required this.accent,
    required this.questions,
    required this.path,
    this.review = false,
  });
  final Learning book;
  final Accent accent;
  final List<Question> questions;
  final Future<String> Function(Question) path;
  final bool review;
  @override
  State<QuizRound> createState() => _QuizRoundState();
}

class _QuizRoundState extends State<QuizRound> {
  static const channel = MethodChannel('hakka/voice');
  int index = 0, score = 0;
  bool heard = false, playing = false, saving = false;
  String? selected, error;
  Question get q => widget.questions[index];
  bool get listening => widget.questions.first.kind == QuizKind.listening;
  @override
  void dispose() {
    if (playing) unawaited(channel.invokeMethod<void>('halt'));
    super.dispose();
  }

  Future<void> play() async {
    if (playing) return;
    setState(() {
      playing = true;
      error = null;
    });
    try {
      final file = await widget.path(q);
      if (!mounted) return;
      await channel.invokeMethod<void>('sample', file);
      heard = true;
    } catch (_) {
      error = '無法播放，請重試或回到設定檢查語音包。';
    } finally {
      if (mounted) setState(() => playing = false);
    }
  }

  Future<void> submit(String answer) async {
    if (saving || selected != null) return;
    final right = answer == q.answer;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.book.answer(widget.accent, q.row, q.kind, right);
      selected = answer;
      if (right) score++;
    } catch (_) {
      error = '未能儲存答案，請重試。';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.questions.length;
    final done = index == total;
    final title = widget.review ? '錯題複習' : widget.questions.first.kind.label;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.accent.label} · $title')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              key: ValueKey(index),
              padding: const EdgeInsets.all(20),
              children: [
                if (done) ...[
                  const Icon(Icons.task_alt, size: 60, color: jade),
                  Text(
                    '答對 $score / $total 題',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('返回每日練習'),
                  ),
                ] else ...[
                  Text('第 ${index + 1} / $total 題　·　已答對 $score 題'),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: (index + (selected == null ? 0 : 1)) / total,
                  ),
                  const SizedBox(height: 22),
                  if (listening) ...[
                    const Text('聽原音，選出正確的詞目'),
                    FilledButton.icon(
                      onPressed: playing ? null : play,
                      icon: const Icon(Icons.volume_up),
                      label: Text(
                        playing
                            ? '播放中…'
                            : heard
                            ? '再聽一次'
                            : '播放原音',
                      ),
                    ),
                  ] else ...[
                    const Text('選出正確的拼音與調值'),
                    Text(
                      value(q.row, 'word'),
                      style: const TextStyle(
                        fontFamily: 'WenKaiTC',
                        fontSize: 32,
                      ),
                    ),
                    Text(value(q.row, 'definition')),
                  ],
                  const SizedBox(height: 12),
                  for (final choice in q.choices)
                    Card(
                      elevation: 0,
                      color: selected != null && choice == q.answer
                          ? mint
                          : choice == selected
                          ? Theme.of(context).colorScheme.errorContainer
                          : Colors.white,
                      child: ListTile(
                        title: Text(
                          choice,
                          style: const TextStyle(
                            fontSize: 19,
                            fontFamilyFallback: ['WenKaiTC'],
                          ),
                        ),
                        trailing: selected == null
                            ? null
                            : choice == q.answer
                            ? const Icon(Icons.check_circle, color: jade)
                            : choice == selected
                            ? const Icon(Icons.cancel)
                            : null,
                        onTap:
                            selected != null ||
                                saving ||
                                playing ||
                                (listening && !heard)
                            ? null
                            : () => submit(choice),
                      ),
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (selected != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      selected == q.answer ? '答對了！' : '已加入錯題，正解是「${q.answer}」',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (listening)
                      Text(
                        '${value(q.row, "pronunciation")}　${value(q.row, "definition")}',
                      ),
                    FilledButton(
                      onPressed: playing
                          ? null
                          : () => setState(() {
                              index++;
                              heard = false;
                              selected = null;
                              error = null;
                            }),
                      child: Text(index + 1 == total ? '查看成績' : '下一題'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
