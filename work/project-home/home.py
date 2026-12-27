"""制作人首页。打开时读本地资料，刷新一次后退出。不会启动游戏。"""
import ast
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from urllib.parse import quote

BASE = Path(__file__).resolve().parent
ROOT = BASE.parents[1]
OUT = ROOT / 'outputs'
PAGE = OUT / '项目协作/项目首页.html'
CLOCK = timezone(timedelta(hours=8))


def read(path):
    return path.read_text(encoding='utf-8-sig')


def ref(path):
    """仅链接实际发布目录内存在的文件。"""
    path = path.resolve()
    if not path.is_relative_to(OUT.resolve()) or not path.is_file():
        return ''
    return '../' + quote(path.relative_to(OUT.resolve()).as_posix(), safe='/.-_')


def data(name):
    return json.loads(read(name))


def alias(name):
    return str((OUT / name).resolve()) if re.fullmatch(r'开始试玩-[^\\/:]+\.lnk', name) and ref(OUT / name) else ''


def clean(text):
    return re.sub(r'[*`]', '', text.strip())


def cells(text):
    return [[clean(x) for x in line.strip()[1:-1].split('|')]
            for line in text.splitlines() if line.strip().startswith('|') and line.strip().endswith('|')]


def load_release():
    baseline = ROOT / 'CURRENT_BASELINE.md'
    if baseline.is_file():
        entry = re.search(r'Native-(\d+).*?\]\(outputs/(开始试玩-V([0-9.]+)[^/]+\.lnk)\)', read(baseline))
        if entry:
            tag, name, version = entry.groups()
            doc = ref(OUT / f'V{version}/验真/{tag}/试玩验收.md')
            return dict(v=version, code='V'+version.replace('.', ''), name=name.split(version,1)[1][:-4],
                        route=[], change='Native-'+tag, rows=[], chart='', shortcut=alias(name),
                        doc=doc, report=doc, brief='按 F8 调试，试玩后直接口述反馈。')
    md = read(OUT / '来自深渊-版本清单.md')
    head = md.split('## 旧版本留档', 1)[0]
    ver = re.search(r'^# .+?Demo\s+([0-9.]+)', head, re.M)
    arch = '**当前试玩 → [V0.1 新架构验证版' in head
    if not ver and not arch:
        raise ValueError('未能识别当前版本号')
    v = '0.1' if arch else ver[1]
    route = []
    for row in cells(head):
        if len(row) != 4:
            continue
        m = re.match(r'(\d+(?:\.\d+)*)\s+(.+)', row[1])
        if m:
            route.append(dict(v=m[1], title=m[2], status=row[0], change=row[2], test=row[3]))
    if arch:
        doc = ref(OUT / 'V0.1-新架构验证版-试玩清单.md')
        return dict(v=v, code='V01', name='采木、建墙、守三波', route=route,
                    change='新架构验证版 · 4200 自由镜头', rows=[], chart='',
                    shortcut=alias('开始试玩-V0.1新架构版.lnk'), doc=doc, report=doc,
                    brief='按 F8 调试，点右上角重开本局。')
    current = next((x for x in route if x['v'] == v), {})
    f7 = [a for a in cells(head) if len(a) == 3 and a[0].isdigit()]
    link = re.search(r'\]\((开始试玩-[^)]+\.lnk)\)', head)
    return dict(v=v, code=v.replace('.', ''), name=current.get('title', '当前发布版本'),
                change=current.get('change', '详情见版本清单'), shortcut=alias(link[1]) if link else '',
                rows=f7, route=route, brief=clean(next((s for s in head.splitlines() if s.startswith('**')), '')),
                doc=ref(OUT / '来自深渊-版本清单.md'), report=ref(OUT / ('生产记录-' + v + '.md')),
                chart=ref(OUT / '来自深渊-版本总览.png'))


def read_slot(raw, code, keys):
    lines = raw.split(b'\n')
    head = re.fullmatch(rb'ABYSS' + code.encode() + rb' ([1-9][0-9]{0,8}) ([012]+)', lines[0])
    if not head or len(head[2]) != len(keys) or len(lines) != len(keys) + 3 or lines[-2:] != [b'END ' + head[1], b'']:
        raise ValueError('记录不完整')
    for i, key in enumerate(keys, 1):
        prefix = f'{i} {key} '.encode()
        note = lines[i][len(prefix):]
        if not lines[i].startswith(prefix) or not (re.fullmatch(rb'[ -~]{1,800}', note)
                and note.strip() not in (b'', b'-') if head[2][i - 1:i] == b'2' else note == b'-'):
            raise ValueError('记录不匹配')
    return int(head[1]), head[2].decode(), raw


def feedback(script, code, rows, reader):
    blank = ['?'] * len(rows)
    if not script.is_dir() or not rows or not reader.exists():
        return blank, '找不到对应版本的题表或试玩目录，未作判定。'
    try:
        tree = ast.parse(read(reader))
        values = [ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
                  and any(isinstance(a, ast.Name) and a.id == 'ITEMS' for a in n.targets)]
        keys = [k for k, label in values[0]]
        if len(keys) != len(rows) or [r[0] for r in rows] != list(map(str, range(1, len(keys)+1))):
            raise ValueError('题数不一致')
    except (SyntaxError, ValueError, TypeError, IndexError, OSError):
        return blank, '本版题号或格式有变化，请以游戏内 F7 为准。'
    slots = []
    for i in (1, 2):
        path = script / f'abyss_checklist_{code}_{i}.txt'
        try:
            with path.open('rb') as f:
                raw = f.read(5121)
            if len(raw) > 5120:
                raise ValueError()
            slots.append(read_slot(raw, code, keys))
        except FileNotFoundError:
            continue
        except (ValueError, OSError):
            return blank, '有记录无法核对，请在本版 F7 确认。'
    if not slots:
        return ['0'] * len(rows), '本机默认试玩目录还没有这一版的反馈。'
    if len(slots) == 2 and slots[0][0] == slots[1][0] and slots[0] != slots[1]:
        return blank, '同一次保存的两份记录不一致，结果待复查。'
    latest = max(slots, key=lambda s: s[0])
    return list(latest[1]), '已读取本机默认试玩副本的最新 F7 记录。其他副本单独保存。'


def game_trace(script, code):
    path = script / '.log/lua_player01_test_account1.log'
    try:
        with path.open('rb') as f:
            f.seek(max(0, path.stat().st_size - 1500000))
            text = f.read().decode('utf-8', 'replace')
    except OSError:
        return '未读到本机对局记录', ''
    prefix = r'\[Abyss' + code + r'\] '
    if not re.search(prefix, text):
        return '未读到本版对局记录', ''
    hits = re.findall(r'^\[([0-9-]+ [0-9:]+)\.\d+\].*?' + prefix +
                      r'END round=\d+ result=([a-z]+)\b', text, re.M)
    if not hits:
        return '本机有运行记录，尚未核到对局结果', ''
    outcome = {'win':'获胜', 'lose':'落败', 'loss':'落败'}.get(hits[-1][1], '已结束')
    single = '单人' if 'solo=true' in text else ''
    return '本机最近一局' + single + '战斗' + outcome, hits[-1][0]


def handoffs():
    try:
        db = data(ROOT / 'work/handoffs/queue.json')
        entries = []
        for t in db['items'].values():
            if t['state'] == '已撤回':
                continue
            state = t['state']
            if state == '待接入' and t.get('decision'):
                state = '开发已领取' if t['decision'] == '领取' else '延期至 ' + t.get('target', '')
            if state == '验证已记录':
                state = '独立副本 · ' + t.get('result', '已验证')
            entries.append(dict(id=t['id'], owner=t['owner'], title=t['title'], state=state, scope=t.get('scope',''),
                                note=t['note'], v=t.get('version', ''), at=t['history'][-1]['at'].replace('T',' '),
                                draft=t.get('draft', {}) if state=='待确认' else {},
                                artifacts=t.get('draft', {}) if state in ('已确认','待接入','已接入','已验收','开发已领取') else {}))
        return entries
    except (ValueError, KeyError, IndexError, TypeError, AttributeError, OSError):
        return []


def collect():
    release = load_release()
    v, code = release['v'], release['code']
    script = OUT / f'Y3-Abyss-Demo{code}/Abyss{code}/maps/EntryMap/script'
    reader = ROOT / f'work/demo{code}/report/read_feedback.py'
    if code.startswith('V') and code != 'V01':
        release.update(flags=[], feedback='试玩后直接口述反馈。', run='本地验收记录见试玩包。', runAt='')
    elif code == 'V01':
        release.update(flags=[], feedback='试玩后直接口述反馈。', run='原清单 L0–L2 通过，L3 未跑。', runAt='')
    else:
        release['flags'], release['feedback'] = feedback(script, code, release['rows'], reader)
        release['run'], release['runAt'] = game_trace(script, code)
    project = data(BASE / 'decisions.json')
    entries = project['decisions']
    assert len({t['id'] for t in entries}) == len(entries) and project['focus'] in {t['id'] for t in entries}
    assert all(t['status'] in ('已定','待定','暂缓','备选') for t in entries)
    docs = {}
    for key, path in {
        'handoff':'项目协作/交付看板.md','plan':'主策划/建造-第一次玩法验证.md',
        'model':'美术/角色/建筑者/04/验证记录.md','checks':'来自深渊-版本清单.md',
        'mesh':'美术/角色/建筑者/03/模型验证与交接.md',
        'hud':'美术/战斗界面-03-整屏.png','console':'美术/试玩控制台-04-整屏.png',
        'builder':'美术/角色/建筑者/04/01-待机.png','walk':'美术/角色/建筑者/04/02-行走.png',
        'hudSpec':'美术/接入-战斗03/接入.md','consoleSpec':'美术/接入-控制台04/接入.md',
        'art':'美术/来自深渊-美术标准.md','wall':'来自深渊-建筑摆放标准.md',
        'modelzip':'美术/角色/建筑者/04/建筑者04-Y3试玩.zip'
    }.items():
        docs[key] = ref(OUT / path)
    history = [x for x in release['route'] if '交付' in x['status'] or x['v'] == v]
    if ref(OUT / '生产记录-03.1.md') and not any(r['v'] == '03.1' for r in history):
        history.append(dict(v='03.1',title='逐节建造与实时调参',change='逐段续建，实时调整镜头。'))
    for row in history:
        row['file'] = ref(OUT / f"生产记录-{row['v']}.md")
    history.sort(key=lambda x: tuple(map(int, x['v'].split('.'))), reverse=True)
    return dict(release=release, history=history, plan=project, receipts=handoffs(), docs=docs,
                updated=datetime.now(CLOCK).strftime('%Y-%m-%d %H:%M:%S'))


def render(snapshot):
    template = read(BASE / 'index.html')
    if template.count('__PROJECT_DATA__') != 1:
        raise ValueError('首页模板不完整')
    body = json.dumps(snapshot, ensure_ascii=False, separators=(',', ':')).replace('<', r'\u003c')
    return template.replace('__PROJECT_DATA__', body)


def publish():
    html = render(collect())
    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=PAGE.parent, delete=False) as f:
        f.write(html)
    try:
        os.replace(f.name, PAGE)
    finally:
        Path(f.name).unlink(missing_ok=True)


if __name__ == '__main__':
    if '--open' in sys.argv:
        import runpy
        runpy.run_path(str(BASE / 'board.py'), run_name='__main__')
    else:
        print('项目首页已迁移至原生画板。使用 --open 打开画板。')
