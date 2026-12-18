"""在临时项目里演练，绝不写真实交付、玩家存档或发布目录。"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import handoff as h

SRC = h.ROOT
ART, MODEL, PLAN = 'Y3-美术', 'Y3-角色与模型', 'Y3-策划'
SCRIPT = 'outputs/Y3-Abyss-Demo0321/Abyss0321/maps/EntryMap/script'
LUA = SCRIPT + '/checklist.lua'
READER = 'work/demo0321/report/read_feedback.py'
DRAFT = 'outputs/美术/画面.png'
BUNDLE = ['outputs/美术/交接.md', 'outputs/美术/底板.png']
TESTS = [['bottom', '鼠标推到屏幕下沿', '窗口不挡，鼠标不跑出']]
A, B, C = [str(n) * 8 + '-0000-0000-0000-000000000000' for n in range(1, 4)]
V = '03.2.1'


class Trial(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=HERE)
        self.addCleanup(self.temp.cleanup)
        self.addCleanup(setattr, h, 'ROOT', SRC)
        h.ROOT = Path(self.temp.name).resolve()
        self.db = {'items': {}, 'scans': []}
        for f in ('AGENTS.md', 'work/handoff.py', LUA, READER):
            (h.ROOT / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(SRC / f, h.ROOT / f)
        for f in [DRAFT, *BUNDLE, 'outputs/美术/角色/甲/模型.fbx', 'outputs/主策划/规则.md']:
            self.put(f, '模拟材料')

    def put(self, f, s):
        path = h.ROOT / f
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_bytes(s.encode('utf8'))

    def event(self, act, who=ART, id='test-ui', **kw):
        t = self.db['items'].get(id, {})
        e = dict(id=id, title='测试', action=act, rev=t.get('rev', 0), note='仅供测试')
        e.update(kw)
        return h.transition(self.db, e, who)

    def bad(self, *a, **kw):
        saved = json.dumps(self.db)
        with self.assertRaises((ValueError, OSError)):
            self.event(*a, **kw)
        self.assertEqual(saved, json.dumps(self.db))

    def stage(self, name, v=V):
        return h.scan(self.db, name, v, h.DEV)

    def present(self):
        self.event('制作')
        self.event('送审', files=[DRAFT], turn=A)

    def deliver(self):
        self.present()
        self.event('确认', turn=B, scope='正式接入')
        self.event('交付', files=BUNDLE, tests=TESTS)

    def claim(self):
        self.deliver()
        self.stage('开工')
        self.event('领取', h.DEV, version=V)

    def merge(self):
        self.claim()
        self.event('接入', h.DEV, version=V, lua=LUA, reader=READER)
        self.stage('功能完成')
        self.stage('打包前')

    def record(self, slot, seq, flags='100000'):
        keys = ['bottom', 'pan', 'marker', 'wall', 'core', 'restart']
        rows = [f'ABYSS0321 {seq} {flags}']
        for i, key in enumerate(keys, 1):
            rows.append(f'{i} {key} ' + ('diag' if flags[i-1] == '2' else '-'))
        self.put(f'{SCRIPT}/abyss_checklist_0321_{slot}.txt', '\n'.join(rows + [f'END {seq}', '']))

    def test_full_f7(self):
        self.merge()
        self.assertEqual(h.f7(self.db, V), TESTS)
        self.assertEqual(h.review(self.db, V)['pending'], [])
        self.record(1, 10)
        closed = self.event('验收', h.DEV, version=V, script=SCRIPT)
        self.assertEqual(closed['state'], '已验收')
        self.assertEqual(closed['evidence']['seq'], 10)
        self.assertEqual(closed['rev'], len(closed['history']))

    def test_feedback_negative(self):
        self.merge()
        for args in (None, (1, 1, '000000'), (2, 2, '200000'), (1, 2, '100000')):
            if args:
                self.record(*args)
            self.bad('验收', h.DEV, version=V, script=SCRIPT)
        self.bad('验收', h.DEV, version=V, turn=B)
        self.bad('验收', h.DEV, version='03.2.2', script=SCRIPT)
        self.bad('验收', h.DEV, version=V)
        self.event('验收', h.DEV, version=V, turn=C)

    def test_latest_record_cancel(self):
        self.merge()
        self.record(1, 1)
        self.record(2, 2, '000000')
        self.bad('验收', h.DEV, version=V, script=SCRIPT)
        self.put(f'{SCRIPT}/abyss_checklist_0321_2.txt', 'ABYSS0321 2 111111')
        self.bad('验收', h.DEV, version=V, script=SCRIPT)

    def test_changed_reader(self):
        self.merge()
        self.put(READER, 'ITEMS=()')
        self.assertTrue(h.review(self.db, V)['pending'])
        self.bad('验收', h.DEV, version=V, turn=C)

    def test_permissions_and_stale(self):
        self.present()
        for who in (PLAN, h.DEV, MODEL, h.LEAD, None):
            self.bad('确认', who, turn=B, scope='正式接入')
        self.bad('确认', turn=B, scope='正式接入', rev=1)
        self.bad('确认', scope='正式接入')
        self.bad('交付', files=BUNDLE, tests=TESTS)
        self.assertFalse(h.snapshot(self.db))
        self.event('确认', turn=B, scope='方向')
        self.bad('交付', files=BUNDLE, tests=TESTS)
        self.bad('确认', turn=B, scope='正式接入')
        self.event('确认', turn=C, scope='正式接入')
        self.bad('交付', files=[DRAFT, BUNDLE[0]], tests=TESTS)
        self.bad('交付', files=BUNDLE, tests=TESTS * 2)

    def test_model_isolation(self):
        self.event('送审', MODEL, turn=A, files=['outputs/美术/角色/甲/模型.fbx'])
        self.event('确认', MODEL, turn=B, scope='隔离验证')
        self.bad('交付', MODEL, files=BUNDLE, tests=TESTS)
        self.bad('领取', h.DEV, version=V)
        self.event('验证完成', MODEL, result='受阻', files=[LUA])
        self.assertFalse(h.snapshot(self.db))
        self.assertFalse(h.f7(self.db, V))

    def test_plan_handoff(self):
        spec = ['outputs/主策划/规则.md']
        self.event('送审', PLAN, files=spec, turn=A)
        self.event('确认', PLAN, turn=B, scope='正式接入')
        self.event('交付', PLAN, files=spec, tests=TESTS)
        self.assertTrue(h.snapshot(self.db))

    def test_path_and_missing(self):
        for f in ['../a', 'outputs/美术/../主策划/规则.md', 'C:/a', 'outputs/美术/角色/甲/模型.fbx',
                  'outputs/美术/丢失.png', 'outputs/美术/画面.png:extra', READER, 'outputs/美术/']:
            self.bad('送审', files=[f], turn=A)
        self.put(DRAFT, '')
        self.bad('送审', files=[DRAFT], turn=A)

    def test_draft_drift(self):
        self.present()
        self.put(DRAFT, '换图了')
        self.bad('确认', turn=B, scope='正式接入')
        self.event('送审', files=[DRAFT], turn=B)
        self.event('确认', turn=C, scope='正式接入')
        self.put(DRAFT, '又换了')
        self.bad('交付', files=BUNDLE, tests=TESTS)
        self.assertTrue(h.drift(self.db['items']['test-ui']))

    def test_return_correct_resubmit(self):
        self.deliver()
        self.stage('开工')
        self.put(BUNDLE[1], '同名替换')
        self.bad('领取', h.DEV, version=V)
        self.event('退回', h.DEV, version=V, note='资源变化')
        self.event('交付', files=BUNDLE, tests=TESTS)
        self.event('领取', h.DEV, version=V)
        self.put(BUNDLE[1], '再次变化')
        self.bad('接入', h.DEV, version=V, lua=LUA, reader=READER)
        self.event('退回', h.DEV, version=V)
        self.event('送审', turn=C, files=[DRAFT])
        self.bad('交付', files=BUNDLE, tests=TESTS)
        self.assertFalse(h.f7(self.db, V))

    def test_defer_review_later(self):
        self.deliver()
        self.bad('领取', h.DEV, version=V)
        self.stage('开工')
        self.bad('延期', h.DEV, version=V)
        self.bad('延期', h.DEV, version=V, target=V)
        self.event('延期', h.DEV, version=V, target='03.3', note='输入区仍在调整')
        self.assertFalse(h.f7(self.db, V))
        self.stage('功能完成')
        self.stage('打包前')
        self.assertFalse(h.review(self.db, V)['pending'])
        self.assertIn('test-ui', self.stage('开工', '03.3')['seen'])
        self.assertTrue(h.review(self.db, '03.3')['pending'])
        self.event('领取', h.DEV, version='03.3')
        self.assertEqual(h.f7(self.db, '03.3'), TESTS)
        self.assertFalse(h.f7(self.db, V))
        self.bad('接入', h.DEV, version=V, lua=LUA, reader=READER)
        self.bad('领取', h.DEV, version='03.3')

    def test_prepack_recheck_and_f7_merge(self):
        for who, stage in ((h.LEAD, '开工'), (h.DEV, '打包前')):
            with self.assertRaises(ValueError):
                h.scan(self.db, stage, V, who)
        for stage in h.STAGES:
            self.stage(stage)
        self.assertFalse(h.review(self.db, V)['pending'])
        self.deliver()
        self.assertTrue(h.review(self.db, V)['pending'])
        self.event('领取', h.DEV, version=V)
        self.assertEqual(h.merge_f7(V, [], self.db), TESTS)
        self.assertEqual(h.merge_f7(V, TESTS, self.db), TESTS)
        with self.assertRaises(ValueError):
            h.merge_f7(V, [['bottom', '同键', '不同题目']], self.db)
        self.event('接入', h.DEV, version=V, lua=LUA, reader=READER)
        self.bad('验收', h.DEV, version=V, turn=C)
        self.stage('打包前')
        self.event('验收', h.DEV, version=V, turn=C)
        self.assertFalse(h.review(self.db, V)['pending'])

    def test_wrong_f7(self):
        self.claim()
        self.bad('接入', h.DEV, version=V, reader=READER)
        text = (h.ROOT / LUA).read_text(encoding='utf8')
        for old, new in [('bottom', 'old_bottom'), ('ABYSS0321', 'ABYSS0320'),
                         ('鼠标推到屏幕下沿', '旧版题目')]:
            self.put(LUA, text.replace(old, new))
            self.bad('接入', h.DEV, version=V, lua=LUA, reader=READER)

    def test_withdraw(self):
        self.claim()
        self.event('撤回')
        self.assertFalse(h.f7(self.db, V))
        self.assertFalse(h.snapshot(self.db))
        self.bad('接入', h.DEV, version=V, lua=LUA, reader=READER)

    def test_concurrent_readers_and_writers(self):
        with h.edit(initial=True):
            pass
        event = {'action':'送审', 'rev':0, 'id':'same-id', 'files':[DRAFT],
                 'note':'临时', 'turn':A, 'title':'标题'}
        self.put('work/test.json', json.dumps(event))
        def run(role, args):
            return subprocess.Popen([sys.executable, '-B', '-X', 'utf8', 'work/handoff.py', *args],
                                    cwd=h.ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                    env=dict(os.environ, CODEX_THREAD_ID=h.roles()[role]))
        both = [run(ART, ['apply', 'work/test.json']) for _ in range(2)]
        results = [p.communicate(timeout=20) for p in both]
        self.assertEqual(sorted(p.returncode for p in both), [0, 1], results)
        self.assertEqual(h.load_db()['items']['same-id']['rev'], 1)
        self.assertFalse(h.check(h.load_db()))
        for who, expected in ((h.DEV, 0), (h.LEAD, 1), (ART, 1), (PLAN, 0), (MODEL, 0)):
            out, err = run(who, ['list']).communicate(timeout=10)
            self.assertEqual(len(json.loads(out.decode('utf8'))), expected, err)
        self.put('outputs/项目协作/交付看板.md', '过时')
        self.assertTrue(h.check(h.load_db()))
        run(ART, ['refresh']).communicate(timeout=10)
        self.assertFalse(h.check(h.load_db()))


if __name__ == '__main__':
    unittest.main()
