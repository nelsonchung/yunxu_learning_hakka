# 每日講客｜教育部客語文字與音檔授權查核

查核日為 2026-12-20。適用於 v0.3 隨附的文字及原音，資料版本依[教育部下載頁](https://hakkadict.moe.edu.tw/resource_download/)標示。兩份原始 ODS 的完整網址、SHA-256 與缺欄統計見[匯入紀錄](../hakka-poc/reports/import.json)。

| 來源 | 版本 | 筆數 | 本機匯入 | 公開發行 |
|---|---|---:|---|---|
| 中華民國教育部《臺灣客語辭典》海陸腔詞條詞目文字 | 2026-10-20 | 18,333 | 可，保留原文 | 依下列條件檢查發行包 |
| 中華民國教育部《臺灣客語辭典》四縣腔詞條詞目文字 | 2026-10-20 | 18,396 | 可，保留原文 | 依下列條件檢查發行包 |

[教育部版本授權說明](https://hakkadict.moe.edu.tw/directions/答客問/版本授權/)表明辭典採創用 CC 姓名標示─禁止改作 3.0 臺灣，符合條款時可直接使用。[授權全文](https://creativecommons.org/licenses/by-nd/3.0/tw/legalcode.zh-hant)第 3 條涵蓋重製、散布與技術必要的格式轉換，第 4 條規範署名、授權告知與使用限制。

- 保留全部 11 欄，將序號以整數存放並核對文字往返一致。搜尋用無調拼音另存，僅用於查詢，不替代原始音讀。缺漏不補寫，不跨腔借用。
- App 資訊頁及詞目詳情須保留教育部、作品名、來源、授權與條款連結。不暗示官方背書。程式碼的 LICENSE 不適用辭典內容。
- 發行時須確認商店條款及技術保護措施不限制資料接收者依授權使用的權利，並檢查署名與授權連結。若涉及改寫、翻譯或重新編輯教材，先向教育部確認權利。聯絡信箱為 hakkalexicography@mail.moe.gov.tw。

## 原音取得與離線使用

[教育部辭典系統簡介第四節](https://hakkadict.moe.edu.tw/directions/)明列文字、音檔同採 CC BY-ND 3.0 TW。依上述條款，可在符合署名、告知及禁止改作等條件下重製、離線保存、播放與隨 App 散布原音。其他語料、API、語音合成與使用者錄音不在這項查核範圍。

[下載頁](https://hakkadict.moe.edu.tw/resource_download/)僅列文字。取得個別原音時，依 ODS 的「對應音檔名稱」及[公開詞目頁](https://hakkadict.moe.edu.tw/search_result?id=394)的 `playAudio` 規則，去除檔名兩端空白，缺少副檔名才加 `.mp3`，接在 `https://hakkadict.moe.edu.tw/static/audio/` 後。例如[海陸腔「多謝」](https://hakkadict.moe.edu.tw/static/audio/hk0000002320-1-2.mp3)。這是網頁播放器目前使用的路徑，未確認有整批下載服務。若路徑改變，重新查核官方頁面。

- [原音索引](../assets/voice/index.json)以 `腔調:序號` 對應詞目、原始檔名與 SHA-256。海陸腔、四縣腔各 50 筆。更新時核對 ODS、來源及雜湊，缺檔或錯配就排除，不跨腔補音。
- 保留原始 MP3，不裁切、混音或變調，不將使用者跟讀合併到原音。隨發行包附上來源、原有權利聲明與授權網址。公開發行前另查商店條款與技術保護措施。
- 署名範例：© 中華民國教育部[《臺灣客語辭典》](https://hakkadict.moe.edu.tw/)海陸腔、四縣腔文字與音檔，依[創用 CC 姓名標示─禁止改作 3.0 臺灣](https://creativecommons.org/licenses/by-nd/3.0/tw/)使用。
