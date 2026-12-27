"""Resume public dictionary MP3 downloads; keep failures separate from usable files."""
import concurrent.futures
import http.client
import json
from pathlib import Path
import re
import sqlite3
import ssl
import threading
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'voice-packs'
CACHE = OUT / 'raw'
SOURCE = 'https://hakkadict.moe.edu.tw/static/audio/'
stop = threading.Event()
context = ssl.create_default_context()


def catalog():
    rows = {}
    db = sqlite3.connect((ROOT / 'assets/dictionary/hakka.db').as_uri() + '?mode=ro', uri=True)
    for accent, seq, word, audio in db.execute('SELECT accent,seq,word,audio FROM entries ORDER BY accent,seq'):
        for token in audio.split():
            name = token.removesuffix('.mp3') + '.mp3'
            if not re.fullmatch(r'[a-z0-9-]+\.mp3', name):
                raise ValueError(name)
            rows.setdefault(name, []).append((accent, seq, word))
    db.close()
    return rows


def fetch(name):
    path = CACHE / name
    if path.exists():
        return 'cached'
    bundled = ROOT / 'assets/voice' / name
    if bundled.exists():
        data = bundled.read_bytes()
    else:
        for attempt in range(4):
            if stop.is_set():
                return 'paused'
            connection = http.client.HTTPSConnection('hakkadict.moe.edu.tw', timeout=15, context=context)
            try:
                connection.request('GET', '/static/audio/' + name, headers={'User-Agent':'Yunxu-Hakka-Offline/0.3'})
                response = connection.getresponse()
                if response.status in (403, 429):
                    stop.set()
                    return str(response.status)
                if response.status == 404:
                    return '404'
                data = response.read()
                if response.status == 200 and data and response.getheader('Content-Type','').startswith('audio/'):
                    break
                reason = str(response.status)
            except (OSError, http.client.HTTPException) as err:
                reason = str(err)
            finally:
                connection.close()
            stop.wait(2 ** attempt)
        else:
            return reason
    tmp = path.with_suffix('.part')
    tmp.write_bytes(data)
    tmp.replace(path)
    return 'ok'


if __name__ == '__main__':
    CACHE.mkdir(parents=True, exist_ok=True)
    files = catalog()
    failures = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        for i, (name, status) in enumerate(zip(files, pool.map(fetch, files)), 1):
            if status not in ('ok', 'cached'):
                failures[name] = status
            if i % 500 == 0 or i == len(files):
                print(i, len(files), len(failures), flush=True)
    (OUT / 'failures.json').write_text(json.dumps(failures, indent=2))
    if stop.is_set():
        raise SystemExit('Access limited; downloads stopped')
