part of 'main.dart';

const _audio = MethodChannel('hakka/voice');
final _player = Player(
  resolve: (track) async {
    final file = sampleFor(await _samples, track.accent, track.row);
    if (file != null) return _samplePath(file);
    return VoicePacks.shared.ensureWord(track.accent, track.row);
  },
  sample: (path) => _audio.invokeMethod<void>('sample', path),
  speak: (text) => _audio.invokeMethod<void>('speak', text),
  halt: () => _audio.invokeMethod<void>('halt'),
);

void _pausePlayback() {
  if (_mobile && _player.current != null && !_player.finished) _player.pause();
}

class WordActions extends StatelessWidget {
  const WordActions(this.book, this.accent, this.row, {super.key});
  final Learning book;
  final Accent accent;
  final Entry row;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_mobile)
        FutureBuilder(
          future: _samples,
          builder: (context, snapshot) {
            final packs = VoicePacks.shared;
            return ListenableBuilder(
              listenable: packs,
              builder: (context, _) {
                final local =
                    sampleFor(snapshot.data ?? {}, accent, row) != null ||
                    packs.available(accent, row).isNotEmpty;
                final download = !local && packs.supports(accent, row);
                final unavailable =
                    value(row, 'audio').isEmpty ||
                    (!local && !download && snapshot.hasData && packs.ready);
                return IconButton(
                  tooltip: unavailable
                      ? '暫無原音'
                      : download
                      ? '下載並播放這個詞'
                      : '播放客語',
                  color: jade,
                  icon: Icon(
                    unavailable
                        ? Icons.volume_off_outlined
                        : download
                        ? Icons.download_outlined
                        : Icons.volume_up_outlined,
                  ),
                  onPressed: unavailable
                      ? () => ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('此詞暫無可取得的原音，下載整包也不包含此詞。可搜尋「多謝」試聽。'),
                            ),
                          )
                      : () => _player.start(
                          [(accent: accent, row: row)],
                          book.options,
                          single: true,
                        ),
                );
              },
            );
          },
        ),
      Bookmark(book, accent, row),
    ],
  );
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.controller});
  final Player? controller;
  @override
  Widget build(BuildContext context) {
    if (controller == null && !_mobile) return const SizedBox.shrink();
    final p = controller ?? _player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final track = p.current;
        if (track == null) return const SizedBox.shrink();
        final play = p.paused || p.finished;
        return Material(
          color: ink,
          child: SafeArea(
            top: false,
            bottom: false,
            child: IconTheme(
              data: const IconThemeData(color: Colors.white),
              child: Padding(
                padding: const EdgeInsets.only(left: 14, top: 6, bottom: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                value(track.row, 'word'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'WenKaiTC',
                                  color: Colors.white,
                                  fontSize: 20,
                                ),
                              ),
                              Text(
                                '${track.accent.label} · ${p.index + 1}/${p.length}',
                                style: const TextStyle(color: mint),
                              ),
                            ],
                          ),
                        ),
                        if (p.length > 1)
                          IconButton(
                            tooltip: '上一首',
                            color: Colors.white,
                            onPressed: p.previous,
                            icon: const Icon(Icons.skip_previous),
                          ),
                        IconButton(
                          tooltip: play ? '繼續播放' : '暫停',
                          color: mint,
                          onPressed: play ? p.resume : p.pause,
                          icon: Icon(
                            play
                                ? Icons.play_circle_filled
                                : Icons.pause_circle_filled,
                            size: 34,
                          ),
                        ),
                        if (p.length > 1)
                          IconButton(
                            tooltip: '下一首',
                            color: Colors.white,
                            onPressed: p.next,
                            icon: const Icon(Icons.skip_next),
                          ),
                        IconButton(
                          tooltip: '關閉播放器',
                          color: Colors.white,
                          onPressed: p.stop,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    Text(
                      '${p.status}  ${value(track.row, 'pronunciation')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white),
                    ),
                    if (p.warning != null)
                      Text(
                        p.warning!,
                        style: const TextStyle(color: Color(0xffffdb96)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> _settings(BuildContext context, Learning book) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => PlaybackSettings(book)),
    );

class PlaybackSettings extends StatefulWidget {
  const PlaybackSettings(this.book, {super.key});
  final Learning book;
  @override
  State<PlaybackSettings> createState() => _PlaybackSettingsState();
}

class _PlaybackSettingsState extends State<PlaybackSettings> {
  late PlayOptions draft = widget.book.options;
  bool busy = false;
  void change(String key, Object v) =>
      setState(() => draft = PlayOptions.fromMap({...draft.toMap(), key: v}));
  Widget number(
    String label,
    String key,
    int value,
    int min,
    int max,
    String unit,
  ) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        tooltip: '減少$label',
        onPressed: value > min ? () => change(key, value - 1) : null,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      Text('$value $unit'),
      IconButton(
        tooltip: '增加$label',
        onPressed: value < max ? () => change(key, value + 1) : null,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('播放設定')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('連播腔調'),
          SegmentedButton<Accent>(
            segments: [
              for (final a in Accent.values)
                ButtonSegment(value: a, label: Text(a.label)),
            ],
            selected: {draft.accent},
            onSelectionChanged: (s) => change('accent', s.single.name),
          ),
          number('客語重複次數', 'repeats', draft.repeats, 1, 5, '次'),
          number('同詞間隔', 'gap', draft.gap, 0, 10, '秒'),
          number('換詞間隔', 'interval', draft.interval, 0, 10, '秒'),
          SwitchListTile(
            title: const Text('朗讀華語釋義'),
            subtitle: const Text('使用已安裝的華語語音，未安裝時只播客語。'),
            value: draft.mandarin,
            onChanged: (v) => change('mandarin', v),
          ),
          if (draft.mandarin)
            SwitchListTile(
              title: const Text('先播華語'),
              subtitle: const Text('關閉時在第一次客語後朗讀華語。'),
              value: draft.mandarinFirst,
              onChanged: (v) => change('mandarinFirst', v),
            ),
          SwitchListTile(
            title: const Text('隨機順序'),
            value: draft.shuffle,
            onChanged: (v) => change('shuffle', v),
          ),
          SwitchListTile(
            title: const Text('循環播放'),
            value: draft.loop,
            onChanged: (v) => change('loop', v),
          ),
          const Text('下次連播生效。單詞喇叭只播一次客語。缺少原音時會向教育部下載並保留在本機，可能使用行動數據。'),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await widget.book.setOptions(draft);
                      if (context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (!context.mounted) return;
                      setState(() => busy = false);
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('設定儲存失敗')));
                    }
                  },
            child: const Text('儲存設定'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _chooseQueue(BuildContext context, Learning book) async {
  final options = book.options;
  final accent = options.accent;
  final saved = [
    for (final c in book.cards)
      if (c.accent == accent) c,
  ];
  final wrong = {
    for (final m in book.mistakes)
      if (m.accent == accent) m.row['seq']: m.row,
  };
  final lists = <String, List<Entry>>{
    '今日複習': [
      for (final c in saved)
        if (c.isDue) c.row,
    ],
    '我的收藏': [for (final c in saved) c.row],
    '錯題複習': wrong.values.toList(),
  };
  final selection = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('${accent.label} · 連續播放'),
              subtitle: const Text('缺少快取時會下載原音。聆聽不變更複習進度。'),
              trailing: IconButton(
                tooltip: '播放設定',
                onPressed: () => Navigator.pop(sheet, '設定'),
                icon: const Icon(Icons.tune),
              ),
            ),
            for (final entry in lists.entries)
              ListTile(
                title: Text(entry.key),
                subtitle: Text('${entry.value.length} 個詞目'),
                trailing: const Icon(Icons.play_arrow),
                onTap: entry.value.isEmpty
                    ? null
                    : () => Navigator.pop(sheet, entry.key),
              ),
            ListTile(
              title: const Text('隨機學習'),
              subtitle: const Text('從本機原音抽選最多 20 個詞目'),
              trailing: const Icon(Icons.shuffle),
              onTap: () => Navigator.pop(sheet, '隨機'),
            ),
          ],
        ),
      ),
    ),
  );
  if (selection == null || !context.mounted) return;
  if (selection == '設定') {
    await _settings(context, book);
    if (context.mounted) await _chooseQueue(context, book);
    return;
  }
  try {
    List<Entry> rows;
    if (selection == '隨機') {
      final samples = await _samples;
      final packs = VoicePacks.shared;
      await packs.load();
      final pool = await _dictionary.quizPool(accent)
        ..shuffle();
      rows = pool
          .where(
            (row) =>
                sampleFor(samples, accent, row) != null ||
                packs.available(accent, row).isNotEmpty,
          )
          .take(20)
          .toList();
    } else {
      rows = lists[selection]!;
    }
    if (!context.mounted) return;
    if (rows.isEmpty) throw StateError('empty');
    _player.start([
      for (final row in rows) (accent: accent, row: row),
    ], options);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('無法載入播放清單')));
    }
  }
}
