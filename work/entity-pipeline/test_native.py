import unittest
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory

from checks import POOL
from pipeline import inspect_plan, load
from native_contract import SECTIONS


class NativeGate(unittest.TestCase):
    def setUp(self):
        self.plan = load(Path(__file__).parent / 'examples/guard.json')

    def test_mandatory(self):
        del self.plan['native_review']
        with self.assertRaises(ValueError):
            inspect_plan(self.plan, POOL)

    def test_sections(self):
        self.assertEqual(len(SECTIONS), 6)
        for section, keys in SECTIONS.items():
            for key in keys:
                v = self.plan['native_review'][section]
                old = v[key]
                for empty in (False, ' ', 'TODO', None):
                    v[key] = empty
                    with self.assertRaises(ValueError):
                        inspect_plan(self.plan, POOL)
                v[key] = old

    def test_proof(self):
        self.assertEqual(inspect_plan(self.plan, POOL)['native'], 'candidate')
        review = self.plan['native_review']
        review['comparison']['decision'] = 'hybrid'
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            with self.assertRaises(ValueError):
                inspect_plan(self.plan, POOL, evidence_root=root)
            log = root / 'run.log'
            log.write_bytes(b'baseline native hybrid')
            review['proof'] = {k: dict(path=log.name, sha256=sha256(log.read_bytes()).hexdigest())
                               for k in ('baseline','native','hybrid')}
            self.assertEqual(inspect_plan(self.plan, POOL, evidence_root=root)['native'], 'hybrid')
            log.write_bytes(b'tampered')
            with self.assertRaises(ValueError):
                inspect_plan(self.plan, POOL, evidence_root=root)
            review['proof']['baseline']['path'] = '../run.log'
            with self.assertRaises(ValueError):
                inspect_plan(self.plan, POOL, evidence_root=root)


    def test_runtime_radius(self):
        intent = self.plan['intent']
        intent['tags'].append('native_body')
        intent['criteria']['native_radii'] = {'fin':70, 'boss':145}
        track = self.plan['tracks']['behavior']
        for actual in (None, {'fin':70}, {'fin':0, 'boss':145}, {'fin':31.15, 'boss':145}):
            track['native_bodies'] = actual
            self.assertTrue(inspect_plan(self.plan, POOL)['failures'])
        track['native_bodies'] = {'fin':70, 'boss':145}
        self.assertFalse(inspect_plan(self.plan, POOL)['failures'])

    def test_candidate_is_not_release(self):
        import subprocess, sys
        directory = Path(__file__).parent
        result = subprocess.run([sys.executable, '-B', directory/'verify.py', '--require-evidence',
                                 directory/'examples/guard.json'], capture_output=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn(b'candidate', result.stdout)
