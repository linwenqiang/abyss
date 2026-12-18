"""本轮只读验收。记录是否有并行会话改动过既有文件，不改动发布目录。"""
from pathlib import Path
import json
import re
import runpy
import sys
from urllib.parse import unquote
here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent))
import handoff as h
root = h.ROOT
out = root / 'outputs'
project = out / '项目协作'
before = here / 'baseline'
rules = (root / 'AGENTS.md').read_text(encoding='utf-8-sig')
all_roles = h.roles()
print('registered', all_roles)
assert h.current() == h.LEAD
count = 0
for name, code in all_roles.items():
    card = project / (name + '.md')
    method = project / '方法' / card.name
    assert f'[{name}](outputs/项目协作/{name}.md)' in rules
    assert f'(方法/{name}.md)' in card.read_text(encoding='utf-8-sig')
    assert name in rules and method.stat().st_size > 600 and code in rules
    old = before / card.name
    if old.exists():
        original = old.read_text(encoding='utf-8-sig').splitlines()
        assert all(line in card.read_text(encoding='utf-8-sig') for line in original)
for p in [root / 'AGENTS.md', *project.rglob('*.md')]:
    body = p.read_text(encoding='utf-8-sig')
    assert '�' not in body
    for rel in re.findall(r'\]\(([^)\n]+)\)', body):
        link = (p.parent / unquote(rel)).resolve()
        assert link.is_relative_to(root) and link.is_file(), (p, rel)
        count += 1
print('role cards and links', count, 'OK')
assert h.digest(before/'iteration.py') == h.digest(root/'work/iteration.py')
render = runpy.run_path(str(root / 'work/iteration.py'))['report']
for v in ('03', '03.1', '03.2', '03.2.1'):
    d = h.read(root / f'work/iterations/{v}.json')
    text = render(d)
    published = (out / f'生产记录-{v}.md').read_text(encoding='utf-8-sig')
    if v in ('03', '03.1'):
        # 这两版早于本次入口分工，保留历史称谓。只准三处既有的模板文字差异。
        assert published.count('主控配置') == published.count('主控发起的游戏启动') == 1
        published = published.replace('主控配置', '开发负责人配置').replace('主控发起的游戏启动', '开发负责人发起的游戏启动')
        published = published.replace('并行时间不等于节省时间。子任务在岗包含等待命令的时间，主控、美术会话及独立验收不计入开发重叠。',
                                      '只统计标为 dev 的开发子任务之间的重叠，在岗时间包含等待命令的时间。不能据此直接推算节省时间。')
    assert text == published, v
    print('historical report, checks and archive hash', v, 'OK')
records = h.read(before / 'production.json')
different = []
for r in records:
    p = Path(r['Path'])
    if not (p.is_file() and h.digest(p).upper() == r['Hash']):
        different.append(str(p.relative_to(out)))
print('existing output hashes inspected', len(records), 'differences', len(different), different[:15])
assert not different
queue = h.load_db()
assert not h.check(queue)
for key, t in queue['items'].items():
    print(key, t['state'], t.get('scope', '尚未授权'), t['history'][-1]['by'], t['rev'])
assert queue['items']['model-builder-03']['scope'] == '隔离验证'
print('release and role checks passed')
