part of 'main.dart';

typedef Turn = ({
  String id,
  String context,
  String prompt,
  List<String> answers,
});
typedef Scene = ({String id, String title, String group, List<Turn> turns});
List<Scene> parseScenes(String source) => [
  for (final scene in jsonDecode(source) as List)
    (
      id: scene['id'] as String,
      title: scene['title'] as String,
      group: scene['group'] as String,
      turns: [
        for (final t in scene['turns'] as List)
          (
            id: t['id'] as String,
            context: t['context'] as String,
            prompt: t['prompt'] as String,
            answers: List<String>.from(t['answers']),
          ),
      ],
    ),
];
final _catalog = rootBundle
    .loadString('assets/replies/catalog.json')
    .then(parseScenes);
String replyKey(Accent a, Turn t) => '${a.name}:${t.id}';
String _clip(Accent a, String n) => '${a == Accent.hailu ? 2 : 1}-$n';
final _lines = rootBundle
    .loadString('assets/replies/index.json')
    .then((s) => (jsonDecode(s) as Map).cast<String, Entry>());
const _credit =
    '客家委員會・哈客網路學院《生活客語百句》第一、二版\nhttps://elearning.hakka.gov.tw/hakka/living-sentence\nCC BY 4.0 · https://creativecommons.org/licenses/by/4.0/\n保留原句與原音，由每日講客另編情境及問答配對。';

class SceneEntry extends StatelessWidget {
  const SceneEntry(this.book, {super.key});
  final Learning book;
  @override
  Widget build(BuildContext context) {
    final due = book.replies.entries
        .where(
          (e) =>
              e.key.startsWith('${book.options.accent.name}:') && e.value.isDue,
        )
        .length;
    return Card(
      color: mint,
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.forum_outlined),
        title: const Text(
          '今天跟家人講一句',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(due > 0 ? '$due 句待複習 · 聽完換你說' : '12 個場景 · 從家裡練到市場'),
        trailing: const Icon(Icons.arrow_forward),
        onTap: () async {
          _pausePlayback();
          try {
            final lines = await _lines;
            final scenes = await _catalog;
            if (context.mounted) {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SceneMenu(book, lines, scenes),
                ),
              );
            }
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('無法載入家庭對話')));
            }
          }
        },
      ),
    );
  }
}

class SceneMenu extends StatefulWidget {
  final List<Scene> scenes;
  const SceneMenu(this.book, this.lines, this.scenes, {super.key});
  final Learning book;
  final Map<String, Entry> lines;
  @override
  State<SceneMenu> createState() => _SceneMenuState();
}

class _SceneMenuState extends State<SceneMenu> {
  String group = "全部";
  late Accent accent = widget.book.options.accent;
  @override
  Widget build(BuildContext context) {
    final progress = widget.book.replies;
    final visible = widget.scenes.where(
      (s) => group == '全部' || s.group == group,
    );
    final all = visible.expand((e) => e.turns);
    final due = all
        .where((t) => progress[replyKey(accent, t)]?.isDue ?? false)
        .toList();
    final remaining = all
        .where((t) => !progress.containsKey(replyKey(accent, t)))
        .toList();
    final recent = progress.keys.toList().reversed;
    final unfinished = visible.where((s) => s.turns.any(remaining.contains));
    final resume = recent
        .expand(
          (key) => unfinished.where(
            (s) => s.turns.any((t) => replyKey(accent, t) == key),
          ),
        )
        .firstOrNull;
    final next = resume ?? unfinished.firstOrNull;
    Widget lesson(String title, List<Turn> turns, {bool highlight = false}) {
      final practiced = turns
          .where((t) => progress.containsKey(replyKey(accent, t)))
          .length;
      return Card(
        color: highlight ? mint : Colors.white,
        elevation: 0,
        child: ListTile(
          title: Text(title),
          subtitle: Text('已練 $practiced / ${turns.length} 句'),
          trailing: const Icon(Icons.play_circle_outline, color: jade),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ReplyLesson(
                  book: widget.book,
                  accent: accent,
                  turns: turns,
                  lines: widget.lines,
                  title: title,
                ),
              ),
            );
            if (mounted) setState(() {});
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('家庭接話')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            SegmentedButton<Accent>(
              segments: [
                for (final a in Accent.values)
                  ButtonSegment(value: a, label: Text(a.label)),
              ],
              selected: {accent},
              onSelectionChanged: (s) => setState(() => accent = s.single),
            ),
            const SizedBox(height: 16),
            const Text('先聽家人說話，留 5 秒自己接話。想不到時再看提示。回答可以跟示範不同，不用開麥克風。'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final name in {'全部', ...widget.scenes.map((s) => s.group)})
                  ChoiceChip(
                    label: Text(name),
                    selected: name == group,
                    onSelected: (_) => setState(() => group = name),
                  ),
              ],
            ),
            if (due.isNotEmpty)
              lesson('今日接話複習', due, highlight: true)
            else if (next != null)
              lesson(
                '${resume == null ? "推薦" : "繼續"}・${next.title}',
                next.turns.where(remaining.contains).toList(),
                highlight: true,
              ),
            const SizedBox(height: 12),
            Text(
              '$group · ${visible.length} 個場景',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final l in visible) lesson(l.title, l.turns),
            const SizedBox(height: 20),
            const SelectableText(_credit),
          ],
        ),
      ),
    );
  }
}

class ReplyLesson extends StatefulWidget {
  const ReplyLesson({
    super.key,
    required this.book,
    required this.accent,
    required this.turns,
    required this.lines,
    required this.title,
    this.play,
  });
  final Learning book;
  final Accent accent;
  final List<Turn> turns;
  final Map<String, Entry> lines;
  final String title;
  final Future<void> Function(String)? play;
  @override
  State<ReplyLesson> createState() => _ReplyLessonState();
}

class _ReplyLessonState extends State<ReplyLesson> with WidgetsBindingObserver {
  static const channel = MethodChannel('hakka/voice');
  int index = 0, hint = 0, seconds = 0, token = 0;
  bool playing = false, saving = false, automatic = false;
  String? error;
  Timer? timer;
  Turn get turn => widget.turns[index];
  int choice = 0;
  bool reverse = false;
  String get question => reverse ? turn.answers[choice] : turn.prompt;
  String get response => reverse ? turn.prompt : turn.answers[choice];
  String keyOf(String n) => _clip(widget.accent, n);
  Entry line(String n) =>
      widget.lines[keyOf(n)] ?? const {"word": "（缺少教材）", "meaning": "暫無提示"};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) listen();
    });
  }

  void cancel() {
    token++;
    timer?.cancel();
    if (playing && widget.play == null) {
      unawaited(channel.invokeMethod<void>('halt'));
    }
    playing = false;
    seconds = 0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(cancel);
    }
  }

  Future<void> listen({bool answer = false}) async {
    cancel();
    final id = token;
    final key = keyOf(answer ? response : question);
    setState(() {
      playing = true;
      error = null;
      if (answer) hint = 3;
    });
    try {
      if (widget.play != null) {
        await widget.play!(key);
      } else {
        final data = await rootBundle.load('assets/replies/$key.mp3');
        final f = File('${Directory.systemTemp.path}/reply-$key.mp3');
        await f.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        if (id != token) return;
        await channel.invokeMethod<void>('sample', f.path);
      }
      if (id != token) return;
      setState(() {
        playing = false;
        seconds = 5;
      });
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => seconds--);
        if (seconds == 0) {
          t.cancel();
          if (!answer && !reverse && automatic && hint < 3) {
            unawaited(listen(answer: true));
          }
        }
      });
    } catch (_) {
      if (id == token) {
        setState(() {
          playing = false;
          error = '播放失敗，請重新播放。';
        });
      }
    }
  }

  Future<void> rate(ReplyRating rating) async {
    if (saving) return;
    cancel();
    setState(() => saving = true);
    try {
      await widget.book.reply(replyKey(widget.accent, turn), rating);
      if (!mounted) return;
      setState(() {
        index++;
        choice = 0;
        reverse = false;
        hint = 0;
        saving = false;
        error = null;
      });
      if (index < widget.turns.length) await listen();
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '未能儲存，請重試。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final end = index == widget.turns.length;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.accent.label} · ${widget.title}')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              key: ValueKey(index),
              padding: const EdgeInsets.all(18),
              children: [
                if (end) ...[
                  const Icon(Icons.celebration_outlined, size: 60, color: jade),
                  const Text('今天找個機會，用客語回家人一句。', textAlign: TextAlign.center),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('返回家庭接話'),
                  ),
                ] else ...[
                  LinearProgressIndicator(
                    value: (index + 1) / widget.turns.length,
                  ),
                  const SizedBox(height: 16),
                  Text('第 ${index + 1} / ${widget.turns.length} 句'),
                  Text(
                    turn.context,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      children: [
                        Text(
                          playing
                              ? '聽一聽'
                              : seconds > 0
                              ? '換你說 · $seconds 秒'
                              : reverse
                              ? '換你先開口'
                              : '試著用客語回答',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: mint),
                          onPressed: saving ? null : () => listen(),
                          icon: const Icon(Icons.replay),
                          label: Text(reverse ? '聽對方怎麼回' : '重聽家人的話'),
                        ),
                      ],
                    ),
                  ),
                  if (error != null) ...[
                    Text(error!),
                    TextButton(
                      onPressed: () {
                        cancel();
                        setState(() {
                          index++;
                          choice = hint = 0;
                          reverse = false;
                          error = null;
                        });
                        if (index < widget.turns.length) listen();
                      },
                      child: const Text('略過這句，不計進度'),
                    ),
                  ],
                  if (turn.answers.length > 1)
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, a) in turn.answers.indexed)
                          ChoiceChip(
                            label: Text(
                              hint > 0
                                  ? line(a)['meaning'].toString()
                                  : '回應 ${i + 1}',
                            ),
                            selected: i == choice,
                            onSelected: saving
                                ? null
                                : (_) {
                                    setState(() {
                                      choice = i;
                                      hint = 0;
                                    });
                                    listen();
                                  },
                          ),
                      ],
                    ),
                  if (!reverse)
                    TextButton.icon(
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('換我先說'),
                      onPressed: saving
                          ? null
                          : () {
                              cancel();
                              setState(() {
                                reverse = true;
                                hint = 0;
                                error = null;
                              });
                            },
                    )
                  else
                    TextButton(
                      onPressed: () {
                        setState(() {
                          reverse = false;
                          hint = 0;
                        });
                        listen();
                      },
                      child: const Text('換回接話'),
                    ),

                  if (hint >= 1)
                    Text(
                      '${reverse ? '對方回應' : '家人'}：${line(question)["meaning"]}\n你想說：${line(response)["meaning"]}',
                      style: const TextStyle(fontSize: 18, height: 1.7),
                    ),
                  if (hint == 2)
                    Text(
                      '開頭：${(line(response)["word"] as String).characters.first}…',
                      style: const TextStyle(
                        fontFamily: 'WenKaiTC',
                        fontSize: 26,
                      ),
                    ),
                  if (hint >= 3)
                    Card(
                      color: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          '${line(turn.prompt)["word"]}\n→ ${line(turn.answers[choice])["word"]}',
                          style: const TextStyle(
                            fontFamily: 'WenKaiTC',
                            fontSize: 24,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  if (hint < 3)
                    OutlinedButton(
                      onPressed: () => setState(() => hint++),
                      child: Text(['看華語提示', '提示第一個字', '顯示完整接話'][hint]),
                    ),
                  FilledButton.icon(
                    onPressed: saving ? null : () => listen(answer: true),
                    icon: const Icon(Icons.volume_up),
                    label: Text(reverse ? '聽開場示範' : '聽參考回答'),
                  ),
                  if (!reverse)
                    SwitchListTile(
                      value: automatic,
                      onChanged: (v) => setState(() => automatic = v),
                      title: const Text('留白後自動播放參考回答'),
                      subtitle: const Text('重聽或進入下一句時生效'),
                    ),
                  const Divider(),
                  const Text('剛才說得怎麼樣？'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final r in ReplyRating.values)
                        ActionChip(
                          label: Text(r.label),
                          onPressed:
                              saving ||
                                  playing ||
                                  error?.startsWith("播放失敗") == true
                              ? null
                              : () => rate(r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text('原音與例句：客家委員會・哈客網路學院'),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
