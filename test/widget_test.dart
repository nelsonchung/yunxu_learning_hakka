import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yunxu_learning_hakka/dictionary.dart';
import 'package:yunxu_learning_hakka/main.dart';

void main() {
  testWidgets('詞目、切腔保留查詢、詳情及授權', (tester) async {
    await tester.pumpWidget(
      HakkaApp(
        lookup: (accent, q, offset) async => [
          {
            'word': '胞衣',
            'seq': 2,
            'pronunciation': accent == Accent.hailu
                ? 'bau53 rhi53'
                : 'bau24 i24',
            'definition': '胎盤',
            'example': '測試例句',
          },
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('字庫搜尋'));
    await tester.pumpAndSettle();
    expect(find.text('bau53 rhi53'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '胞衣');
    await tester.tap(find.text('四縣腔'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '胞衣',
    );
    await tester.tap(find.text('bau24 i24'));
    await tester.pumpAndSettle();
    expect(find.text('測試例句'), findsOneWidget);
    await tester.tap(find.textContaining('CC BY-ND'));
    await tester.pumpAndSettle();
    expect(find.textContaining('禁止改作'), findsOneWidget);
  });

  testWidgets('過期查詢不得蓋掉新腔調結果', (tester) async {
    final delayed = Completer<List<Entry>>();
    await tester.pumpWidget(
      HakkaApp(
        lookup: (accent, q, offset) async {
          if (accent == Accent.hailu) return delayed.future;
          return [];
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('字庫搜尋'));
    await tester.pump();
    await tester.tap(find.text('四縣腔'));
    await tester.pumpAndSettle();
    delayed.complete([
      {'word': '舊結果'},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('舊結果'), findsNothing);
    expect(find.textContaining('查無'), findsOneWidget);
  });

  testWidgets('讀取失敗後能重試', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      HakkaApp(
        lookup: (accent, q, offset) async {
          if (calls++ == 0) throw StateError('test');
          return [
            {'word': '詞目'},
          ];
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('字庫搜尋'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('重新載入'));
    await tester.pumpAndSettle();
    expect(find.text('未收錄釋義'), findsOneWidget);
  });
}
