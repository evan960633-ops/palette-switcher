"""Validate bundled theme imports without opening an app or writing preferences."""
import json
import re
import unittest
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent
THEMES = json.loads((ROOT / 'Themes.json').read_text(encoding='utf-8'))

class ThemeTests(unittest.TestCase):
    def test_catalog(self):
        self.assertEqual(len(THEMES), 40)
        self.assertEqual(len({t['id'] for t in THEMES}), len(THEMES))
        self.assertEqual(Counter(t['mode'] for t in THEMES), {'dark': 24, 'light': 16})

    def test_imports_and_colors(self):
        for t in THEMES:
            with self.subTest(theme=t['id']):
                self.assertTrue(t['code'].startswith('codex-theme-v1:'))
                payload = json.loads(t['code'][15:])
                self.assertEqual(t['mode'], payload['variant'])
                palette = payload['theme']
                self.assertTrue(all(re.fullmatch('#[0-9a-fA-F]{6}', c) for c in t['c']))
                self.assertEqual(t['c'], [palette[k] for k in ('surface','ink','accent')] +
                                 [palette['semanticColors'][k] for k in ('diffAdded','diffRemoved','skill')])

    def test_license_coverage(self):
        notices = (ROOT / 'THIRD_PARTY.md').read_text(encoding='utf-8')
        for t in THEMES:
            self.assertIn(t['src'], notices)
            license_file = ROOT / 'licenses' / (t['src'].split('/')[1] + '.txt')
            self.assertIn('Permission is hereby granted', license_file.read_text(encoding='utf-8'))

if __name__ == '__main__':
    unittest.main()
