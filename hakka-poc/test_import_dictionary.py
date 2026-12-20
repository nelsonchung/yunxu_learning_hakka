import sqlite3
import unittest

from import_dictionary import HEADER, SCHEMA, import_rows


class ImportTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript(SCHEMA)
        self.rows = [HEADER] + [
            [str(i), "詞", "", "", "ABC24 de5　", "", "釋義", "甲\n乙", "", "", ""]
            for i in range(1, 101)
        ]

    def load(self, accent="hailu"):
        return import_rows(self.db, accent, iter(self.rows), 100)

    def test_separate_accents_and_preserve_original(self):
        self.load()
        self.rows[1][4] = "abc53 de2"
        self.load("sixian")
        self.assertEqual(
            self.db.execute(
                "SELECT accent,pronunciation,plain,example FROM entries WHERE seq=1 ORDER BY accent"
            ).fetchall(),
            [("hailu", "ABC24 de5　", "abcde", "甲\n乙"), ("sixian", "abc53 de2", "abcde", "甲\n乙")],
        )

    def test_missing_definitions_retained(self):
        self.rows[1][6] = "　"
        self.assertEqual(self.load()["complete"], 99)
        self.assertEqual(self.db.execute("SELECT count(*) FROM entries").fetchone()[0], 100)

    def test_reject_below_threshold(self):
        for row in self.rows[1:7]:
            row[4] = ""
        with self.assertRaises(ValueError):
            self.load()

    def test_reject_duplicate(self):
        self.rows[2][0] = "1"
        with self.assertRaises(sqlite3.IntegrityError):
            self.load()

    def test_reject_schema_change(self):
        self.rows[0] = list(reversed(HEADER))
        with self.assertRaises(ValueError):
            self.load()
