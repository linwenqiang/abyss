import contextlib
import io
import json
from pathlib import Path
import shutil
import tempfile
import unittest
import xml.etree.ElementTree as ET

import verify_release_gate as gate


class Fixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.output = io.StringIO()
        self.enterContext(contextlib.redirect_stdout(self.output))


class Native(Fixture):
    def setUp(self):
        super().setUp()
        self.ref = self.root / 'original'
        self.copy = self.root / 'candidate'
        project = self.ref / 'Project_9201'
        self.src = self.copy / project.name
        self.xml = self.src / gate.XML
        self.original = project / gate.XML
        self.index = self.ref / 'build.json'
        self.gmp = gate.MAP + 'test.gmp'
        self.a = '<Item id="1"><GUID>A</GUID><Annotation><Anno x="y"><Key>k</Key><Value>v</Value></Anno></Annotation></Item>'
        self.b = '<Item><GUID>B</GUID><Name>b</Name></Item>'
        self.data = '<Repository><Items>' + self.a + self.b + '</Items></Repository>'

        def make(name, content='data'):
            path = project / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, 'utf8')
            return gate.sha(path)

        manifest = dict(release='9201', gmp=make(self.gmp), source={'a.lua': make(gate.SCRIPT+'a.lua')},
                        textures={'custom/t': make('custom/t')},
                        monsters={gate.XML: make(gate.XML, self.data), 'custom/m': make('custom/m')})
        make('extra.bin')
        self.index.write_text(json.dumps(manifest), 'utf8')
        shutil.copytree(self.ref, self.copy)

    def check(self):
        gate.verify(self.copy, self.ref)

    def test_formatting_and_guid_order(self):
        self.xml.write_text(self.data.replace(self.a+self.b, self.b+'\n'+self.a), 'utf8')
        self.check()
        self.assertIn('XML_SEMANTIC_EQUAL', self.output.getvalue())

    def test_nested_tamper(self):
        for old, new in [('x="y"', 'x="z"'), ('>v<', '>V<'), ('<Anno ', '<Anno extra="1" '),
                         ('<Repository>', '<Repository flag="1">'), ('>b<', '> b<')]:
            self.xml.write_text(self.data.replace(old, new), 'utf8')
            with self.subTest(old=old), self.assertRaises(ValueError):
                self.check()

    def test_missing_added_duplicate(self):
        for new in ['', self.a, self.b+self.b.replace('B', 'C'), '<Item/>']:
            self.xml.write_text(self.data.replace(self.b, new), 'utf8')
            with self.subTest(new=new), self.assertRaises(ValueError):
                self.check()

    def test_malformed(self):
        self.xml.write_text('<bad>', 'utf8')
        with self.assertRaises(ET.ParseError):
            self.check()

    def test_index_pins_original_xml(self):
        self.xml.write_text(self.data+'\n', 'utf8')
        for source in [None, self.xml]:
            with self.assertRaises(ValueError):
                gate.verify(self.copy, self.index, source)
        gate.verify(self.copy, self.index, self.original)
        self.assertIn('INDEX_ONLY_PASS', self.output.getvalue())

    def test_bytes(self):
        for name in [self.gmp, 'custom/t', 'custom/m', gate.SCRIPT+'a.lua', 'extra.bin', '../build.json']:
            path = self.src / name
            old = path.read_bytes()
            path.write_bytes(old+b' ')
            with self.subTest(name=name), self.assertRaises(ValueError):
                self.check()
            path.write_bytes(old)

    def test_missing_file(self):
        (self.src/'extra.bin').unlink()
        with self.assertRaises(KeyError):
            self.check()

    def test_second_gmp(self):
        (self.src/'other.gmp').touch()
        with self.assertRaises(ValueError):
            self.check()

    def test_explicit_runtime_list(self):
        script = self.src/gate.SCRIPT
        (script/'.log').mkdir()
        for name in ['abyss_v04_camera_1.json', '.log/abyss_exit.log', '.log/gctrace.log',
                     '.log/lua_player01_test_account1.log']:
            (script/name).touch()
        self.check()
        self.assertEqual(self.output.getvalue().count('RUNTIME '), 4)
        (script/'.log/unknown.log').touch()
        with self.assertRaises(ValueError):
            self.check()


class Worktrees(Fixture):
    def setUp(self):
        super().setUp()
        gate.git(self.root, 'init', '-q')
        gate.git(self.root, '-c', 'user.name=test', '-c', 'user.email=test@example.invalid',
                 'commit', '-qm', 'fixture', '--allow-empty')
        gate.git(self.root, 'worktree', 'add', '-q', '--detach', 'v13 test')
        self.exclude = self.root/'.git/info/exclude'
        self.exclude.write_bytes(b'# keep')

    def test_dry_run(self):
        gate.check_tree(self.root)
        self.assertIn('--apply-exclude', self.output.getvalue())
        self.assertEqual(self.exclude.read_bytes(), b'# keep')

    def test_idempotent(self):
        gate.check_tree(self.root, True)
        gate.check_tree(self.root, True)
        self.assertEqual(self.exclude.read_bytes(), b'# keep\n/v13 test/\n')
        self.assertTrue((self.root/'v13 test/.git').exists())

    def test_unregistered_stays_visible(self):
        (self.root/'v13-other').mkdir()
        (self.root/'v13-other/file').touch()
        with self.assertRaises(ValueError):
            gate.check_tree(self.root, True)
        self.assertNotIn(b'v13-other', self.exclude.read_bytes())

    def test_glob_rejected(self):
        gate.git(self.root, 'worktree', 'add', '-q', '--detach', 'v13-[ab]')
        with self.assertRaises(ValueError):
            gate.check_tree(self.root, True)
        self.assertEqual(self.exclude.read_bytes(), b'# keep')
