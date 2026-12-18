"""Read-only scene and camera checks. No project or creative-layer mutations."""
import unittest
from itertools import combinations
from unittest.mock import patch
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib
import board as b


class VersionCanvas(unittest.TestCase):
    def setUp(self):
        self.snapshot = b.home.collect()

    def cards(self):
        rows = b.cards(self.snapshot)
        self.assertEqual(len(rows), len({c['key'] for c in rows}))
        for a, other in combinations(rows, 2):
            separated = (a['x'] + a['w'] <= other['x'] or other['x'] + other['w'] <= a['x']
                         or a['y'] + a['h'] <= other['y'] or other['y'] + other['h'] <= a['y'])
            self.assertTrue(separated, (a['key'], other['key']))
        return {c['key']: c for c in rows}

    def test_archives_grow_away_from_live_work(self):
        def positions():
            return {k:(c['x'], c['y']) for k,c in self.cards().items()}
        initial = positions()
        first = self.snapshot['history'][0]
        self.snapshot['history'].extend(dict(first, v='80.'+str(i)) for i in range(15))
        after = positions()
        for k,pos in initial.items():
            self.assertEqual(after[k], pos)

    def test_no_plan_or_tickets(self):
        self.snapshot.update(receipts=[], history=[])
        with patch.object(b,'upstream',return_value=([],None)):
            cs = self.cards()
        self.assertFalse(cs['next']['code'])
        self.assertFalse(cs['stages']['path'])
        self.assertFalse(any(c.get('review') for c in cs.values()))

    def test_missing_hero_never_uses_first_draft_or_external_reference(self):
        t=next((t for t in self.snapshot['receipts'] if t['id']=='ui-v01-outpost'),None)
        if not t or not t['draft']:self.skipTest('No current outpost delivery')
        # Isolate the broken outpost delivery. Other valid full-screen
        # deliveries (e.g. ui-v01-entry) can independently supply a target.
        self.snapshot['receipts']=[r for r in self.snapshot['receipts']
                                   if r is t or r['owner']!='Y3-美术']
        t['draft']={p:('0'*64 if '整屏' in p and '原始参考' not in p else h)
                    for p,h in t['draft'].items()}
        cs=self.cards()
        self.assertNotIn('target', cs['next']['version']['evidence'])
        self.assertFalse(any(c.get('path') and '原始参考' in c['path'].parts for c in cs.values()))

    def test_screenshots_are_bound_to_the_release_and_verified(self):
        ver=self.snapshot['release']['v']
        key='game-'+ver
        with TemporaryDirectory(dir=b.BASE) as temp:
            root=Path(temp)
            out=root/'outputs'
            out.mkdir()
            shot=out/'战斗实机截图.png'
            b.Image.new('RGB',(32,32),'blue').save(shot)
            t=dict(id='dev',owner='Y3-开发',v=ver,state='已接入',title='实机截图',
                   artifacts={'outputs/'+shot.name:hashlib.sha256(shot.read_bytes()).hexdigest()},
                   draft={},note='测试',at='2026-12-18')
            self.snapshot['receipts']=[t]
            with patch.multiple(b.home,ROOT=root,OUT=out),patch.object(b,'upstream',return_value=([],None)):
                self.assertEqual(self.cards()[key]['path'],shot)
                t['scope']='隔离验证'
                self.assertIsNone(self.cards()[key]['path'])
                t.update(scope='正式接入',v=ver+'0')
                self.assertIsNone(self.cards()[key]['path'])
                t.update(v=ver)
                shot.write_bytes(b'changed')
                self.assertIsNone(self.cards()[key]['path'])


if __name__=='__main__':
    unittest.main()

