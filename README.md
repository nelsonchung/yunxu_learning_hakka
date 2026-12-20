# 每日講客 v0.3

Flutter 離線學習版整合文字辭典、單字卡與間隔複習。支援海陸腔和四縣腔，預設海陸腔。切換時保留查詢內容。可輸入詞目、華語釋義、原始數字調值拼音或不帶調值的拼音，例如「胞衣」、「胎盤」、「bau53 rhi53」與「bau rhi」。每次載入 40 筆，點選詞條可查看例句及資料來源。

## 聽原音與錄音跟讀

iOS 與 Android 各可離線播放海陸腔、四縣腔各 50 筆教育部真人原音。到「字庫搜尋」找「多謝」或「阿爸」，打開詞條詳情，或在單字卡翻面後練習。完整清單見[原音索引](assets/voice/index.json)。未收錄的詞條仍可自行跟讀，不借用其他腔調的錄音。

1. 播放原音，聽清楚音讀與聲調。
2. 點選錄音並允許麥克風權限，跟著念一次。可提前停止，最長 30 秒。
3. 回放自己的聲音，再聽原音比較。右上角「設定」可切換錄音結束後自動回放。

錄音只暫存在本機，可手動刪除。離開練習或切到背景時會清除。App 不上傳錄音，也不提供發音評分。拒絕麥克風權限仍可聽原音。

## 從收藏到複習

第一次使用時，到「字庫搜尋」找一個詞並收藏，再到「單字列表」打開單字卡。先回想詞義，翻面核對答案後再自評。

| 分頁 | 用途 |
|---|---|
| 今日複習 | 練習今天到期及先前漏掉的單字。新收藏的單字從隔天開始排入。 |
| 單字列表 | 查看收藏與複習進度，想提前練習也可以從這裡開始。 |
| 字庫搜尋 | 依腔調搜尋辭典、查看詳情與收藏詞條。 |
| 紀錄 | 回顧每次複習的詞目、腔調與自評。 |

### 如何安排下一次複習

參考英文版的艾賓浩斯遺忘曲線設計，收藏當天算第 0 天。若每次都準時選「記得」，複習日為第 **1、2、3、5、8、13、21、39** 天。這些數字是從收藏日起算的天數。提前或延後自評時，下一次間隔從實際作答日計算。

- **忘記**　回到第一階段，明天再練。
- **困難**　留在目前階段，間隔減半並向上取整，至少隔一天。
- **記得**　前進一個階段。
- **簡單**　前進兩個階段。

走完八個階段就結束本輪排程。收藏與紀錄保存在本機獨立的 SQLite 資料庫，以腔調和原始序號區分詞條。取消收藏會移出複習清單，過去的作答紀錄仍保留。本版沒有跨裝置同步。

## 建置

使用具備 Dart 3.14 以上相容版本的 Flutter SDK 和 Python 3.9+。新環境請在專案根目錄依序執行以下指令。首次取得 ODS 和開發套件需要網路，完成安裝後 App 查詢可完全離線。

```sh
python3 hakka-poc/import_dictionary.py --download
flutter pub get
flutter devices
flutter run -d macos
```

iOS 模擬器、Android 裝置請將 macos 換成裝置 ID。此原型使用 sqflite，不支援 Web。原始 ODS 和生成的 assets/dictionary/ 未納入 Git。已有 hakka-poc/data/raw/ 時可省略 --download 離線重建。上游檔變更時匯入會拒絕未知版本，請先查核授權、欄位、筆數與雜湊。

## 驗證

```sh
python3 -m unittest discover -s hakka-poc
flutter analyze
flutter test
```

macOS 可額外執行原生 SQLite 驗證。測試會在暫存目錄查詢兩腔「胞衣」、收藏、自評並關閉重開學習資料庫。看到 `PASS` 後，以預設入口重建 App。

```sh
flutter build macos --debug -t tools/check_learning.dart
build/macos/Build/Products/Debug/yunxu_learning_hakka.app/Contents/MacOS/yunxu_learning_hakka
flutter build macos --debug -t lib/main.dart
```

匯入時比對每一欄、檢查序號與 SQLite 完整性，並按序號等距抽取各 100 筆。自動檢查只確認欄位完整與轉存一致，未判定翻譯或音讀正確性。詳見[匯入報告](hakka-poc/reports/import.json)。

## 來源

© 中華民國教育部[《臺灣客語辭典》](https://hakkadict.moe.edu.tw/resource_download/)，依[創用 CC 姓名標示─禁止改作 3.0 臺灣](https://creativecommons.org/licenses/by-nd/3.0/tw/)使用。詳見[授權查核](docs/dictionary-license.md)。文字與隨附的原始 MP3 均受上述授權規範。學習與跟讀無需雲端服務。

客語字形使用[霞鶩文楷繁體版](https://github.com/lxgw/LxgwWenkaiTC)，原始字型隨附 [SIL OFL 1.1](assets/fonts/OFL.txt)。
