"""来自深渊的本地交接。只有会话主动执行命令时才读写，无后台进程。"""
import argparse
import ast
from contextlib import contextmanager
from datetime import datetime, timezone, timedelta
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
DEV, LEAD = 'Y3-开发', 'Y3-总控'
PLAN = 'Y3-策划'
MODEL, MODEL_LABEL = 'Y3-角色与模型', 'Y3-模型哥'
RECIPIENTS = ('Y3-美术', MODEL, DEV)
REPLIES = ('需求回执', '需求答复')
OWNERS = {'Y3-美术': '美术/', MODEL: '美术/角色/', PLAN: '主策划/'}
STAGES = ('开工', '功能完成', '打包前')
CLOCK = timezone(timedelta(hours=8))


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def now():
    return datetime.now(CLOCK).isoformat(timespec='seconds')


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def role_key(name):
    """岗位改名后仍沿用原账本键和权限。"""
    return MODEL if name == MODEL_LABEL else name


def display_role(name):
    return MODEL_LABEL if name == MODEL else name


def roles():
    rules = (ROOT / 'AGENTS.md').read_text(encoding='utf-8-sig')
    pairs = re.findall(r'^\| \[(Y3-[^\]]+)\].*?`([a-f0-9-]{36})` \|', rules, re.M)
    registry = {role_key(name): thread for name, thread in pairs}
    require(len(pairs) == len(registry) == len(set(registry.values())) == 5
            and set(registry) == set(OWNERS) | {LEAD, DEV}, '请检查项目入口的会话登记')
    return registry


def current():
    return next((k for k, v in roles().items() if v == os.getenv('CODEX_THREAD_ID')), None)


def field(obj, key):
    s = obj.get(key)
    require(isinstance(s, str) and 0 < len(s.strip()) <= 600 and '\n' not in s and '\r' not in s,
            '请填一行有效的 ' + key)
    return s.strip()


def version(v):
    require(isinstance(v, str) and re.fullmatch(r'[0-9]+(?:\.[0-9]+)*', v), '版本号示例 03.2.1')
    return v


def turn(e):
    t = field(e, 'turn')
    require(re.fullmatch(r'[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}', t), '请记录真实来源轮次 ID')
    return t


def fresh_turn(e, record):
    """同一事项保留历次批准边界，换稿、撤回、复测后不得复用。"""
    new = turn(e)
    for prior in record.get('history', []):
        used = [prior.get('approval', {}).get('turn'), prior.get('evidence', {}).get('player_turn'),
                prior.get('reopen_turn')]
        if record['owner'] == PLAN:
            used.extend([prior.get('draft_turn'), prior.get('source_turn')])
        require(new not in [t.strip() for t in used if t], '该轮次已用于本项之前的决定，请核对原话与新稿')
    return new


def asset(name, owner=None):
    require(isinstance(name, str) and name and not re.search(r'[\x00-\x1f\\:|]', name)
            and all(part and part not in ('.', '..') and not part.endswith((' ', '.'))
                    for part in name.split('/')), '文件必须使用项目相对路径和 /')
    base = 'outputs/' if owner else ('work/', 'outputs/')
    require(name.startswith(base), '材料路径应从 outputs/ 开始，验证证据可在 work/ 下')
    if owner:
        require(name.startswith('outputs/' + OWNERS[owner]) and
                not (owner == 'Y3-美术' and name.startswith('outputs/美术/角色/')), '材料不在本方目录')
    path = ROOT / name
    require(path.resolve() == path and path.is_file() and path.stat().st_size > 0,
            '请核对实际文件，禁止外部路径、空文件或链接 ' + name)
    return path


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def files(e, owner=None):
    names = e.get('files')
    require(isinstance(names, list) and names, '缺少实际文件 files')
    return {name: digest(asset(name, owner)) for name in names}


def drift(item, keys=('draft', 'package')):
    for key in keys:
        for name, expected in item.get(key, {}).items():
            try:
                if digest(asset(name, item['owner'])) != expected:
                    return '文件已变化 ' + name
            except (OSError, ValueError):
                return '缺少原件 ' + name
    return ''


def questions(e):
    tests = e.get('tests')
    require(isinstance(tests, list) and tests, '缺少试玩题目 tests')
    keys = set()
    for row in tests:
        require(isinstance(row, list) and len(row) == 3 and
                all(isinstance(t, str) and t.strip() and not re.search(r'[\x00-\x1f]', t) for t in row)
                and re.fullmatch(r'[a-z][a-z0-9_]{0,31}', row[0]) and row[0] not in keys,
                '每题需唯一英文键、操作、可观察结果')
        keys.add(row[0])
    return tests


def inspect_build(e, tests):
    """只读核对实际 Lua 表与 F7 读取端，不执行任何交付代码。"""
    lua = asset(field(e, 'lua'))
    reader = asset(field(e, 'reader'))
    require(lua.name == 'checklist.lua' and lua.parent.name == 'script' and reader.name == 'read_feedback.py',
            '请提供本版工程 script/checklist.lua 和 read_feedback.py')
    text = lua.read_text(encoding='utf-8-sig')
    block = re.search(r'(?ms)^\s*local\s+items\s*=\s*\{(.*?)^\s*\}', text)
    require(block, '未找到本版 F7 题表')
    rows = re.findall(r"(?m)^\s*\{\s*'([^']+)'\s*,\s*'([^']+)'\s*,\s*'([^']+)'\s*\}\s*,?\s*$", block[1])
    tree = ast.parse(reader.read_text(encoding='utf-8-sig'))
    defs = [n for n in tree.body if isinstance(n, ast.Assign) and
            any(isinstance(x, ast.Name) and x.id == 'ITEMS' for x in n.targets)]
    require(len(defs) == 1, '请核对试玩读取端 ITEMS')
    keys = [k for k, _ in ast.literal_eval(defs[0].value)]
    require(keys == [row[0] for row in rows] and len(set(keys)) == len(keys)
            and all(tuple(t) in rows for t in tests), 'F7 题目、交付条件或读取键不一致')
    code = version(e['version']).replace('.', '')
    read_source = reader.read_text(encoding='utf-8-sig')
    require('ABYSS' + code + ' ' in text and 'ABYSS' + code + ' ' in read_source,
            '请核对两端的版本标识')
    dimensions = re.findall(r'\[012\]\{([0-9]+)\}', read_source)
    require(all(int(n) == len(keys) for n in dimensions), '读取端记录长度与题目数不匹配')
    return {e['lua']: digest(lua), e['reader']: digest(reader)}, keys


def snapshot(db, v=None):
    """只列出需要开发处理的工作，包括延期与待验，过滤无关的草稿。"""
    return {t['id']: t['rev'] for t in db['items'].values() if
            t['state'] in ('待接入', '已接入') or feedback_issue(t) or
            (v and t.get('version') == v and t['state'] in ('已验收', '退回修改'))}


def active_version(db):
    return next((s['version'] for s in reversed(db['scans']) if s['stage'] == '开工'), None)


def manifest(db, v):
    """本版构建只取核准的材料。回读旧版反馈不改变新版构建。"""
    return {k: t['build_rev'] if t['state'] in ('已接入', '已验收') and 'build_rev' in t
            else next(e['rev'] for e in reversed(t['history']) if e['action'] not in REPLIES)
            for k, t in db['items'].items()
            if t['state'] == '待接入' or t.get('version') == v}


def build_issues(db, v):
    items = [t for t in db['items'].values()
             if t.get('version') == v and t['state'] in ('已接入', '已验收')]
    tests = f7(db, v)
    issues = []
    for t in items:
        if t['build'] != items[0]['build'] or t['packed_tests'] != tests:
            issues.append(t['id'] + ' 交付有变，请按最新合并题表重新接入')
        for name, expected in t['build'].items():
            try:
                good = digest(asset(name)) == expected
            except (OSError, ValueError):
                good = False
            if not good:
                issues.append(t['id'] + ' 版本文件已变，需再核对')
    return issues


def view(t):
    return {k: value for k, value in t.items() if k != 'history'}


def route_files(data, used, required=False):
    if not required and data.get('files', []) == []:
        return {}
    docs = files(data, PLAN)
    require(any(name.lower().endswith('.md') for name in docs), '请附该岗位的独立 Markdown 需求说明')
    for name in docs:
        path = (ROOT / name).resolve()
        require(path not in used, '各岗位需求与原稿、补充说明需分开保留 ' + name)
        used.add(path)
    return docs


def dispatch(t, e, old, who):
    require(who == t['owner'] == PLAN and t.get('state') == '待确认', '仅策划可对待确认的本版原稿定版分发')
    require(e.get('scope') in ('版本范围', '正式接入'), '请核对策划定版授权范围')
    change = drift(t, ('draft',))
    require(not change, change)
    routes = e.get('routes')
    require(isinstance(routes, dict), '请提供岗位需求 routes')
    require(not (MODEL in routes and MODEL_LABEL in routes), '同一份需求不能同时使用模型岗的新旧名称')
    routes = {role_key(name): data for name, data in routes.items()}
    require(set(routes) == set(RECIPIENTS), '请逐一说明美术、模型哥、开发的需求')
    used = {(ROOT / name).resolve() for name in t['draft']}
    result = {}
    for role in RECIPIENTS:
        data = routes[role]
        require(isinstance(data, dict) and set(data) <= {'priority', 'note', 'files'}, '请核对岗位需求字段')
        p = field(data, 'priority')
        require(p in ('必需', '可占位', '后置', '无需'), '请注明必需、可占位、后置或无需')
        active = p in ('必需', '可占位')
        result[role] = dict(priority=p, note=field(data, 'note'), files=route_files(data, used, active),
                            state='待接手' if active else p)
    decision = fresh_turn(e, old)
    # Codex 的 UUIDv7 前 48 位为毫秒时间。其他格式只核对是否已用过。
    if decision[14] == t['draft_turn'][14] == '7':
        require(decision[:13] >= t['draft_turn'][:13], '定版轮次早于当前原稿')
    t.update(state='已确认', approval=dict(turn=decision, note=field(e, 'note')),
             scope=e['scope'], plan_version=version(e.get('plan_version')), routes=result)


def output_issue(db, role, receipt):
    key = receipt.get('output')
    if not key:
        return ''
    item = db['items'].get(key)
    if (not item or (role != DEV and item['owner'] != role) or
            item['state'] not in ('待确认', '已确认', '待接入', '已接入', '已验收', '验证已记录') or
            any(e['action'] == '送审' for e in item['history'][receipt.get('output_rev', item['rev']):])):
        return '请核对交回编号、所属岗位及当前稿件 ' + key
    if role == DEV and (item['state'] not in ('已接入', '已验收') or
                        item['version'] != receipt.get('version', item['version'])):
        return '请引用对应开发版已接入的交付编号'
    return drift(item) or evidence_issue(item)


def reply(db, t, e, who):
    """只更新一个岗位，保留原批准、交付说明、构建状态及所有旧快照。"""
    answer = field(e, 'action') == '需求答复'
    role = role_key(field(e, 'to')) if answer else who
    require(t['owner'] == PLAN and role in t.get('routes', {}) and (not answer or who == PLAN),
            '请在对应接收岗位回执，或由策划答复有效需求')
    allowed = {'to', 'files'} if answer else {'result', 'output', 'version'}
    require(set(e) <= {'id', 'rev', 'title', 'action', 'note'} | allowed, '需求往来不能修改定版内容与权限')
    r = dict(t['routes'][role])
    require(r['priority'] in ('必需', '可占位'), '后置、无需只作知会')
    issue = drift(t, ('draft',)) or drift(dict(owner=PLAN, draft=r['files']))
    require(not issue, issue + '，请停止使用并核对原件')
    record = dict(note=field(e, 'note'), at=now())
    if answer:
        used = {(ROOT / name).resolve() for docs in [t['draft'], *(a['files'] for a in t['routes'].values())]
                for name in docs}
        extra = route_files(e, used)
        r.update(state='待接手', answer=dict(record, files=extra), files={**r['files'], **extra})
    else:
        result = field(e, 'result')
        require(result in ('已接手', '待澄清', '暂缓', '已交回'), '请注明有效的需求处理结果')
        if 'version' in e:
            require(role == DEV, '仅开发回执可注明开发版本')
            record['version'] = version(e['version'])
        if 'output' in e or (result == '已交回' and role != DEV):
            record['output'] = field(e, 'output')
            issue = output_issue(db, role, record)
            require(not issue, issue)
            record['output_rev'] = db['items'][record['output']]['rev']
        r.update(state=result, receipt=dict(record, result=result))
    t['routes'] = {**t['routes'], role: r}


def batches(db):
    """取各次分发的首尾快照；已终止的批次不再获得新稿的可写修订号。"""
    for t in db['items'].values():
        if t['owner'] != PLAN:
            continue
        first = None
        for i, event in enumerate(t['history']):
            if event['action'] == '定版分发':
                first = event
            elif first and 'routes' not in event:
                retired = '已撤回' if event['action'] == '撤回' else '已换稿'
                yield first, t['history'][i-1], retired, '旧需求止用，' + event['note']
                first = None
        if first:
            yield first, t, '', drift(t, ('draft',))


def inbox(db, who):
    who = role_key(who)
    rows = []
    for first, t, retired, problem in batches(db):
        for role, r in t['routes'].items():
            if who not in (role, PLAN, LEAD):
                continue
            receipt = r.get('receipt', {})
            issue = problem or drift(dict(owner=PLAN, draft=r['files']))
            if not issue and r['state'] == '已交回':
                issue = output_issue(db, role, receipt)
            answer = r.get('answer', {})
            if issue and answer:
                answer = dict(answer, files={})
            rows.append(dict(id=t['id'], rev=t['rev'], title=t['title'], plan_version=t['plan_version'],
                             turn=first['approval']['turn'], scope=t['scope'], approval=t['approval'], to=role,
                             priority=r['priority'], state=retired or ('待复查' if issue else r['state']),
                             note=r['note'], files={} if issue else r['files'], warning=issue,
                             receipt=receipt, answer=answer))
    return rows


def transition(db, e, who, origin=None):
    """一条命令对应一次有版本号的变更。origin 仅用于总控首次登记已有候选。"""
    who, origin = role_key(who), role_key(origin)
    require(isinstance(e, dict), '操作需为 JSON 对象')
    key, action, note = field(e, 'id'), field(e, 'action'), field(e, 'note')
    require(re.fullmatch('[a-z][a-z0-9-]{1,63}', key), '请使用短英文编号')
    old = db['items'].get(key, {})
    rev = old.get('rev', 0)
    require(type(e.get('rev')) is int and e['rev'] == rev, '记录已变化，请重新读取')
    state = old.get('state')
    if origin:
        require(who == LEAD and origin in OWNERS and action in ('制作', '送审', '确认') and
                (not old or (state == '待确认' and old['owner'] == origin and
                             old['history'][0]['by'] == LEAD and action == '确认')), '只允许首次登记已核对的历史记录')
    owner = old.get('owner', origin or who)
    require(owner in OWNERS, '请在来源窗口建项')
    title = old.get('title') or field(e, 'title')
    base = dict(id=key, title=title, owner=owner)
    t = dict(view(old) or base)
    source = who == owner or bool(origin)
    require(who == DEV or source or action in REPLIES, '只能操作本方交付')
    if action == '定版分发':
        dispatch(t, e, old, who)
    elif action in REPLIES:
        reply(db, t, e, who)
    elif action == '制作':
        require(source and not old, '仅来源方可新建')
        t.update(state='制作中')
        if 'turn' in e:
            t['source_turn'] = turn(e)
    elif action == '送审':
        require(source and state in (None, '制作中', '待确认', '退回修改', '已确认', '已撤回', '验证已记录'),
                '请先撤回尚未接入的旧稿，已接入的改版另建编号')
        t = dict(base, state='待确认', draft=files(e, owner), draft_turn=turn(e))
    elif action == '确认':
        require('routes' not in t or e.get('scope') == '正式接入', '改变定版范围须先撤回或换稿')
        require(source and state in ('待确认', '已确认') and
                e.get('scope') in ('方向', '隔离验证', '正式接入'), '确认须注明方向、隔离验证或正式接入')
        change = drift(t, ('draft',))
        require(not change, change)
        t.update(state='已确认', scope=e['scope'], approval={'turn': fresh_turn(e, old), 'note': note})
    elif action == '撤回':
        require(source and state in ('制作中', '待确认', '已确认', '待接入', '退回修改'),
                '只可撤回本方未接入的记录')
        t = dict(base, state='已撤回')
    elif action == '验证完成':
        require(source and state == '已确认' and t['scope'] == '隔离验证',
                '仅限原窗口提交隔离试验结果')
        change = drift(t, ('draft',))
        require(not change, change)
        t.update(state='验证已记录', evidence=files(e), result=field(e, 'result'))
        require(t['result'] in ('通过', '未通过', '受阻'), '请写明试验结果')
    elif action == '交付':
        require(source and state in ('已确认', '退回修改') and t.get('scope') == '正式接入',
                '正式接入需要明确授权，方向、讨论或试验不能转正')
        change = drift(t, ('draft',))
        require(not change, change)
        package = files(e, owner)
        require(any(p.endswith('.md') for p in package), '需有接入说明或策划规则稿')
        if owner != 'Y3-策划':
            require(any(p not in t['draft'] and not p.endswith('.md') for p in package),
                    '请补齐实际可接入资源，不能只交效果图和说明')
        t = {k: t[k] for k in (*base, 'draft', 'draft_turn', 'scope', 'approval', 'routes', 'plan_version') if k in t}
        t.update(state='待接入', package=package, tests=questions(e), handoff=note)
    else:
        require(who == DEV and (state in ('待接入', '已接入') or
                (state == '已验收' and action in ('复查', '退回'))), '需要开发在对应接手阶段处理')
        v = version(e.get('version'))
        require(any(s['version'] == v and s['stage'] == '开工' for s in db['scans']),
                '请先做本版开工检查')
        if action in ('领取', '接入', '延期') or (state == '待接入' and action == '退回'):
            require(v == active_version(db), '不能使用上一版的开工记录处理新交付')
        if t.get('decision') == '领取' or state in ('已接入', '已验收'):
            require(t.get('version') == v, '请核对领取或接入的版本')
        if state == '已验收':
            if 'turn' in e:
                t['reopen_turn'] = fresh_turn(e, old)
            else:
                require(feedback_issue(t), '复查已通过项需有改判记录或新的用户反馈')
            if 'seq' in t['evidence']:
                t['prior_seq'] = t['evidence']['seq']
            t.pop('evidence')
        if action == '退回':
            t.update(state='退回修改', version=v, decision=action)
        elif action == '复查':
            require(state == '已验收', '仅对已验收项目重开复查')
            t.update(state='已接入', decision='接入')
        elif action == '延期':
            target = version(e.get('target'))
            require(state == '待接入' and tuple(map(int, target.split('.'))) > tuple(map(int, v.split('.'))),
                    '请给出比当前版晚的预计接入版本')
            t.pop('build', None)
            t.update(version=v, target=target, decision=action)
        elif action == '领取':
            require(state == '待接入' and t.get('decision') != '领取', '该项已领取')
            change = drift(t)
            require(not change, change)
            questions({'tests': f7(db, v) + t['tests']})
            t.pop('target', None)
            t.update(decision=action, version=v)
        elif action == '接入':
            require((state == '待接入' and t.get('decision') == '领取') or state == '已接入',
                    '先领取对应版本')
            change = drift(t)
            require(not change, change)
            tests = f7(db, v)
            build, keys = inspect_build(e, tests)
            for other in db['items'].values():
                if other.get('version') != v or other['id'] == key:
                    continue
                if other['state'] == '已验收':
                    require(other['build'] == build, '已有验收结果，请另开版本')
                if other['state'] == '已接入':
                    require(other['build'].keys() == build.keys(), '同一版必须使用同一份合并题表和读取端')
            excluded = {row[0] for prior in db['items'].values() for event in prior['history']
                        if event.get('version') == v and event.get('decision') == '领取'
                        for row in event['tests']} - {row[0] for row in tests}
            require(not excluded.intersection(keys), '请从题表中移除已撤回、退回或延期的题目')
            t.update(state='已接入', build=build, keys=keys, decision=action, build_rev=rev + 1,
                     packed_tests=tests)
        elif action == '验收':
            require(state == '已接入', '先完成实际接入')
            last = next(s for s in reversed(db['scans']) if s['version'] == v)
            require(last['stage'] == '打包前' and t['build_rev'] <= last['seen'].get(key, 0) <= rev
                    and not last.get('unresolved'), '须有最后一次有效的本版打包前回执')
            if v == active_version(db):
                require(last.get('manifest') == manifest(db, v) and not build_issues(db, v),
                        '该版交付或题表已经变化，需重查打包前')
            require(all(digest(asset(k)) == h for k, h in t['build'].items()), '接入版本已变，请复核')
            if 'turn' in e:
                evidence = {'player_turn': fresh_turn(e, old)}
                require(evidence['player_turn'] not in (t['draft_turn'], t['approval']['turn']),
                        '选稿或授权不能当试玩验收')
            else:
                evidence = verify_feedback(e, t)
                require(evidence['seq'] > t.get('prior_seq', 0), '改判后需新一轮玩家反馈')
            t.update(state='已验收', evidence=evidence, decision=action)
        else:
            raise ValueError('未知动作 ' + action)
    t.update(rev=rev + 1, note=old['note'] if action in REPLIES else note)
    entry = dict(by=who, at=now(), action=action, **view(t))
    t['history'] = old.get('history', []) + [entry]
    db['items'][key] = t
    return t


def verify_feedback(e, t):
    """按现有双槽格式只读取玩家数据。有损坏、争议或题目未全通过时保留待验。"""
    folder = field(e, 'script')
    code = t['version'].replace('.', '')
    require(folder.startswith('outputs/') and folder.endswith('/script'), '请用实际试玩副本的 script 目录')
    actual = asset(folder + '/checklist.lua')
    lua_hash = next(h for p, h in t['build'].items() if p.endswith('.lua'))
    require(digest(actual) == lua_hash, '实际试玩副本的题表与交付记录不一致')
    slots = {}
    for index in (1, 2):
        name = f'{folder}/abyss_checklist_{code}_{index}.txt'
        if not (ROOT / name).exists():
            continue
        path = asset(name)
        require(path.stat().st_size <= 1024 * (len(t['keys']) + 1), '反馈文件过大')
        lines = path.read_bytes().decode('ascii').split('\n')
        head = re.fullmatch(rf'ABYSS{code} ([1-9][0-9]{{0,8}}) ([012]+)', lines[0])
        require(head and len(head[2]) == len(t['keys']) and len(lines) == len(t['keys']) + 3
                and lines[-2:] == ['END ' + head[1], ''], '反馈版本、行数或结束标记错误')
        for i, k in enumerate(t['keys'], 1):
            prefix = f'{i} {k} '
            detail = lines[i][len(prefix):]
            require(lines[i].startswith(prefix) and
                    (detail == '-' if head[2][i-1] != '2' else
                     bool(re.fullmatch(r'[ -~]{1,800}', detail) and detail.strip() not in ('', '-'))),
                    '反馈题目或诊断数据错误')
        seq = int(head[1])
        fingerprint = digest(path)
        require(seq not in slots or fingerprint == slots[seq][0], '两份同序号反馈冲突')
        slots[seq] = (fingerprint, head[2], name)
    require(slots, '没有本版试玩记录')
    seq = max(slots)
    fingerprint, flags, name = slots[seq]
    require(all(flags[t['keys'].index(row[0])] == '1' for row in t['tests']),
            '本项仍有未通过或待测题目')
    return dict(file=name, sha256=fingerprint, seq=seq)


def feedback_issue(t):
    """只检查当初由 F7 验收的真实副本，按最新玩家选择决定是否要复核。"""
    if t['state'] != '已验收' or 'file' not in t.get('evidence', {}):
        return ''
    original = t['evidence']
    try:
        result = verify_feedback({'script': original['file'].rsplit('/', 1)[0]}, t)
        if result['seq'] < original['seq'] or (result['seq'] == original['seq'] and
                                               result['sha256'] != original['sha256']):
            return '原验收记录回退或冲突'
    except (ValueError, OSError) as exc:
        return str(exc)
    return ''


def evidence_issue(t):
    if t['state'] == '验证已记录':
        for name, expected in t['evidence'].items():
            try:
                if digest(asset(name)) != expected:
                    return '验证文件已变更 ' + name
            except (ValueError, OSError):
                return '缺少验证文件 ' + name
    return feedback_issue(t)


def visible(t):
    warning = evidence_issue(t)
    if not warning and t['state'] in ('待确认', '已确认', '待接入'):
        warning = drift(t)
    return dict(view(t), warning=warning, **({'state': '待复查'} if warning else {}))


def f7(db, v):
    version(v)
    tests = []
    for t in db['items'].values():
        if t.get('version') == v and t.get('decision') in ('领取', '接入', '验收'):
            tests.extend(t['tests'])
    if tests:
        questions({'tests': tests})
    return tests


def merge_f7(v, base, db=None):
    """供新版本构建入口调用。合并同版接入条件，禁止同键异题。"""
    tests = f7(load_db() if db is None else db, v)
    rows = [list(row) for row in base]
    if rows:
        questions({'tests': rows})
    for test in tests:
        if test not in rows:
            rows.append(test)
    return questions({'tests': rows}) if rows else []


def scan(db, stage, v, who):
    version(v)
    require(who == DEV and stage in STAGES, '仅开发登记检查节点')
    current = active_version(db)
    require(stage == '开工' or current == v, '请先查该版本开工，旧版仅回填反馈')
    if current and current != v:
        require(tuple(map(int, v.split('.'))) > tuple(map(int, current.split('.'))),
                '不能以旧版开工重新领取交付')
        require(not any(t.get('decision') == '领取' for t in db['items'].values()),
                '上版仍有已领取的事项，请先接入、延期或退回')
    old = [s['stage'] for s in db['scans'] if s['version'] == v]
    require(stage != '打包前' or '功能完成' in old, '请先查功能完成')
    s = dict(at=now(), by=who, stage=stage, version=v, seen=snapshot(db, v))
    if stage == '打包前':
        s['manifest'] = manifest(db, v)
        s['unresolved'] = unresolved(db, v)
    db['scans'].append(s)
    return s


def unresolved(db, v):
    return [k + ' 仍需接入、退回或说明延期' for k, t in db['items'].items()
            if t['state'] == '待接入' and (t.get('decision') != '延期' or t.get('version') != v)
            ] + build_issues(db, v)


def review(db, v):
    version(v)
    checks = [s for s in db['scans'] if s['version'] == v]
    pending = ['缺少' + name + '检查' for name in STAGES if name not in {r['stage'] for r in checks}]
    last = checks[-1] if checks else {}
    current = v == active_version(db)
    if last.get('stage') != '打包前' or (current and last.get('manifest') != manifest(db, v)):
        pending.append('请按最新交付重查打包前')
    if current:
        pending.extend(unresolved(db, v))
    else:
        pending.extend(last.get('unresolved', []))
    entries = []
    for key, record in db['items'].items():
        if record.get('version') == v or (current and record['state'] == '待接入'):
            item = visible(record)
            if item['warning']:
                pending.append(key + ' 待复查，' + item['warning'])
        elif not current and key in last.get('manifest', {}):
            item = record['history'][last['seen'][key] - 1]
        else:
            continue
        entries.append({k: item.get(k) for k in ('id', 'rev', 'state', 'decision', 'version', 'target', 'note')})
    return {'version': v, 'checks': checks, 'pending': pending, 'items': entries}


def clean(s):
    return re.sub(r'([\\`*_{}\[\]<>()|!])', r'\\\1', s)


def link(path):
    url = re.sub(r'[^a-zA-Z0-9_\u4e00-\u9fff/.-]', lambda m: quote(m[0], safe=''), path[8:])
    return '[' + clean(Path(path).name) + '](../' + url + ')'


def request_lines(db):
    rows = inbox(db, LEAD)
    if not rows:
        return []
    lines = ['## 策划版本需求', '', '按本岗查收。仅限已确认范围，素材采用另看交付，暂停项仍暂停。', '']
    for r in rows:
        recipient = display_role(r['to'])
        role = PLAN if r['state'] in ('待澄清', '待复查') else recipient
        prefix = '' if r['state'] in ('无需', '后置', '已交回', '已撤回', '已换稿') else '，待' + role + '处理'
        lines += [f"- **{recipient} · {r['state']}{prefix}**　策划 {r['plan_version']}　"
                  f"{r['scope']}　{r['priority']}　`{r['id']}`　{clean(r['note'])}"]
        if r['warning']:
            lines += ['  - 停止使用，' + clean(r['warning'])]
            continue
        if r['files']:
            lines += ['  - ' + '　·　'.join(link(p) for p in r['files'])]
        for field_name, label in [('receipt', '回执'), ('answer', '策划答复')]:
            record = r[field_name]
            if record:
                lines += ['  - ' + label + '　' + '　'.join(clean(record[k]) for k in
                          ('at', 'result', 'note', 'output', 'version') if k in record)]
    return lines + ['']


def board(db):
    items = list(db['items'].values())
    ready = sum(t['state'] == '待接入' and not t.get('decision') for t in items)
    claimed = sum(t.get('decision') == '领取' for t in items)
    integrated = sum(t['state'] == '已接入' for t in items)
    current = active_version(db)
    heading = ('开发版 ' + current + '　·　' if current else '') + f'{ready} 项待领取　·　{claimed} 项已领取　·　{integrated} 项待试玩'
    lines = ['# 来自深渊 · 交付看板', '',
             f'**{heading}**', '',
             '[当前试玩版](../来自深渊-版本清单.md)　·　[找哪个窗口](会话分工.md)　·　[如何交接](交付流程.md)', '',
             '在原窗口决定采用范围，发布后按 F7 试玩。这里随会话登记更新。', '']
    lines.extend(request_lines(db))
    for t in items:
        owner = display_role(t['owner'])
        st = t['state']
        issue = evidence_issue(t)
        decision = t.get('decision', '')
        if st == '待接入' and decision:
            st = '已领取，待接入' if decision == '领取' else '延期至 ' + t['target']
        if 'scope' in t and t['scope'] != '正式接入':
            st += ' · 仅' + t['scope']
        if 'result' in t:
            st += ' · ' + t['result']
        if issue:
            st = '待复查'
        next_role = {'待接入': DEV, '已接入': '玩家试玩，开发回读', '已验收': '已完成',
                     '待确认': '在 ' + owner + ' 决定', '已撤回': '结束',
                     '验证已记录': '仅留验证结论'}.get(t['state'], owner)
        if issue:
            next_role = DEV if t['state'] == '已验收' else owner
        ver = ' · ' + t['version'] if t.get('version') else ''
        lines.extend([f"## {clean(t['title'])}　·　{st}", '',
                      f"**{next_role}**{ver}　{clean(issue or t['note'])}", ''])
        if t['state'] == '验证已记录':
            evidence = [link(p) for p in t['evidence'] if p.startswith('outputs/')]
            if evidence:
                lines.extend(['**验证证据**　' + '　·　'.join(evidence), ''])
        materials = list(t.get('draft', {}))
        package = [p for p in t.get('package', {}) if p not in materials]
        if len(package) > 6:
            # 保留完整材料摘要在机器记录中。看板只展开交接说明与合成预览。
            docs = [p for p in package if p.lower().endswith(('.md', '.zip'))]
            previews = [p for p in package if '合成自检' in p or '预览' in p]
            package = list(dict.fromkeys([*docs, *previews]))[:5]
        materials.extend(package)
        if materials:
            lines.extend(['　·　'.join(link(p) for p in materials), ''])
        if t.get('tests') and t['state'] in ('待接入', '已接入', '已验收'):
            lines.extend([f'- {clean(op)} → {clean(exp)}' for _, op, exp in t['tests']] + [''])
        lines.extend([f"{owner}　·　`{t['id']}`　·　{t['history'][-1]['at'][:16].replace('T',' ')}", ''])
    lines += ['## 开发检查', '']
    if not db['scans']:
        lines += ['启用交接后还没有新版本检查回执。已有试玩版维持原记录。', '']
    else:
        last = db['scans'][-1]
        stages = [s['stage'] for s in db['scans'] if s['version'] == last['version']]
        receipt = '　·　'.join(name + (' ✓' if name in stages else ' 待查') for name in STAGES)
        lines += [last['version'] + '　·　' + receipt + '　·　' + last['at'][:16].replace('T', ' '), '']
        if last.get('unresolved'):
            lines += [clean(reason) for reason in last['unresolved']] + ['']
    return '\n'.join(lines)


def paths():
    return ROOT / 'work/handoffs/queue.json', ROOT / 'outputs/项目协作/交付看板.md'


def load_db():
    return read(paths()[0])


def atomic(path, text):
    path.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent, delete=False) as tmp:
        tmp.write(text)
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


@contextmanager
def queue_lock():
    """Windows 对首字节加锁，异常退出时系统释放。记录为准，看板可重建。"""
    store, page = paths()
    store.parent.mkdir(exist_ok=True, parents=True)
    with store.with_suffix('.lock').open('a+b') as lock:
        if os.name == 'nt':
            import msvcrt
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_LOCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX)
        yield


@contextmanager
def edit(initial=False):
    store, page = paths()
    with queue_lock():
        if initial:
            require(not store.exists() and not page.exists(), '已有记录，不可覆盖初始化')
            db = {'items': {}, 'scans': []}
        else:
            db = load_db()
        yield db
        body = board(db)
        if initial or db != read(store):
            atomic(store, json.dumps(db, indent=2, ensure_ascii=False) + '\n')
        atomic(page, body)
        # 队列已提交。索引异常不可重试原写入，以免重复回执。
        archive = ROOT / '管理' / '归档.py'
        if archive.is_file():
            import runpy
            sys.path.insert(0, str(archive.parent))
            try:
                runpy.run_path(str(archive))['build']()
            except Exception as exc:
                print('队列已保存，成果索引待重建：', exc, file=sys.stderr)
            finally:
                sys.path.pop(0)


def check(db):
    errors = []
    for key, t in db['items'].items():
        history = t['history']
        require(t['owner'] in OWNERS and key == t['id'] and len(history) == t['rev']
                and [e['rev'] for e in history] == list(range(1, t['rev'] + 1))
                and {k: v for k, v in history[-1].items() if k not in ('at', 'by', 'action')} == view(t),
                '记录与历史不一致 ' + key)
        if reason := visible(t)['warning']:
            errors.append(key + ' ' + reason)
    errors.extend(f"{r['id']} {display_role(r['to'])} {r['warning']}"
                  for r in inbox(db, LEAD) if r['state'] == '待复查')
    page = paths()[1]
    if not page.exists() or page.read_text(encoding='utf-8-sig') != board(db):
        errors.append('看板与记录不一致，请从队列重建')
    return errors


def display_result(value):
    """只将命令输出中的岗位字段换成显示名，保留原话、文件路径和账本。"""
    if isinstance(value, list):
        return [display_result(row) for row in value]
    if not isinstance(value, dict):
        return value
    row = dict(value)
    for key in ('by', 'owner', 'to'):
        if key in row:
            row[key] = display_role(row[key])
    if 'routes' in row:
        row['routes'] = {display_role(name): data for name, data in row['routes'].items()}
    for key in ('history', 'items', 'inbox', 'checks'):
        if key in row:
            row[key] = display_result(row[key])
    return row


def main():
    p = argparse.ArgumentParser(description=__doc__)
    subs = p.add_subparsers(dest='cmd', required=True)
    for name in ('list', 'inbox', 'check', 'refresh'):
        subs.add_parser(name)
    for name, arg in [('show', 'id'), ('apply', 'file'), ('f7', 'version'), ('review', 'version')]:
        subs.add_parser(name).add_argument(arg)
    s = subs.add_parser('scan')
    s.add_argument('stage', choices=STAGES)
    s.add_argument('version')
    a = p.parse_args()
    who = current()
    if a.cmd in ('apply', 'scan', 'refresh'):
        require(who is not None, '未登记的会话只能读取，请核对会话身份')
        with edit() as db:
            require(current() == who, '等待期间岗位已交接，停止写入')
            if a.cmd == 'apply':
                event = read(Path(a.file))
                result = view(transition(db, event, who))
                if field(event, 'action') in REPLIES:
                    recipient = role_key(field(event, 'to')) if 'to' in event else who
                    result = next(r for r in reversed(inbox(db, who))
                                  if r['id'] == result['id'] and r['to'] == recipient)
                elif who == DEV:
                    result.pop('routes', None)
            elif a.cmd == 'scan':
                result = scan(db, a.stage, a.version, who)
                result = {**result, 'items': [visible(db['items'][k]) for k in result['seen']]}
                for item in result['items']:
                    item.pop('routes', None)
                if requests := inbox(db, who):
                    result['inbox'] = requests
            else:
                result = '已按当前记录重建看板'
    else:
        db = load_db()
        if a.cmd == 'show':
            result = db['items'][a.id]
        elif a.cmd == 'inbox':
            result = inbox(db, who)
        elif a.cmd == 'list':
            result = [visible(t)
                      for t in db['items'].values() if who in (None, LEAD, t['owner']) or
                      (who == DEV and t['id'] in snapshot(db))]
            for item in result:
                item.pop('routes', None)
            result.extend(inbox(db, who))
        elif a.cmd == 'f7':
            result = f7(db, a.version)
        elif a.cmd == 'review':
            result = review(db, a.version)
        else:
            result = {'count': len(db['items']), 'errors': check(db)}
    print(json.dumps(display_result(result), ensure_ascii=False, indent=2))
    return int((a.cmd == 'check' and bool(result['errors'])) or
               (a.cmd == 'review' and bool(result['pending'])))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    try:
        sys.exit(main())
    except (ValueError, OSError, KeyError, SyntaxError, TypeError) as exc:
        print('交接检查未通过，' + str(exc), file=sys.stderr)
        sys.exit(1)
