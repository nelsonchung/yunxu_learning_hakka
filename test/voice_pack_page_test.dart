import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/learning.dart';
import 'package:yunxu_learning_hakka/main.dart';
import 'package:yunxu_learning_hakka/voice_pack_page.dart';
import 'package:yunxu_learning_hakka/voice_packs.dart';

class _Packs extends ChangeNotifier implements VoicePackManager {
  @override
  String? loadError;
  @override
  bool get ready => loadError == null;
  int loads = 0;
  final calls = <String>[];
  final data = {
    Accent.hailu: PackStatus(count: 11000, total: 250000000),
    Accent.sixian: PackStatus(
      count: 10800,
      total: 220000000,
      used: 220000000,
      installed: true,
    ),
  };
  @override
  PackStatus status(Accent accent) => data[accent]!;
  @override
  Future<void> load() async {
    loads++;
  }

  @override
  Future<void> download(Accent accent) async {
    calls.add('download ${accent.name}');
    data[accent] = PackStatus(
      count: 11000,
      total: 250000000,
      used: 25000000,
      busy: true,
    );
    notifyListeners();
  }

  @override
  void pause(Accent accent) {
    calls.add('pause ${accent.name}');
    data[accent] = PackStatus(count: 11000, total: 250000000, used: 25000000);
    notifyListeners();
  }

  @override
  Future<void> remove(Accent accent) async {
    calls.add('remove ${accent.name}');
    data[accent] = PackStatus(count: 10800, total: 220000000);
    notifyListeners();
  }
}

void main() {
  late _Packs manager;
  setUp(() => manager = _Packs());
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: VoicePackPage(manager: manager)));
    await tester.pumpAndSettle();
    expect(manager.loads, 1);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('首頁引導先選腔再確認，略過不下載且不重複提醒', (tester) async {
    final book = Learning();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: VoiceGuide(book, manager))),
    );
    expect(find.textContaining('海陸腔 尚需 250.0 MB'), findsOneWidget);
    expect(find.textContaining('四縣腔 尚需'), findsNothing);
    await tap(tester, '選擇語音包');
    expect(manager.calls, isEmpty);
    await tap(tester, '下載語音包');
    expect(manager.calls, isEmpty);
    await tap(tester, '取消');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, '先不用');
    expect(book.guideDismissed, isTrue);
    expect(manager.calls, isEmpty);
    expect(find.text('選擇語音包'), findsNothing);
  });
  testWidgets('兩腔皆下載完成時不再顯示引導', (tester) async {
    manager.data[Accent.hailu] = manager.data[Accent.sixian]!;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: VoiceGuide(Learning(), manager))),
    );
    expect(find.text('選擇語音包'), findsNothing);
  });
  testWidgets('下載前確認流量，暫停後可繼續，已使用空間含部分下載', (tester) async {
    await open(tester);
    expect(find.text('220.0 MB'), findsOneWidget);
    await tap(tester, '下載語音包');
    expect(find.textContaining('Wi-Fi'), findsOneWidget);
    await tap(tester, '取消');
    expect(manager.calls, isEmpty);
    await tap(tester, '下載語音包');
    await tap(tester, '確認下載');
    expect(find.text('245.0 MB'), findsOneWidget);
    await tap(tester, '暫停下載');
    expect(find.text('刪除已下載部分'), findsOneWidget);
    await tap(tester, '繼續下載');
    await tap(tester, '確認下載');
    expect(manager.calls, ['download hailu', 'pause hailu', 'download hailu']);
  });

  testWidgets('小螢幕可刪除單一語音包，取消不移除檔案', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester);
    await tap(tester, '刪除語音包');
    expect(find.text('刪除四縣腔語音包？'), findsOneWidget);
    await tap(tester, '取消');
    expect(manager.calls, isEmpty);
    await tap(tester, '刪除語音包');
    await tap(tester, '確認刪除');
    expect(manager.calls, ['remove sixian']);
    expect(find.text('刪除語音包'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('載入錯誤可重試', (tester) async {
    manager.loadError = '讀取失敗';
    await open(tester);
    expect(find.text('讀取失敗'), findsOneWidget);
    await tap(tester, '重新載入');
    expect(manager.loads, 2);
  });
}
