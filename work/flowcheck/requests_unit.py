"""沿用旧测试的临时项目。覆盖策划定版、岗位往来和原交付之间的边界。"""
import json
import os
import subprocess
import sys
import unittest
from copy import deepcopy

from test_handoff import Trial, ART, MODEL, PLAN, TESTS, DRAFT, LUA, READER, A, B, C, V, h

LABEL = 'Y3-模型哥'


class Requests(unittest.TestCase):
    setUp = Trial.setUp
    put, event, bad, stage = Trial.put, Trial.event, Trial.bad, Trial.stage

    def prepare(self):
        self.spec = ['outputs/主策划/规则.md']
        self.event('送审', PLAN, files=self.spec, turn=A)
        self.routes = {}
        for role in (ART, MODEL, h.DEV):
            path = 'outputs/主策划/' + role + '.md'
            self.put(path, role + ' 需求')
            self.routes[role] = dict(priority='可占位' if role == MODEL else '必需', note=role, files=[path])
        self.batch = dict(plan_version='0.1', turn=B, scope='版本范围', routes=self.routes)

    def send(self, **fields):
        return self.event('定版分发', PLAN, **{**self.batch, **fields})

    def cli(self, role, *cmd):
        out = subprocess.check_output([sys.executable, '-B', '-X', 'utf8', 'work/handoff.py', *cmd],
                                      cwd=h.ROOT, env=dict(os.environ, CODEX_THREAD_ID=h.roles()[role]))
        return json.loads(out)

    def test_model_registry(self):
        rules = (h.ROOT / 'AGENTS.md').read_text(encoding='utf-8-sig')
        original = rules.replace(f'[{LABEL}]', f'[{MODEL}]')
        identity = '01a284e3-849b-7b33-859d-4d27d1441b62'
        for name in (MODEL, LABEL):
            self.put('AGENTS.md', original.replace(f'[{MODEL}]', f'[{name}]'))
            self.assertEqual(h.roles()[MODEL], identity)
            self.assertEqual(len(h.roles()), 5)
        self.put('AGENTS.md', original + f'\n| [{LABEL}](test) | test | `{A}` |\n')
        with self.assertRaises(ValueError):
            h.roles()
        self.put('AGENTS.md', original.replace(f'[{ART}]', f'[{LABEL}]'))
        with self.assertRaises(ValueError):
            h.roles()

    def test_model_alias(self):
        self.prepare()
        both = {**self.routes, LABEL: self.routes[MODEL]}
        self.bad('定版分发', PLAN, **{**self.batch, 'routes': both})
        del both[ART]
        self.bad('定版分发', PLAN, **{**self.batch, 'routes': both})
        self.routes[LABEL] = self.routes.pop(MODEL)
        sent = self.send()
        self.assertEqual(set(sent['routes']), {ART, MODEL, h.DEV})
        self.assertEqual(h.inbox(self.db, LABEL), h.inbox(self.db, MODEL))
        self.assertEqual(len(h.inbox(self.db, PLAN)), 3)
        self.bad('需求回执', ART, to=LABEL, result='已接手')
        self.bad('需求答复', LABEL, to=LABEL)
        self.bad('送审', LABEL, id='bad-owner', turn=A, files=[DRAFT])
        self.event('需求回执', LABEL, result='待澄清')
        self.event('需求答复', PLAN, to=MODEL)
        self.event('送审', LABEL, id='new-model', turn=B, files=['outputs/美术/角色/甲/模型.fbx'])
        self.event('需求回执', MODEL, result='已交回', output='new-model')
        self.assertEqual(h.inbox(self.db, LABEL)[0]['state'], '已交回')
        self.assertEqual(self.db['items']['new-model']['owner'], MODEL)
        self.assertEqual(self.db['items']['test-ui']['history'][2]['by'], MODEL)

    def test_existing_model_order_cli(self):
        self.prepare()
        self.send()
        self.event('送审', MODEL, id='old-model', turn=B, title=MODEL, note=MODEL,
                   files=['outputs/美术/角色/甲/模型.fbx'])
        with h.edit(initial=True) as db:
            db.update(self.db)
        store, page = h.paths()
        before = store.read_bytes()
        self.cli(MODEL, 'refresh')
        self.assertEqual(store.read_bytes(), before)
        body = page.read_text(encoding='utf-8')
        self.assertIn(f'**在 {LABEL} 决定**　{MODEL}', body)
        self.assertIn(f'**{LABEL} · 待接手，待{LABEL}处理**', body)
        self.assertIn(f'{LABEL}　·　`old-model`', body)
        item, row = self.cli(MODEL, 'list')
        self.assertEqual((item['owner'], item['title'], item['note']), (LABEL, MODEL, MODEL))
        self.assertEqual((row['to'], row['note']), (LABEL, MODEL))
        self.assertIn(f'outputs/主策划/{MODEL}.md', row['files'])
        self.assertEqual([row], self.cli(MODEL, 'inbox'))
        for role, event in [(MODEL, dict(action='需求回执', result='待澄清')),
                            (PLAN, dict(action='需求答复', to=LABEL)),
                            (PLAN, dict(action='需求答复', to=MODEL))]:
            event.update(id='test-ui', rev=h.load_db()['items']['test-ui']['rev'], note=MODEL)
            self.put('work/ack.json', json.dumps(event))
            self.assertEqual(self.cli(role, 'apply', 'work/ack.json')['to'], LABEL)
        shown = self.cli(PLAN, 'show', 'test-ui')
        self.assertEqual(shown['history'][2]['by'], LABEL)
        self.assertEqual(set(shown['routes']), {ART, LABEL, h.DEV})
        self.assertEqual(shown['history'][1]['routes'][LABEL]['note'], MODEL)
        stored = h.load_db()['items']
        self.assertEqual(stored['old-model'], self.db['items']['old-model'])
        self.assertEqual(stored['test-ui']['history'][:2], self.db['items']['test-ui']['history'])
        self.assertNotIn(LABEL, json.dumps(stored, ensure_ascii=False))
        self.assertFalse(self.cli(PLAN, 'check')['errors'])

    def test_atomic_authorization(self):
        self.prepare()
        for who in (h.LEAD, h.DEV, ART, MODEL):
            self.bad('定版分发', who, **self.batch)
        for changes in [dict(rev=0), dict(turn=A), dict(turn=''), dict(scope='方向'), dict(plan_version=''),
                        dict(routes={}), dict(routes={**self.routes, PLAN: {}})]:
            self.bad('定版分发', PLAN, **{**self.batch, **changes})
        for files in ([], self.spec, [DRAFT], ['outputs/主策划/无.md'], self.routes[ART]['files']):
            batch = deepcopy(self.batch)
            batch['routes'][h.DEV]['files'] = files
            self.bad('定版分发', PLAN, **batch)
        self.put(self.spec[0], '改动')
        self.bad('定版分发', PLAN, **self.batch)
        self.assertFalse(h.inbox(self.db, PLAN))

    def test_replies(self):
        self.prepare()
        self.routes[MODEL] = dict(priority='后置', note='本版后置')
        sent = self.send()
        snapshot = deepcopy(sent)
        self.bad('定版分发', PLAN, **self.batch)
        self.bad('交付', PLAN, files=self.spec, tests=TESTS)
        for who in (PLAN, h.LEAD, None, MODEL):
            self.bad('需求回执', who, result='已接手')
        self.bad('需求回执', ART, result='已接手', to=h.DEV)
        self.event('需求回执', ART, result='待澄清')
        self.bad('需求回执', h.DEV, rev=2, result='已接手')
        self.bad('需求答复', h.DEV, to=ART)
        self.bad('需求答复', PLAN, to=ART, scope='正式接入')
        self.bad('需求答复', PLAN, to=ART, files=self.routes[h.DEV]['files'])
        extra = 'outputs/主策划/更正.md'
        self.put(extra, '更正数字格式')
        self.event('需求答复', PLAN, to=ART, files=[extra])
        self.assertEqual(sent, snapshot)
        self.assertEqual(len(h.inbox(self.db, PLAN)), 3)
        self.assertEqual(h.inbox(self.db, MODEL)[0]['state'], '后置')
        self.assertNotIn(extra, h.inbox(self.db, h.DEV)[0]['files'])
        row, = h.inbox(self.db, ART)
        self.assertIn(extra, row['files'])
        self.assertEqual(row['state'], '待接手')
        self.assertEqual(row['receipt']['result'], '待澄清')
        self.put(extra, '覆盖原稿')
        self.bad('需求回执', ART, result='已接手')
        self.assertEqual(h.inbox(self.db, ART)[0]['state'], '待复查')
        self.assertFalse(h.inbox(self.db, ART)[0]['answer']['files'])
        self.assertIn('停止使用', h.board(self.db))
        self.assertTrue(h.check(self.db))
        self.assertFalse(h.snapshot(self.db))
        self.assertFalse(h.f7(self.db, V))

    def test_output(self):
        self.prepare()
        self.send()
        self.bad('需求回执', ART, result='已交回')
        self.bad('需求回执', ART, result='已交回', output='test-ui')
        self.event('送审', ART, id='new-art', turn=B, files=[DRAFT])
        self.bad('需求回执', MODEL, result='已交回', output='new-art')
        self.bad('需求回执', h.DEV, result='已交回', output='new-art', version=V)
        self.event('需求回执', ART, result='已交回', output='new-art')
        self.assertEqual(h.inbox(self.db, ART)[0]['state'], '已交回')
        self.assertFalse(h.snapshot(self.db))
        self.event('撤回', ART, id='new-art')
        self.assertEqual(h.inbox(self.db, ART)[0]['state'], '待复查')

    def test_cancel_replace(self):
        self.prepare()
        self.send()
        self.event('需求回执', ART, result='已接手')
        self.event('撤回', PLAN)
        self.bad('需求答复', PLAN, to=ART)
        self.bad('需求回执', ART, result='已交回', output='unknown')
        self.event('送审', PLAN, files=self.spec, turn=C)
        self.bad('定版分发', PLAN, **self.batch)
        self.send(turn=C.replace('3', '4'), plan_version='0.2')
        old, new = h.inbox(self.db, ART)
        self.assertFalse(old['files'])
        self.assertEqual(old['state'], '已撤回')
        self.bad('需求回执', ART, result='已接手', rev=old['rev'])
        self.assertEqual(new['state'], '待接手')
        self.assertFalse(new['receipt'])
        self.event('送审', PLAN, files=self.spec, turn=C.replace('3', '5'))
        self.assertEqual(h.inbox(self.db, h.DEV)[-1]['state'], '已换稿')
        self.bad('需求回执', ART, result='已接手')

    def test_f7(self):
        self.prepare()
        self.send()
        self.bad('确认', PLAN, scope='正式接入', turn=B)
        self.event('确认', PLAN, scope='正式接入', turn=C)
        self.event('交付', PLAN, files=self.spec, tests=TESTS)
        self.stage('开工')
        self.event('领取', h.DEV, version=V)
        self.event('接入', h.DEV, version=V, lua=LUA, reader=READER)
        self.stage('功能完成')
        self.stage('打包前')
        self.bad('需求回执', h.DEV, result='已交回', output='test-ui', version='9.9')
        self.event('需求回执', h.DEV, result='已交回', note='已在目标版实现', version=V, output='test-ui')
        self.assertEqual(h.f7(self.db, V), TESTS)
        self.assertFalse(h.review(self.db, V)['pending'])
        self.bad('验收', h.DEV, version=V, turn=B)
        self.event('验收', h.DEV, version=V, turn=C.replace('3', '4'))
        self.assertEqual(h.inbox(self.db, h.DEV)[0]['state'], '已交回')

    def test_cli(self):
        self.prepare()
        self.send(scope='正式接入')
        self.event('交付', PLAN, files=self.spec, tests=TESTS)
        with h.edit(initial=True) as db:
            db.update(self.db)

        self.assertEqual(len(self.cli(h.LEAD, 'inbox')), 3)
        self.assertEqual(self.cli(ART, 'list'), self.cli(ART, 'inbox'))
        scan = self.cli(h.DEV, 'scan', '开工', V)
        self.assertNotIn('routes', scan['items'][0])
        self.assertEqual(scan['inbox'], self.cli(h.DEV, 'inbox'))
        self.put('work/ack.json', json.dumps(dict(action='需求回执', id='test-ui', rev=3, result='暂缓', note='等确认')))
        self.assertEqual(self.cli(ART, 'apply', 'work/ack.json')['state'], '暂缓')
        self.assertFalse(self.cli(PLAN, 'check')['errors'])


if __name__ == '__main__':
    unittest.main()
