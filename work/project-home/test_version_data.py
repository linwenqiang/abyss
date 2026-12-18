"""纯内存的版本归属和状态回归。"""
from copy import deepcopy
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from version_data import build


def routes(version='0.1', rev=3, scope='版本范围'):
    base = dict(id='plan', plan_version=version, rev=rev, title='V' + version + ' · 据点',
                scope=scope, approval={'note': '本版目标是验证采集与建造。参数待调。'},
                state='待接手', priority='必需', receipt={}, answer={})
    return [
        dict(base, to='Y3-美术', state='已交回', receipt=dict(output='ui', result='已交回')),
        dict(base, to='Y3-模型哥', priority='可占位', note='先核对轮廓。暂不替换模型。'),
        dict(base, to='Y3-开发', note='只核对规则。原暂停项保留。'),
    ]


def ticket(key, title, state='待确认', owner='Y3-美术', **kwargs):
    return dict(id=key, title=title, state=state, owner=owner, **kwargs)


class TestVersionData(unittest.TestCase):
    def setUp(self):
        self.current = routes()
        self.tickets = [
            ticket('ui', '整屏图'),
            ticket('tower', 'V0.1 · 落点', at='2026-12-18'),
            ticket('plan', 'V0.1 · 据点', '已确认', 'Y3-策划', scope='版本范围'),
            ticket('idea', '建造讨论', owner='Y3-策划'),
            ticket('sample', '样模', '独立副本 · 通过', 'Y3-角色与模型', scope='隔离验证'),
            ticket('hud', '底栏', '已接入', v='03.2.2'),
        ]
        self.s = dict(receipts=self.tickets, release={'v': '03.2.2', 'flags': ['1'] * 6})

    def view(self):
        return build(self.s, self.current, self.current, None)

    def test_scope_and_states(self):
        original = deepcopy((self.s, self.current))
        v = self.view()
        self.assertEqual((self.s, self.current), original)
        self.assertEqual((v['plan'], v['title'], v['scope'], v['summary']),
                         ('V0.1', '据点', '仅确认范围', '验证采集与建造。'))
        self.assertEqual([t['id'] for t in v['reviews']], ['tower', 'ui'])
        self.assertIs(v['reviews'][0], self.tickets[1])
        self.assertEqual(v['other'], [self.tickets[3]])
        self.assertEqual(v['integrated'], ['底栏'])
        self.assertFalse(v['alert'])
        self.assertEqual([r['name'] for r in v['roles']], ['策划', '美术', '角色与模型', '开发', '试玩'])
        self.assertEqual([r['status'] for r in v['roles']], ['仅确认范围', '已送审', '待接手', '待接手', '未交付'])
        for row in v['roles']:
            self.assertEqual(set(row), {'name', 'status', 'brief', 'detail', 'tone'})
            self.assertTrue(all(isinstance(text, str) for text in row.values()))
            self.assertIn(row['tone'], ('green', 'blue', 'gray', 'amber', 'red'))
        self.assertIn('可占位', v['roles'][2]['brief'])
        self.assertIn('只核对', v['roles'][3]['brief'])
        self.assertIn('未授权开发', v['roles'][3]['brief'])
        self.assertIn('暂停', v['roles'][3]['detail'])
        self.assertIn('未交付试玩版', v['missing'])

    def test_full_version_tokens_and_conflicting_evidence(self):
        self.tickets.extend([
            ticket('patch', 'V0.1.2 · 预览'),
            ticket('later', 'V0.10 · 预览'),
            ticket('dev', 'Demo 0.1', v='0.1'),
            ticket('mixed', 'V0.1 · 预览', draft={'outputs/美术/V0.10/旧稿.png': 'x'}),
            ticket('folder', '墙体', draft={'outputs\\美术\\V0.1\\01\\墙体.png': 'x'}),
            ticket('token', 'v0.1 · 左下角'),
            ticket('word', 'AV0.1稿'),
            ticket('closed', 'V0.1 · 旧稿', '已撤回'),
        ])
        self.tickets[0]['title'] = 'V0.10 · 旧图'
        v = self.view()
        self.assertEqual({t['id'] for t in v['reviews']}, {'tower', 'folder', 'token'})
        self.assertEqual({t['id'] for t in v['other']}, {'idea', 'ui', 'later', 'patch', 'dev', 'mixed', 'word'})
        self.assertTrue(v['alert'])
        self.assertNotIn('V0.10', v['roles'][1]['detail'])

    def test_same_version_replaced_draft_needs_new_link(self):
        self.tickets[0]['title'] = 'V0.1 · 旧整屏'
        old = [dict(r, state='已换稿', warning='旧需求停用') for r in self.current]
        new = routes(rev=6)
        new[0].update(receipt={}, state='待接手')
        v = build(self.s, new, old + new, None)
        self.assertEqual([t['id'] for t in v['reviews']], ['tower'])
        self.assertNotIn('旧整屏', v['roles'][1]['detail'])
        self.assertIn(self.tickets[0], v['other'])
        linked = routes(rev=7)
        v = build(self.s, linked, old + linked, None)
        self.assertIn(self.tickets[0], v['reviews'])
        self.assertFalse(v['alert'])

    def test_no_dispatch_and_faults_do_not_hide_pending_work(self):
        blank = build({}, [], [], None)
        self.assertEqual(blank['plan'], '')
        self.assertEqual(len(blank['roles']), 5)
        self.assertFalse(blank['alert'] or blank['reviews'] or blank['integrated'] or blank['missing'])
        for reason in ('已撤回', '已换稿', '待复查'):
            stopped = [dict(r, state=reason, warning='停用') for r in self.current]
            for selected in ([], stopped, self.current):
                v = build(self.s, selected, stopped, None)
                self.assertTrue(v['alert'])
                self.assertFalse(v['plan'] or v['reviews'])
                self.assertEqual(len(v['other']), 3)
                self.assertEqual(v['integrated'], ['底栏'])
        self.assertIn('附件失效', build(self.s, self.current, [], '附件失效')['alert'])

    def test_new_revision_gets_its_own_scope_and_no_stale_goal(self):
        old = [dict(r, state='已换稿', warning='旧需求停用') for r in self.current]
        new = routes('0.10', 5)
        new[0].update(approval={'note': '细节另议。'}, receipt={}, state='待接手')
        self.tickets.append(ticket('new', 'V0.10 · 新稿'))
        v = build(self.s, new, old + new, None)
        self.assertEqual(v['plan'], 'V0.10')
        self.assertFalse(v['summary'] or v['alert'])
        self.assertEqual([t['id'] for t in v['reviews']], ['new'])
        self.assertFalse(build(self.s, self.current, old + new, None)['plan'])

    def test_development_paused_and_sample_returned(self):
        model, dev = self.current[1:]
        model.update(to='Y3-角色与模型', state='已交回', receipt={'output': 'sample', 'result': '已交回'})
        dev.update(state='暂缓', receipt=dict(note='等待原窗口恢复', result='暂缓'))
        v = self.view()
        self.assertEqual(v['roles'][2]['status'], '隔离样品')
        self.assertIn('未正式接入', v['roles'][2]['brief'])
        self.assertEqual(v['roles'][3]['status'], '暂缓')
        self.assertIn('等待原窗口恢复', v['roles'][3]['brief'])
        model.update(state='无需', priority='无需', receipt={})
        dev.update(state='后置', priority='后置', receipt={})
        self.assertFalse(any('开发' in s or '模型' in s for s in self.view()['missing']))

    def test_activation_and_local_feedback_cannot_prove_acceptance(self):
        self.current = routes(scope='正式接入')
        self.current[2].update(state='已交回', receipt=dict(version='03.2.2', output='hud', result='已交回'))
        plan = self.tickets[2]
        plan.update(scope='正式接入', v='03.2.2', state='开发已领取')
        self.tickets.extend([ticket('old', '旧版', '已接入', v='03.2.20'),
                             ticket('defer', '延期', '延期至 04', v='03.2.2')])
        self.assertEqual(self.view()['roles'][4]['status'], '未交付')
        plan.update(state='已接入')
        self.assertEqual(self.view()['roles'][4]['status'], '待试玩')
        plan.update(state='已验收')
        self.assertEqual(self.view()['roles'][4]['status'], '已验收')
        self.assertEqual(set(self.view()['integrated']), {'底栏', 'V0.1 · 据点'})
        self.s['release']['v'] = '03.2.20'
        v = self.view()
        self.assertEqual(v['integrated'], ['旧版'])
        self.assertIn('非当前发布', v['roles'][4]['brief'])


if __name__ == '__main__':
    unittest.main()
