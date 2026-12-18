"""把一次读取的策划分发、交付和发布记录整理为版本视图，不读写文件。"""
import re


_NAMES = ('策划', '美术', '角色与模型', '开发', '试玩')
_IN_GAME = ('已接入', '已验收')
_STOP = ('已换稿', '已撤回', '待复查')
_SCOPES = {'版本范围': '仅确认范围', '正式接入': '已授权接入'}
_VERSION = re.compile(r'(?<![A-Za-z0-9])V([0-9]+(?:\.[0-9]+)*)(?![A-Za-z0-9]|\.[0-9])', re.I)


def _role(value):
    name = (value or '').removeprefix('Y3-')
    return '角色与模型' if name == '模型哥' else name


def _row(name, status, brief='', detail='', tone='gray'):
    return dict(name=name, status=status, brief=brief, detail=detail, tone=tone)


def _title(title, plan):
    return re.sub('^' + re.escape(plan) + r'(?=$|[\s·:：-])[\s·:：-]*', '', title, flags=re.I)


def _goal(note):
    # 只摘录确认原话里的目标。换稿后不能用旧版说明或聊天快照补齐。
    for sentence in re.split('[。！？]', note):
        if sentence == '定单人短局、手采与自动采集、四种建筑和巨蝎生存':
            return '单人短局，手动或自动采木，建四种建筑抵挡巨蝎。'
        match = re.match(r'^(?:本版目标|本轮目标|目标是|要验证)[是为：:\s]*(.+)', sentence.strip())
        if match:
            return match[1] + '。'
    return ''


def _issue(current, requests, error):
    if error:
        return '策划分发读取失败，' + str(error)
    if not current:
        if not requests:
            return ''
        reason = next((r.get('warning') or r.get('state') for r in reversed(requests)
                       if r.get('warning') or r.get('state') in _STOP), '未识别当前版本')
        return '请核对策划分发，' + reason
    first = current[0]
    if len({_role(r.get('to')) for r in current}) != len(current):
        return '策划分发存在重复岗位'
    if (not re.fullmatch(r'[0-9]+(?:\.[0-9]+)*', first.get('plan_version') or '')
            or first.get('scope') not in _SCOPES):
        return '请核对策划版本和确认范围'
    for r in current:
        if r.get('warning') or r.get('state') in _STOP:
            return '策划分发需复核，' + (r.get('warning') or r['state'])
        if any(r.get(k) != first.get(k) for k in ('id', 'rev', 'plan_version', 'scope')):
            return '策划分发的版本、稿次或授权不一致'
    if any(r.get('id') == first.get('id') and (
            (r.get('rev') or 0) > (first.get('rev') or 0) or
            (r.get('rev') == first.get('rev') and (r.get('warning') or r.get('state') in _STOP)))
           for r in requests):
        return '策划分发已变化，请刷新后核对'
    return ''


def _belongs(ticket, version, outputs):
    # 回执是明确关联。另行送审的稿件按标题或稿件目录中的完整版本号归类。
    # v 是开发包编号，不能参加这个判断。标题、路径冲突的稿件留在其他待审项。
    tags = set(_VERSION.findall(ticket.get('title', '')))
    if ticket.get('plan_version'):
        tags.add(ticket['plan_version'].lstrip('vV'))
    for path in (ticket.get('draft') or ticket.get('artifacts') or {}):
        parts=path.replace(chr(92),'/').split('/')
        parts[-1]=parts[-1].rsplit('.',1)[0]
        for segment in parts:
            tags.update(_VERSION.findall(segment))
    if tags:
        return tags == {version}
    return (ticket.get('id'), _role(ticket.get('owner'))) in outputs


def _delivery(r, name, reviews, output, plan, limited):
    state = r.get('state') or '待复查'
    priority = r.get('priority', '')
    receipt = r.get('receipt') or {}
    answer = r.get('answer') or {}
    note = r.get('note', '')
    detail = [state + (' · ' + priority if priority else ''), note]
    if receipt.get('note'):
        detail.append('回执　' + receipt['note'])
    if answer.get('note'):
        detail.append('答复　' + answer['note'])
    if output:
        detail.append('交回　' + output['title'] + ' · ' + output['state'])
    if reviews:
        detail.extend(t['title'] + ' · 待确认' for t in reviews if t is not output)
    brief = (receipt.get('note') if state == receipt.get('result') else '') or answer.get('note') or note
    brief = brief.split('。')[0]
    tone = {'已接手': 'blue', '已交回': 'blue', '待澄清': 'amber',
            '暂缓': 'amber', '暂停': 'amber', '待复查': 'red'}.get(state, 'gray')
    if state == '已交回' and name != '开发':
        if receipt.get('output') and not output:
            state, tone, brief = '待复查', 'red', '请核对交回稿的版本和归属'
        elif reviews:
            state, tone = '已送审', 'amber'
            brief = '、'.join(_title(t['title'], plan) for t in reviews)
        elif output:
            status, scope = output['state'], output.get('scope')
            if status.startswith('独立副本') or scope == '隔离验证':
                state, brief = '隔离样品', status + '，未正式接入'
            elif status == '已确认' and scope == '方向':
                state, brief = '方向已确认', '仅确认方向'
            else:
                state, brief = status, _title(output['title'], plan)
                if status == '已验收':
                    tone = 'green'
    if priority == '可占位':
        brief = re.sub('^先对照(.+)在游戏视距下的', r'核对\1的', brief)
        brief = '可占位 · ' + brief
    if name == '开发' and limited:
        detail.append('仅确认范围，未授权开发、替换或发布。')
        if state == '待接手' and note.startswith('只核对'):
            brief = '只核对 · 未授权开发'
        elif state not in ('后置', '无需'):
            brief = '未授权开发 · ' + brief
    return _row(name, state, brief, '\n'.join(filter(None, detail)), tone)


def build(s, current, requests, error):
    """current 为本次选中的分发稿，requests 含已停用的历史稿。"""
    tickets = s.get('receipts') or []
    by_id = {t['id']: t for t in tickets if t.get('id')}
    demo = (s.get('release') or {}).get('v')
    pending = sorted((t for t in tickets if t.get('state') == '待确认'),
                     key=lambda t: t.get('at', ''), reverse=True)
    integrated = [t['title'] for t in tickets if demo and t.get('v') == demo
                  and t.get('state') in _IN_GAME]
    alert = _issue(current, requests, error)
    if alert or not current:
        stage = '待复查' if alert else '暂无分发'
        roles = [_row(name, stage, detail=alert, tone='red' if alert else 'gray') for name in _NAMES]
        return dict(plan='', title='', scope='', summary='', roles=roles, reviews=[], other=pending,
                    integrated=integrated, missing=[], stage=stage, alert=alert)

    first = current[0]
    version = first['plan_version']
    plan = 'V' + version
    title = _title(first.get('title', ''), plan)
    limited = first['scope'] == '版本范围'
    scope = _SCOPES[first['scope']]
    note = (first.get('approval') or {}).get('note', '')
    summary = _goal(note)
    routes = {_role(r.get('to')): r for r in current}
    outputs = {(r['receipt']['output'], name) for name, r in routes.items()
               if r.get('state') == '已交回' and (r.get('receipt') or {}).get('output')}
    # 同一策划版本换稿后，旧回执指向的稿件不能自动沿用到新一稿。
    # 开发回执允许引用已接入的美术票，因此按票号排除旧关联。
    retired = {r['receipt']['output'] for r in requests
               if r.get('state') in _STOP and (r.get('receipt') or {}).get('output')} - {key for key,_ in outputs}
    # 同一个筛选结果同时用于详情、待审区及三阶段画面。
    eligible = [t for t in tickets if t.get('id') not in retired
                and _belongs(t, version, outputs)]
    reviews, other = [], []
    for t in pending:
        (reviews if t in eligible else other).append(t)

    roles = [_row('策划', scope, '已分发' if len(routes) == 3 else '核对分发记录', note, 'green')]
    missing = []
    for name in _NAMES[1:4]:
        if name not in routes:
            alert = '策划分发缺少岗位记录'
            roles.append(_row(name, '待复查', '缺少分发记录', tone='red'))
            continue
        own = [t for t in reviews if _role(t.get('owner')) == name]
        r = routes[name]
        output = by_id.get((r.get('receipt') or {}).get('output')) if r.get('state') == '已交回' else None
        if output and name != '开发' and (_role(output.get('owner')) != name or
                output.get('state') in _STOP or not _belongs(output, version, outputs)):
            output = None
        row = _delivery(r, name, own, output, plan, limited)
        roles.append(row)
        if row['status'] == '待复查':
            alert = name + '交回记录需复查'
        label = '模型' if name == '角色与模型' else name
        if own:
            missing.append(f'{label}稿待审 {len(own)} 份')
        if row['status'] in ('待接手', '待澄清', '暂缓', '暂停', '已接手'):
            missing.append(label + ('未交回' if row['status'] == '已接手' else row['status']))

    # 只有策划原单和发布版的明确关联能证明本计划已接入。其他项目的 F7、
    # 素材试验、开发交回的技术验证或同名 Demo 都不构成本计划的试玩结论。
    ticket = by_id.get(first.get('id')) or {}
    state, v = ticket.get('state'), ticket.get('v')
    if limited:
        stage = '待看稿 · 未授权开发' if reviews else '已定范围 · 未授权开发'
        play = _row('试玩', '未交付', '尚未授权开发', '本计划只确认了范围，未安排试玩。')
    elif state in _IN_GAME and v and v == demo:
        passed = state == '已验收'
        stage = '已验收' if passed else '已接入 · 待试玩'
        play = _row('试玩', '已验收' if passed else '待试玩', 'Demo ' + v,
                    ticket.get('note', ''), 'green' if passed else 'amber')
    elif state in _IN_GAME:
        stage = '核对发布版本'
        play = _row('试玩', state, ('Demo ' + v if v else '版本待核对') + ' · 非当前发布',
                    ticket.get('note', ''), 'blue')
    else:
        stage = state if state and state != '已确认' else scope
        play = _row('试玩', '未交付', '未见本计划的接入记录', ticket.get('note', ''))
    if play['status'] == '未交付':
        missing.append('未交付试玩版')
    roles.append(play)
    return dict(plan=plan, title=title, scope=scope, summary=summary, roles=roles, reviews=reviews,
                eligible=eligible, revision=(first.get('id'), first.get('rev')),
                other=other, integrated=integrated, missing=missing, stage=stage, alert=alert)
