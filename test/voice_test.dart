import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/main.dart';

void main() {
  const channel = MethodChannel('hakka/voice');
  final calls = <String>[];
  bool denied = false;
  setUp(() {
    calls.clear();
    denied = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (denied && call.method == 'start') {
            throw PlatformException(code: 'denied');
          }
          return null;
        });
  });
  test('同序號、不同腔或快照已更動時不得錯配', () {
    const samples = {
      'hailu:6685': {'word': '多謝', 'file': 'hk0000002320-1-2.mp3'},
    };
    const row = {'seq': 6685, 'word': '多謝', 'audio': 'hk0000002320-1-2　'};
    expect(sampleFor(samples, Accent.hailu, row), 'hk0000002320-1-2.mp3');
    expect(sampleFor(samples, Accent.sixian, row), isNull);
    expect(sampleFor(samples, Accent.hailu, {...row, 'word': '其他'}), isNull);
    expect(sampleFor(samples, Accent.hailu, {...row, 'audio': ''}), isNull);
  });
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: VoicePractice(
            title: '海陸腔 · 胞衣',
            pronunciation: 'bau',
            file: null,
            autoReplay: true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('開始錄音'));
    await tester.pumpAndSettle();
  }

  testWidgets('缺原音仍可錄音，30 秒自動停止、回放與刪除', (tester) async {
    await open(tester);
    expect(find.textContaining('尚未收錄'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(calls, ['start', 'stop', 'replay']);
    await tester.tap(find.text('刪除錄音'));
    await tester.pumpAndSettle();
    expect(calls.last, 'clear');
    expect(find.text('回放錄音'), findsNothing);
  });
  testWidgets('拒絕權限可重新嘗試', (tester) async {
    denied = true;
    await open(tester);
    expect(find.textContaining('系統設定'), findsOneWidget);
    expect(find.text('開始錄音'), findsOneWidget);
  });
  testWidgets('切到背景清除錄音並取消計時', (tester) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 31));
    expect(calls, ['start', 'clear']);
    expect(find.text('開始錄音'), findsOneWidget);
  });

  testWidgets('首頁右上角設定提供原音、隱私與授權', (tester) async {
    await tester.pumpWidget(HakkaApp(lookup: (a, q, o) async => []));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    expect(find.text('錄音後自動回放'), findsOneWidget);
    expect(find.text('錄音隱私'), findsOneWidget);
    expect(find.text('資料來源與授權'), findsOneWidget);
    await tester.tap(find.text('離線真人發音'));
    await tester.pumpAndSettle();
    expect(find.textContaining('多謝'), findsOneWidget);
  });
}
