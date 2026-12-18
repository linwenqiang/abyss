"""用户明确任命后，由当前主会话接替。"""
import argparse
import os
import re
import sys
from uuid import UUID
import handoff as h

BOARD = 'Y3-项目看板'
RULES = h.ROOT / 'AGENTS.md'
DOCS = h.ROOT / 'outputs/项目协作'


def registry():
    roles = h.roles()
    text = RULES.read_text(encoding='utf-8-sig')
    match = re.findall(r'(?m)^\*\*画板维护\*\*.*?\x60([a-f0-9-]{36})\x60', text)
    h.require(len(match) == 1 and match[0] not in roles.values(), '看板登记异常')
    roles[BOARD] = match[0]
    return roles


def main():
    p = argparse.ArgumentParser()
    p.add_argument('action', choices=['查看', '接替', '核对'])
    p.add_argument('role', nargs='?')
    p.add_argument('--原会话')
    a = p.parse_args()
    me = os.environ.get('CODEX_THREAD_ID', '')
    h.require(str(UUID(me)) == me and UUID(me).int, '当前会话 ID 无效')
    target = h.role_key('Y3-' + a.role.removeprefix('Y3-')) if a.role else None
    roles = registry()
    current = next((r for r, tid in roles.items() if tid == me), None)
    if a.action == '查看' and not target:
        target = current
        if not target:
            print('未登记')
            return
    h.require(target in roles, '请指定登记表中的岗位')
    if a.action == '接替':
        with h.queue_lock():
            roles = registry()
            old = roles[target]
            if old != me:
                h.require(me not in roles.values(), '当前会话已负责其他岗位')
                h.require(old == a.原会话, '原会话已变化，停止接替并重新核对')
                before = RULES.read_bytes()
                h.require(before.count(old.encode()) == 1, '旧编号不唯一')
                after = before.replace(old.encode(), me.encode())
                h.require(RULES.read_bytes() == before, '入口已变更')
                h.atomic(RULES, after.decode('utf-8').replace('\r\n', '\n'))
                h.require(registry() == {**roles, target: me}, '登记复核失败')
                print('已接替', old, '→', me)
    roles = registry()
    if a.action != '查看':
        h.require(roles[target] == me, '本会话不是现任，停止岗位写入')
    print('当前会话', me, '｜', h.display_role(target), '现任', roles[target])
    print('本岗已登记' if roles[target] == me else '仅预览，未取得该岗位')
    index = h.ROOT / '管理/成果.json'
    if index.is_file():
        print(h.ROOT / 'README.md', index)
        for row in h.read(index):
            if row['category'].startswith('历史'):
                continue
            if target in (BOARD,h.LEAD) or row['category'] == h.display_role(target)[3:] or row['id'] in ('current','plan-v01-outpost'):
                print(row['id'], row['title'], row['design'], row['technical'], row['files'][0])
    for path in [DOCS / (target + '.md'), DOCS / '方法' / (target + '.md'),
                 h.ROOT / 'outputs/来自深渊-版本清单.md']:
        if path.is_file():
            print(path)
            if path.name == '来自深渊-版本清单.md':
                print(path.read_text(encoding='utf-8-sig').splitlines()[0])


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    try:
        main()
    except (ValueError, OSError) as exc:
        sys.exit('岗位检查未通过，' + str(exc))
