import 'package:material_ui/material_ui.dart';

import 'dictionary.dart';
import 'voice_packs.dart';

String _size(int bytes) {
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
  return '${(bytes / 1000000).toStringAsFixed(1)} MB';
}

class VoicePackPage extends StatefulWidget {
  const VoicePackPage({super.key, required this.manager});
  final VoicePackManager manager;

  @override
  State<VoicePackPage> createState() => _VoicePackPageState();
}

class _VoicePackPageState extends State<VoicePackPage> {
  VoicePackManager get manager => widget.manager;

  @override
  void initState() {
    super.initState();
    manager.load();
  }

  Future<void> _confirm(Accent accent, {required bool remove}) async {
    final status = manager.status(accent);
    final action = remove ? '刪除' : '下載';
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('$action${accent.label}語音包？'),
        content: Text(
          remove
              ? '將移除 ${_size(status.used)} 的語音資料。收藏、複習進度與內建 100 份原音不受影響。'
              : '將從教育部辭典逐檔下載剩餘 ${status.count - status.completed} 份原音，約 ${_size(status.total - status.used)}。建議使用 Wi-Fi 並預留額外空間。切到背景會暫停，可稍後繼續下載。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('確認$action'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    if (remove) {
      await manager.remove(accent);
    } else {
      await manager.download(accent);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('離線語音管理')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: manager,
        builder: (context, _) {
          if (manager.loadError != null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(manager.loadError!),
                  TextButton(
                    onPressed: manager.load,
                    child: const Text('重新載入'),
                  ),
                ],
              ),
            );
          }
          if (!manager.ready) {
            return const Center(child: CircularProgressIndicator());
          }
          final used = Accent.values.fold<int>(
            0,
            (sum, a) => sum + manager.status(a).used,
          );
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onSurface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.all(20),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '語音包已使用空間',
                          style: TextStyle(color: Colors.white),
                        ),
                        Text(
                          _size(used),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 28,
                          ),
                        ),
                        const Text(
                          '含未完成的下載，不含 App 內建原音。',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  for (final accent in Accent.values)
                    _pack(accent, manager.status(accent)),
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('已下載的原音可先離線播放，不必等整包完成。刪除語音包後，內建 100 份原音不受影響。'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _pack(Accent accent, PackStatus status) {
    final fraction = status.total > 0
        ? (status.used / status.total).clamp(0.0, 1.0)
        : 0.0;
    final label = status.deleting
        ? '刪除中'
        : status.installed
        ? '已下載'
        : status.busy
        ? '下載中'
        : status.used > 0
        ? '未完成'
        : '尚未下載';
    return Card(
      key: ValueKey(accent),
      color: Colors.white,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(accent.label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text('${status.completed} / ${status.count} 份原音 · $label'),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: status.deleting ? null : fraction,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 6),
            Text('${_size(status.used)} / ${_size(status.total)}'),
            if (status.error != null)
              Text(
                status.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (!status.deleting && status.busy)
                  OutlinedButton(
                    onPressed: () => manager.pause(accent),
                    child: const Text('暫停下載'),
                  ),
                if (!status.busy) ...[
                  if (!status.installed)
                    FilledButton.icon(
                      onPressed: () => _confirm(accent, remove: false),
                      icon: const Icon(Icons.download),
                      label: Text(
                        status.error != null
                            ? '重試下載'
                            : status.used > 0
                            ? '繼續下載'
                            : '下載語音包',
                      ),
                    ),
                  if (status.used > 0)
                    TextButton.icon(
                      onPressed: () => _confirm(accent, remove: true),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(status.installed ? '刪除語音包' : '刪除已下載部分'),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
