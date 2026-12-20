"""Check the bundled, unmodified samples against the imported dictionary."""
import hashlib
import json
import sqlite3
import unittest
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[1] / 'assets'
VOICE = ASSETS / 'voice'


class VoiceAssetsTest(unittest.TestCase):
    def test_dictionary_mapping_and_integrity(self):
        index = json.loads((VOICE / 'index.json').read_text(encoding='utf-8'))
        words = {'hailu': set(), 'sixian': set()}
        db = sqlite3.connect((ASSETS / 'dictionary/hakka.db').as_uri() + '?mode=ro', uri=True)
        self.addCleanup(db.close)
        self.assertEqual(len(index), 100)
        self.assertEqual({v['file'] for v in index.values()}, {p.name for p in VOICE.glob('*.mp3')})
        for key, item in index.items():
            with self.subTest(key=key):
                accent, seq = key.split(':')
                word, audio = db.execute(
                    'SELECT word,audio FROM entries WHERE accent=? AND seq=?',
                    (accent, int(seq))).fetchone()
                words[accent].add(word)
                self.assertEqual(item['word'], word)
                self.assertEqual(item['file'], audio.strip().removesuffix('.mp3') + '.mp3')
                data = (VOICE / item['file']).read_bytes()
                self.assertEqual(hashlib.sha256(data).hexdigest(), item['sha256'])
        self.assertEqual(len(words['hailu']), 50)
        self.assertEqual(words['hailu'], words['sixian'])
