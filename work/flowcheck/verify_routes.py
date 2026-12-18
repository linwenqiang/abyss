"""只读核对当前协作入口、交付看板和已发布试玩入口。历史快照另留存。"""
import re
import sys
from pathlib import Path
from urllib.parse import unquote

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import handoff as h

root = h.ROOT
project = root / 'outputs/项目协作'
roles = h.roles()
rules = root / 'AGENTS.md'


def content(path):
    return path.read_text(encoding='utf-8-sig')


def check_entries():
    text = content(rules)
    take = 'python -B work/handoff.py inbox'
    assert take in text and '(outputs/项目协作/策划分发.md)' in text
    for role, identity in roles.items():
        path = project / (role + '.md')
        doc = content(path)
        assert identity in text and f'[{h.display_role(role)}](outputs/项目协作/{path.name})' in text, role
        assert f'(方法/{path.name})' in doc and '(策划分发.md)' in doc and take in doc, role
        if role != h.LEAD:
            assert '待澄清' in doc and '恢复' in doc, role
    dev = content(project / (h.DEV + '.md'))
    assert all(stage in dev for stage in h.STAGES) and 'F7' in dev
    assert '定版分发' in content(project / '交接操作.md')
    links = 0
    for path in (rules, *project.rglob('*.md')):
        body = content(path)
        assert '\ufffd' not in body, path
        for rel in re.findall(r'\]\(([^)\n]+)\)', body):
            if rel.startswith(('http://', 'https://', '#')):
                continue
            target = (path.parent / unquote(rel.split('#')[0])).resolve()
            assert target.is_relative_to(root) and target.is_file(), (path, rel)
            links += 1
    print('OK roles', len(roles), 'local links', links)


def check_release():
    # 发布以用户可以打开的当前版为准。开发可能同时已在下一版开工。
    listing = content(root / 'outputs/来自深渊-版本清单.md').splitlines()
    version = h.version(listing[0].split('Demo ')[-1].strip())
    first_links = re.findall(r'\]\(([^)\n]+)\)', next(row for row in listing if '开始试玩' in row))
    for name in first_links:
        assert (root / 'outputs' / unquote(name)).is_file(), name
    record = h.read(root / f'work/iterations/{version}.json')
    archive = root / 'outputs' / record['archive']
    assert h.digest(archive) == record['sha256'] and archive.name in first_links
    db = h.load_db()
    errors = h.check(db)
    assert not errors, errors
    incoming = h.inbox(db, h.LEAD)
    for role in h.RECIPIENTS:
        assert h.inbox(db, role) == [r for r in incoming if r['to'] == role]
    print('OK release', version, 'archive', archive.name, 'ledger', len(db['items']), 'routes', len(incoming))


if __name__ == '__main__':
    check_entries()
    check_release()
