part of 'main.dart';

typedef Turn = ({String context, int prompt, int answer});
const lessons = <String, List<Turn>>{
  '早餐桌上': [
    (context: '早上進廚房，媽媽正在準備早餐。', prompt: 1, answer: 8),
    (context: '你剛起床，家人看你在找東西吃。', prompt: 5, answer: 7),
    (context: '家人要去買早餐，你沒有特別想吃的。', prompt: 9, answer: 10),
  ],
  '在家幫忙': [
    (context: '天色暗了，你正好站在開關旁。', prompt: 34, answer: 84),
    (context: '你幫忙開了燈，家人向你道謝。', prompt: 69, answer: 70),
    (context: '弟弟想自己換燈泡，電源還沒關。', prompt: 81, answer: 82),
  ],
  '家人聊天': [
    (context: '家人指著老照片裡一位陌生人。', prompt: 85, answer: 86),
    (context: '爸爸猜照片是在老家拍的，想跟你確認。', prompt: 79, answer: 78),
    (context: '家人問還有沒有其他照片，你不確定。', prompt: 77, answer: 78),
  ],
  '晚餐前後': [
    (context: '你剛吃過點心，家人準備要煮晚餐。', prompt: 5, answer: 6),
    (context: '媽媽想晚一點再開飯，你可以等。', prompt: 81, answer: 84),
    (context: '吃過晚餐後，長輩打電話來問候。', prompt: 67, answer: 8),
  ],
};
String replyKey(Accent a, Turn t) => '${a.name}:${t.prompt}-${t.answer}';
String _clip(Accent a, int n) => '${a == Accent.hailu ? 2 : 1}-$n';
final _lines = rootBundle
    .loadString('assets/replies/index.json')
    .then((s) => (jsonDecode(s) as Map).cast<String, Entry>());
const _credit =
    '客家委員會・哈客網路學院《生活客語百句》第一版\nhttps://elearning.hakka.gov.tw/hakka/living-sentence\nCC BY 4.0 · https://creativecommons.org/licenses/by/4.0/\n保留原句與原音，由每日講客另編情境及問答配對。';

class SceneEntry extends StatelessWidget {
  const SceneEntry(this.book, {super.key});
  final Learning book;
  @override
  Widget build(BuildContext context) {
    final due = book.replies.values.where((r) => r.isDue).length;
    return Card(
      color: mint,
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.forum_outlined),
        title: const Text(
          '今天跟家人講一句',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(due > 0 ? '$due 句待複習 · 聽完換你說' : '聽得懂，講得出。從早餐桌開始'),
        trailing: const Icon(Icons.arrow_forward),
        onTap: () async {
          _pausePlayback();
          try {
            final lines = await _lines;
            if (context.mounted) {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => SceneMenu(book, lines)),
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
  const SceneMenu(this.book, this.lines, {super.key});
  final Learning book;
  final Map<String, Entry> lines;
  @override
  State<SceneMenu> createState() => _SceneMenuState();
}

class _SceneMenuState extends State<SceneMenu> {
  late Accent accent = widget.book.options.accent;
  @override
  Widget build(BuildContext context) {
    final progress = widget.book.replies;
    final due = lessons.values
        .expand((e) => e)
        .where((t) => progress[replyKey(accent, t)]?.isDue ?? false)
        .toList();
    Widget lesson(String title, List<Turn> turns) {
      final practiced = turns
          .where((t) => progress.containsKey(replyKey(accent, t)))
          .length;
      return Card(
        color: Colors.white,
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
            if (due.isNotEmpty) lesson('今日接話複習', due),
            for (final l in lessons.entries) lesson(l.key, l.value),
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
  String keyOf(int n) => _clip(widget.accent, n);
  Entry line(int n) => widget.lines[keyOf(n)]!;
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
    final key = keyOf(answer ? turn.answer : turn.prompt);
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
          if (!answer && automatic && hint < 3) unawaited(listen(answer: true));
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
                          label: const Text('重聽家人的話'),
                        ),
                      ],
                    ),
                  ),
                  if (error != null) Text(error!),
                  if (hint >= 1)
                    Text(
                      '家人：${line(turn.prompt)["meaning"]}\n你想說：${line(turn.answer)["meaning"]}',
                      style: const TextStyle(fontSize: 18, height: 1.7),
                    ),
                  if (hint == 2)
                    Text(
                      '開頭：${(line(turn.answer)["word"] as String).characters.first}…',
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
                          '${line(turn.prompt)["word"]}\n→ ${line(turn.answer)["word"]}',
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
                    label: const Text('聽參考回答'),
                  ),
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
                          onPressed: saving || playing ? null : () => rate(r),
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
