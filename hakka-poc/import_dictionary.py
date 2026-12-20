"""Build an offline database from pinned MOE ODS files, using only Python 3.9+."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import sqlite3
import tempfile
from urllib.parse import quote
from urllib.request import urlopen
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parent
RAW = ROOT / "data/raw"
DB = ROOT.parent / "assets/dictionary/hakka.db"
REPORT = ROOT / "reports/import.json"
LICENSE = "https://creativecommons.org/licenses/by-nd/3.0/tw/"
VERSION = "2026-10-20"
# Review the terms, schema and full counts again before updating these pins.
FILES = {
    "hailu": ("海陸", 18333, "c80b526bb1ca4deed82e6494d3a86594e9980d4a00e2420fe6194e56e84874e9"),
    "sixian": ("四縣", 18396, "0bd70cc35775fada60c2ec134b3179917728e77567af181a22f29347f26083bd"),
}
HEADER = "序號 詞目 詞性 詞目索引 音讀 方言點 釋義 例句 相似詞 相反詞 對應音檔名稱".split()
SCHEMA = """
CREATE TABLE sources (
    accent TEXT PRIMARY KEY, sha256 TEXT NOT NULL, url TEXT NOT NULL,
    version TEXT NOT NULL, retrieved_at TEXT NOT NULL, license TEXT NOT NULL,
    attribution TEXT NOT NULL
);
CREATE TABLE entries (
    accent TEXT NOT NULL REFERENCES sources(accent), seq INTEGER NOT NULL,
    word TEXT NOT NULL, pos TEXT NOT NULL, category TEXT NOT NULL,
    pronunciation TEXT NOT NULL, dialect TEXT NOT NULL, definition TEXT NOT NULL,
    example TEXT NOT NULL, synonyms TEXT NOT NULL, antonyms TEXT NOT NULL,
    audio TEXT NOT NULL, plain TEXT NOT NULL, PRIMARY KEY (accent, seq)
) WITHOUT ROWID;
CREATE INDEX word_idx ON entries(accent, word);
CREATE INDEX plain_idx ON entries(accent, plain);
"""


def source(label, digest, download):
    path = RAW / f"{label}.ods"
    url = "https://hakkadict.moe.edu.tw" + quote(
        f"/static/resource/客語資源下載/本辭典的文字/{label}腔詞條詞目文字.ods"
    )
    if download:
        with urlopen(url, timeout=30) as response:
            data = response.read(16 * 1024 * 1024)
    else:
        data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"{label}腔來源檔 SHA-256 不符，請重新查核版本與授權")
    if download:
        RAW.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    return data, url


def read_rows(data):
    # Both pinned exports use one plain text paragraph per cell.
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        with archive.open("content.xml") as xml:
            for _, row in ET.iterparse(xml):
                if not row.tag.endswith("}table-row"):
                    continue
                if len(row) != len(HEADER) or any(
                    len(c) != 1 or not c[0].tag.endswith("}p") or len(c[0]) for c in row
                ):
                    raise ValueError("不支援的 ODS 儲存格格式")
                yield [c[0].text or "" for c in row]
                row.clear()


def plain(text):
    return re.sub(r"[0-9\s]", "", text.lower())


def complete(record):
    return all(record[i].strip() for i in (1, 4, 6))


def import_rows(db, accent, rows, expected):
    if next(rows, None) != HEADER:
        raise ValueError("ODS 欄名不符")
    records = []
    for seq, *fields in rows:
        if str(int(seq)) != seq:
            raise ValueError(f"序號格式不符 {seq}")
        records.append((int(seq), *fields))
    if len(records) != expected:
        raise ValueError(f"{accent} 筆數不符")
    db.executemany(
        "INSERT INTO entries VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)",
        ((accent, *r, plain(r[4])) for r in records),
    )
    records.sort()
    stored = db.execute("SELECT * FROM entries WHERE accent=? ORDER BY seq", (accent,))
    for original, result in zip(records, stored):
        if original != result[1:-1] or plain(original[4]) != result[-1]:
            raise ValueError(f"{accent} 序號 {original[0]} 回讀不符")
    count = db.execute("SELECT count(*) FROM entries WHERE accent=?", (accent,)).fetchone()[0]
    sample = [records[i * (count - 1) // 99] for i in range(100)]
    full = sum(map(complete, records))
    sample_full = sum(map(complete, sample))
    if count != expected or full < expected * 0.95 or sample_full < 95:
        raise ValueError(f"{accent} 筆數或完整率未通過")
    return {
        "rows": count, "complete": full, "required": ["序號", "詞目", "音讀", "釋義"],
        "missing": {name: sum(not str(r[i]).strip() for r in records) for i, name in enumerate(HEADER)},
        "duplicate_sequences": 0,
        "automated_sample_complete": sample_full,
        "automated_sample_seq": [r[0] for r in sample],
        "full_roundtrip": True,
    }


def build(download):
    DB.parent.mkdir(parents=True, exist_ok=True)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    report = {}
    with tempfile.TemporaryDirectory(dir=DB.parent) as tmp:
        output = Path(tmp) / DB.name
        db = sqlite3.connect(output)
        try:
            db.executescript(SCHEMA)
            for accent, (label, count, digest) in FILES.items():
                data, url = source(label, digest, download)
                # Date of the original verified snapshot, not the rebuild date.
                db.execute("INSERT INTO sources VALUES (?,?,?,?,?,?,?)", (
                    accent, digest, url, VERSION, "2026-12-20", LICENSE,
                    "中華民國教育部《臺灣客語辭典》",
                ))
                stats = import_rows(db, accent, read_rows(data), count)
                report[accent] = dict(stats, sha256=digest, url=url, version=VERSION)
            db.commit()
            if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)] or db.execute(
                "PRAGMA foreign_key_check"
            ).fetchall():
                raise ValueError("SQLite 完整性檢查失敗")
        finally:
            db.close()
        output.replace(DB)
        DB.with_name("version.txt").write_text(hashlib.sha256(DB.read_bytes()).hexdigest(), encoding="ascii")
    REPORT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--download", action="store_true", help="下載並驗證教育部原始資料")
    try:
        print(json.dumps(build(parser.parse_args().download), ensure_ascii=False))
    except (OSError, ValueError, sqlite3.Error, ET.ParseError, zipfile.BadZipFile) as error:
        parser.exit(1, json.dumps({"error": str(error)}, ensure_ascii=False) + "\n")
