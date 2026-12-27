"""Validate source bytes, generate mobile index and local per-accent ZIP archives."""
import argparse
import hashlib
import json
import subprocess
import time
import zipfile
from pathlib import Path

from download_voice import CACHE, OUT, ROOT, SOURCE, catalog

NOTICE = """© 中華民國教育部《臺灣客語辭典》原始音檔
https://hakkadict.moe.edu.tw/directions/
創用 CC 姓名標示－禁止改作 3.0 臺灣
https://creativecommons.org/licenses/by-nd/3.0/tw/
檔案未改作。原始網址為 https://hakkadict.moe.edu.tw/static/audio/ 加上 MP3 檔名。
index.json 每個檔名對應位元組數、SHA-256、詞條序號和詞目清單。
"""
ACCENTS = ('hailu', 'sixian')


def digest(data):
    return hashlib.sha256(data).hexdigest()


def validate():
    # Keep a local decode cache keyed by file contents, never by name alone.
    log = OUT / 'decoded.txt'
    known = set(log.read_text().splitlines()) if log.exists() else set()
    with log.open('a') as history:
        for file in CACHE.glob('*.mp3'):
            sha = digest(file.read_bytes())
            if sha in known:
                continue
            pcm = subprocess.run(['mpg123', '-qs', str(file)], stdout=subprocess.PIPE, check=True)
            if not pcm.stdout:
                raise ValueError(f'No decoded audio: {file}')
            print(sha, file=history, flush=True)
            known.add(sha)
    return known


def build():
    files = catalog()
    failures = json.loads((OUT / 'failures.json').read_text())
    if any(status != '404' for status in failures.values()):
        raise ValueError('Unresolved network failures. Resume download before packaging.')
    decoded = validate()
    bundled = json.loads((ROOT / 'assets/voice/index.json').read_text())
    original = {v['file']: v['sha256'] for v in bundled.values()}
    manifest = {}
    report = {'dictionary': (ROOT / 'assets/dictionary/version.txt').read_text().strip(),
              'source': SOURCE, 'accents': {}}
    for accent in ACCENTS:
        entries = {}
        missing = {}
        for name, refs in sorted(files.items()):
            links = [(seq, word) for a, seq, word in refs if a == accent]
            if not links:
                continue
            if name in failures:
                missing[name] = links
                continue
            data = (CACHE / name).read_bytes()
            sha = digest(data)
            if sha not in decoded or sha != original.get(name, sha):
                raise ValueError(name)
            entries[name] = [len(data), sha, links]
        extra = {n: item for n, item in entries.items() if n not in original}
        manifest[accent] = extra
        path = OUT / f'{accent}.zip'
        with zipfile.ZipFile(path.with_suffix('.tmp'), 'w') as archive:
            for name in entries:
                archive.writestr(zipfile.ZipInfo(name), (CACHE / name).read_bytes())
            archive.writestr(zipfile.ZipInfo('NOTICE.txt'), NOTICE.encode())
            archive.writestr(zipfile.ZipInfo('index.json'), json.dumps(entries, ensure_ascii=False).encode())
        path.with_suffix('.tmp').replace(path)
        with zipfile.ZipFile(path) as archive:
            for name, (_, sha, _) in entries.items():
                if digest(archive.read(name)) != sha:
                    raise ValueError(name)
        with path.open('rb') as file:
            sha = hashlib.file_digest(file, 'sha256').hexdigest()
        report['accents'][accent] = dict(files=len(entries), bytes=sum(v[0] for v in entries.values()),
            words=len({seq for _, _, refs in entries.values() for seq, _ in refs}),
            downloads=len(extra), download_bytes=sum(v[0] for v in extra.values()),
            zip_sha256=sha, missing=missing)
    (ROOT / 'assets/voice/packs.json').write_text(json.dumps(manifest, ensure_ascii=False, separators=(',', ':'))+'\n')
    (Path(__file__).parent / 'reports/voice_packs.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
    print(report)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--watch', action='store_true', help='Pre-decode while downloading')
    if parser.parse_args().watch:
        while not (OUT / 'failures.json').exists():
            print('decoded', len(validate()), flush=True)
            time.sleep(15)
    build()
