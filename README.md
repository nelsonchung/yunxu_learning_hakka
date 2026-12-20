# Yunxu 客語辭典

Flutter 離線文字辭典。支援海陸腔和四縣腔，預設海陸腔。切換時保留查詢內容。可輸入詞目、華語釋義、原始數字調值拼音或不帶調值的拼音，例如「胞衣」、「胎盤」、「bau53 rhi53」與「bau rhi」。每次載入 40 筆，點選詞條可查看例句及資料來源。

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

匯入時比對每一欄、檢查序號與 SQLite 完整性，並按序號等距抽取各 100 筆。自動檢查只確認欄位完整與轉存一致，未判定翻譯或音讀正確性。詳見[匯入報告](hakka-poc/reports/import.json)。

## 來源

© 中華民國教育部[《臺灣客語辭典》](https://hakkadict.moe.edu.tw/resource_download/)，依[創用 CC 姓名標示─禁止改作 3.0 臺灣](https://creativecommons.org/licenses/by-nd/3.0/tw/)使用。詳見[授權查核](docs/dictionary-license.md)。本版未包含音檔或雲端服務。

客語字形使用[霞鶩文楷繁體版](https://github.com/lxgw/LxgwWenkaiTC)，原始字型隨附 [SIL OFL 1.1](assets/fonts/OFL.txt)。
