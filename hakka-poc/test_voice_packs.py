"""Validate the checked-in catalog offline. Check both ZIPs too when built locally."""
import hashlib
import json
from pathlib import Path
import unittest
import zipfile

from download_voice import ROOT, OUT, catalog


class PackTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        voice = ROOT / 'assets/voice'
        cls.catalog = catalog()
        cls.bundled = json.loads((voice / 'index.json').read_text())
        cls.packs = json.loads((voice / 'packs.json').read_text())
        cls.report = json.loads((Path(__file__).parent / 'reports/voice_packs.json').read_text())

    def test_every_source_is_bundled_downloadable_or_missing(self):
        self.assertEqual(set(self.packs), {'hailu', 'sixian'})
        self.assertEqual(self.report['dictionary'], (ROOT / 'assets/dictionary/version.txt').read_text().strip())
        for accent, extras in self.packs.items():
            refs = {name: [[s, w] for a, s, w in rows if a == accent]
                    for name, rows in self.catalog.items() if rows[0][0] == accent}
            report = self.report['accents'][accent]
            bundled = {item['file'] for key, item in self.bundled.items() if key.startswith(accent + ':')}
            self.assertTrue(bundled.isdisjoint(extras))
            self.assertTrue(set(report['missing']).isdisjoint(bundled | set(extras)))
            self.assertEqual(set(refs), bundled | set(extras) | set(report['missing']))
            self.assertEqual(len(extras), report['downloads'])
            self.assertEqual(len(bundled) + len(extras), report['files'])
            self.assertEqual(sum(e[0] for e in extras.values()), report['download_bytes'])
            for name, (size, sha, links) in extras.items():
                self.assertGreater(size, 0)
                self.assertRegex(sha, r'^[0-9a-f]{64}$')
                self.assertEqual(links, refs[name])
            for name, links in report['missing'].items():
                self.assertEqual(links, refs[name])

    def test_local_archives(self):
        if not (OUT / 'hailu.zip').exists():
            self.skipTest('Rebuild local archives to check MP3 bytes')
        for accent, extras in self.packs.items():
            path = OUT / f'{accent}.zip'
            with path.open('rb') as src:
                digest = hashlib.sha256()
                for block in iter(lambda: src.read(1024 * 1024), b''):
                    digest.update(block)
            self.assertEqual(digest.hexdigest(), self.report['accents'][accent]['zip_sha256'])
            with zipfile.ZipFile(path) as archive:
                self.assertIn(b'by-nd/3.0/tw', archive.read('NOTICE.txt'))
                index = json.loads(archive.read('index.json'))
                self.assertEqual(set(archive.namelist()), set(index) | {'index.json','NOTICE.txt'})
                self.assertEqual(len(index), self.report['accents'][accent]['files'])
                for name, entry in index.items():
                    data = archive.read(name)
                    self.assertEqual(len(data), entry[0])
                    self.assertEqual(hashlib.sha256(data).hexdigest(), entry[1])
                    if name in extras:
                        self.assertEqual(entry, extras[name])
                    else:
                        self.assertEqual(data, (ROOT / 'assets/voice' / name).read_bytes())
