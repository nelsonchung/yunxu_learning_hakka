part of 'main.dart';

bool get _mobile => Platform.isAndroid || Platform.isIOS;

final _samples = rootBundle
    .loadString('assets/voice/index.json')
    .then((text) => (jsonDecode(text) as Map).cast<String, Entry>());

String? sampleFor(Map<String, Entry> samples, Accent accent, Entry row) {
  final item = samples['${accent.name}:${row['seq']}'];
  final name = value(row, 'audio');
  if (item == null || item['word'] != row['word'] || name.isEmpty) return null;
  final file = name.endsWith('.mp3') ? name : '$name.mp3';
  return item['file'] == file ? file : null;
}

Future<String> _samplePath(String name) async {
  final data = await rootBundle.load('assets/voice/$name');
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  return file.path;
}

class SettingsButton extends StatelessWidget {
  const SettingsButton(this.book, {super.key, this.color});
  final Learning book;
  final Color? color;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '設定',
    icon: Icon(Icons.settings_outlined, color: color),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('設定')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ListenableBuilder(
                  listenable: book,
                  builder: (context, _) => SwitchListTile(
                    title: const Text('錄音後自動回放'),
                    subtitle: Text(
                      _mobile ? '停止錄音後，立即播放自己的聲音。' : '錄音跟讀支援 iOS 與 Android。',
                    ),
                    value: book.autoReplay,
                    onChanged: !_mobile
                        ? null
                        : (enabled) async {
                            try {
                              await book.setAutoReplay(enabled);
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('設定儲存失敗')),
                                );
                              }
                            }
                          },
                  ),
                ),
                if (_mobile)
                  ListTile(
                    leading: const Icon(Icons.tune),
                    title: const Text('播放設定'),
                    onTap: () => _settings(context, book),
                  ),
                const ListTile(
                  title: Text('錄音隱私'),
                  subtitle: Text(
                    '按下錄音才會使用麥克風，每次最長 30 秒。錄音只暫存在本機，重錄、離開跟讀或切到背景時清除，不會上傳。',
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: const Text('離線語音管理'),
                  subtitle: Text(
                    _mobile ? '下載海陸腔、四縣腔原音或管理使用空間。' : '分腔下載支援 iOS 與 Android。',
                  ),
                  onTap: !_mobile
                      ? null
                      : () => openVoicePacks(context, VoicePacks.shared),
                ),
                FutureBuilder(
                  future: _samples,
                  builder: (_, snapshot) => ExpansionTile(
                    title: const Text('離線真人發音'),
                    subtitle: const Text('以下 50 個詞目已內建兩腔原音，無需下載。'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          snapshot.data?.values
                                  .map((e) => e['word'])
                                  .toSet()
                                  .join('、') ??
                              '暫無原音清單',
                        ),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('資料來源與授權'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => const SourcesDialog(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class PracticeButton extends StatelessWidget {
  const PracticeButton(this.book, this.accent, this.row, {super.key});
  final Learning book;
  final Accent accent;
  final Entry row;
  @override
  Widget build(BuildContext context) {
    if (!_mobile) return const SizedBox.shrink();
    return FutureBuilder(
      future: _samples,
      builder: (context, snapshot) {
        final bundled = sampleFor(snapshot.data ?? {}, accent, row);
        final packs = VoicePacks.shared;
        return ListenableBuilder(
          listenable: packs,
          builder: (context, _) {
            final files = packs.available(accent, row);
            final missing = bundled == null && files.isEmpty;
            final canFetch = missing && packs.supports(accent, row);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canFetch)
                  TextButton.icon(
                    icon: const Icon(Icons.download),
                    label: const Text('下載並播放這個詞'),
                    onPressed: () => _player.start(
                      [(accent: accent, row: row)],
                      book.options,
                      single: true,
                    ),
                  ),
                if (missing && !canFetch && packs.ready && snapshot.hasData)
                  const Text('此詞暫無可取得的原音，仍可錄音練習。'),
                OutlinedButton.icon(
                  icon: Icon(
                    bundled == null && files.isEmpty
                        ? Icons.mic_none
                        : Icons.volume_up_outlined,
                  ),
                  label: Text(
                    bundled == null && files.isEmpty ? '錄音跟讀' : '聽原音與跟讀',
                  ),
                  onPressed: () {
                    _pausePlayback();
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => VoicePractice(
                        title: '${accent.label} · ${row['word']}',
                        pronunciation: value(row, 'pronunciation'),
                        file: bundled,
                        downloaded: files,
                        accent: accent,
                        autoReplay: book.autoReplay,
                      ),
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class VoicePractice extends StatefulWidget {
  const VoicePractice({
    super.key,
    required this.title,
    required this.pronunciation,
    required this.file,
    this.downloaded = const [],
    this.accent,
    required this.autoReplay,
  });
  final String title, pronunciation;
  final String? file;
  final List<String> downloaded;
  final Accent? accent;
  final bool autoReplay;
  @override
  State<VoicePractice> createState() => _VoicePracticeState();
}

class _VoicePracticeState extends State<VoicePractice>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('hakka/voice');
  Timer? timer;
  int epoch = 0, seconds = 0;
  bool recorded = false, recording = false;
  String? pending, error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void reset() {
    epoch++;
    timer?.cancel();
    recording = recorded = false;
    pending = null;
    unawaited(
      channel.invokeMethod<void>('clear').catchError((Object e) {
        debugPrint('Voice cleanup: $e');
      }),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(reset);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    reset();
    super.dispose();
  }

  Future<void> run(String method, [String? downloaded]) async {
    final token = ++epoch;
    timer?.cancel();
    setState(() {
      pending = method;
      error = null;
    });
    try {
      String? path;
      if (downloaded != null) {
        path = await VoicePacks.shared.playbackPath(widget.accent!, downloaded);
        if (epoch != token) return;
      } else if (method == 'sample') {
        path = await _samplePath(widget.file!);
        if (epoch != token) return;
      }
      await channel.invokeMethod<void>(method, path);
      if (epoch != token) return;
      switch (method) {
        case 'start':
          recording = true;
          recorded = false;
          seconds = 0;
          timer = Timer.periodic(const Duration(seconds: 1), (_) {
            setState(() => seconds++);
            if (seconds >= 30) unawaited(run('stop'));
          });
        case 'stop':
          recording = false;
          recorded = true;
          if (widget.autoReplay) {
            await run('replay');
            return;
          }
        case 'clear':
          recorded = false;
      }
    } catch (e) {
      if (epoch != token) return;
      if (method != 'sample') {
        reset();
      }
      error = e is PlatformException && e.code == 'denied'
          ? '請在系統設定中允許「每日講客」使用麥克風。'
          : '無法錄音或播放，請再試一次。';
      setState(() => pending = null);
      return;
    }
    if (epoch == token) setState(() => pending = null);
  }

  @override
  Widget build(BuildContext context) {
    final idle = pending == null && !recording;
    final playing = pending == 'sample' || pending == 'replay';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 24, fontFamily: 'WenKaiTC'),
            ),
            Text(
              widget.pronunciation,
              style: const TextStyle(color: jade, fontSize: 18),
            ),
            const SizedBox(height: 16),
            if (playing)
              OutlinedButton.icon(
                onPressed: () => run('halt'),
                icon: const Icon(Icons.stop),
                label: Text(pending == 'sample' ? '停止原音' : '停止回放'),
              )
            else if (widget.downloaded.isNotEmpty)
              for (final (i, name) in widget.downloaded.indexed)
                OutlinedButton.icon(
                  onPressed: idle ? () => run('sample', name) : null,
                  icon: const Icon(Icons.volume_up),
                  label: Text(
                    widget.downloaded.length == 1 ? '播放真人原音' : '播放原音 ${i + 1}',
                  ),
                )
            else if (widget.file != null)
              OutlinedButton.icon(
                onPressed: idle ? () => run('sample') : null,
                icon: const Icon(Icons.volume_up),
                label: const Text('播放真人原音'),
              )
            else
              const Text('本詞尚未收錄此腔調的原音。'),
            FilledButton.icon(
              onPressed: pending != null
                  ? null
                  : () => run(recording ? 'stop' : 'start'),
              icon: Icon(recording ? Icons.stop : Icons.mic),
              label: Text(
                recording
                    ? '停止錄音 · $seconds 秒'
                    : recorded
                    ? '重新錄音'
                    : '開始錄音',
              ),
            ),
            if (recorded)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: idle ? () => run('replay') : null,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('回放錄音'),
                  ),
                  TextButton.icon(
                    onPressed: idle ? () => run('clear') : null,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('刪除錄音'),
                  ),
                ],
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 10),
            const Text('限時 30 秒，錄音僅存本機。離開跟讀或切到背景即清除。'),
            for (final source in [
              if (widget.file != null) widget.file!,
              ...widget.downloaded,
            ]) ...[
              const Divider(),
              SelectableText(
                '教育部《臺灣客語辭典》 · CC BY-ND 3.0 TW\nhttps://hakkadict.moe.edu.tw/static/audio/$source\nhttps://creativecommons.org/licenses/by-nd/3.0/tw/',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> openVoicePacks(BuildContext context, VoicePackManager manager) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => VoicePackPage(manager: manager)),
    );

class VoiceGuide extends StatelessWidget {
  const VoiceGuide(this.book, this.manager, {super.key});
  final Learning book;
  final VoicePackManager manager;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([book, manager]),
    builder: (context, _) {
      if (book.guideDismissed || !manager.ready) return const SizedBox.shrink();
      final pending = Accent.values
          .where((a) => !manager.status(a).installed)
          .toList();
      if (pending.isEmpty) return const SizedBox.shrink();
      final active = pending.any((a) => manager.status(a).busy);
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        color: const Color(0xffe3f3e9),
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                active ? '正在下載離線語音' : '要先下載離線語音嗎？',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text('已內建 100 份原音。也可以先不下載，點詞目旁的下載圖示逐詞取得。沒有原音的詞會顯示靜音圖示。'),
              const SizedBox(height: 6),
              Text(
                pending
                    .map((a) {
                      final s = manager.status(a);
                      return '${a.label} 尚需 ${((s.total - s.used) / 1000000).toStringAsFixed(1)} MB';
                    })
                    .join('　'),
              ),
              Wrap(
                spacing: 6,
                children: [
                  FilledButton(
                    onPressed: () => openVoicePacks(context, manager),
                    child: Text(active ? '查看進度' : '選擇語音包'),
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        final a = book.options.accent;
                        final row = (await _dictionary.search(
                          a,
                          '多謝',
                          0,
                        )).first;
                        if (context.mounted) {
                          _player.start(
                            [(accent: a, row: row)],
                            book.options,
                            single: true,
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('無法載入試聽詞目')),
                          );
                        }
                      }
                    },
                    child: const Text('試聽「多謝」'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await book.dismissGuide();
                        messenger.showSnackBar(
                          const SnackBar(content: Text('隨時可從「設定 → 離線語音管理」下載。')),
                        );
                      } catch (_) {
                        messenger.showSnackBar(
                          const SnackBar(content: Text('未能儲存偏好，請重試。')),
                        );
                      }
                    },
                    child: Text(active ? '隱藏提醒' : '先不用'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
