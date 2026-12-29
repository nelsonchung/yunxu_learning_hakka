"""Validate the offline, dual-accent lesson catalog without contacting the source."""
import hashlib
import json
from pathlib import Path
import unittest
from urllib.parse import parse_qs, urlsplit

ROOT = Path(__file__).resolve().parents[1] / 'assets/replies'


class SceneAssetsTest(unittest.TestCase):
    def test_audio_provenance(self):
        index = json.loads((ROOT / 'index.json').read_text())
        self.assertEqual(set(index), {p.stem for p in ROOT.glob('*.mp3')})
        for key, entry in index.items():
            with self.subTest(key=key):
                dialect, *version, number = key.split('-')
                v = '2' if version == ['v2'] else '1'
                source = urlsplit(entry['source'])
                self.assertEqual(source.hostname, 'elearning.hakka.gov.tw')
                query = parse_qs(source.query)
                self.assertEqual(query['d'], [dialect])
                self.assertEqual(query['v'], [v])
                self.assertEqual(entry['audio'],
                                 'https://elearning.hakka.gov.tw/hakka/files/living_sentences/'
                                 f'practice/{v}/{dialect}/{number}.mp3')
                audio = (ROOT / f'{key}.mp3').read_bytes()
                self.assertEqual(hashlib.sha256(audio).hexdigest(), entry['sha256'])
                self.assertEqual(entry['meaning'], index['1' + key[1:]]['meaning'])
