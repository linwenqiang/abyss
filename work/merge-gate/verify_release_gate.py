"""Offline Native integrity and registered nested worktree checks (Python 3.13)."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

XML = 'custom/CustomImportRepo.local/resource.repository'
MAP = 'maps/EntryMap/'
SCRIPT = MAP + 'script/'
RUNTIME = re.compile(re.escape(SCRIPT) + (
    r'(?:abyss_v04_camera_[1-9][0-9]*\.json|\.log/(?:abyss_exit|gctrace|lua_player[0-9]+_test_account[0-9]+)\.log)'
))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def signature(node):
    # Only indentation is insignificant. Preserve leaf values and repeated fields.
    text = node.text or ''
    if len(node) and not text.strip():
        text = ''
    tail = node.tail or ''
    children = tuple(signature(child) for child in node)
    if (node.tag in ('Item', 'Annotation', 'Anno') and not text
            and not any(child.tail and child.tail.strip() for child in node)):
        children = tuple(sorted(children))
    return node.tag, tuple(sorted(node.attrib.items())), text, tail if tail.strip() else '', children


def repository(path):
    root = ET.parse(path).getroot()
    require(root.tag == 'Repository' and len(root.findall('Items')) == 1, f'bad repository {path}')
    items = {}
    container = root.find('Items')
    for item in container:
        guid = item.findtext('GUID')
        require(item.tag == 'Item' and len(item.findall('GUID')) == 1 and guid and guid.strip()
                and guid not in items, f'invalid or duplicate GUID {guid!r} in {path}')
        items[guid] = signature(item)
    require(items, f'empty repository {path}')
    # Compare container metadata separately from the GUID-keyed contents.
    del container[:]
    if not (container.text or '').strip():
        container.text = None
    return signature(root), items


def compare_xml(original, candidate):
    before, a = repository(original)
    after, b = repository(candidate)
    changed = sorted(k for k in a.keys() & b.keys() if a[k] != b[k])
    if before != after or a != b:
        raise ValueError(f'XML mismatch missing={sorted(a.keys()-b.keys())} '
                         f'added={sorted(b.keys()-a.keys())} changed={changed} '
                         f'container_changed={before != after}')
    print(f'XML_SEMANTIC_EQUAL GUIDs={len(a)} missing=0 added=0 changed=0')


def plain(path):
    require(not path.is_symlink() and not path.is_junction(), f'link rejected {path}')


def inventory(root):
    plain(root)
    result = {}
    for path in root.rglob('*'):
        plain(path)
        if not path.is_dir():
            require(path.is_file(), f'not regular {path}')
            result[path.relative_to(root).as_posix()] = path
    return result


def unique(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), 'duplicate manifest key')
    return result


def verify(candidate, reference, original_xml=None):
    files = inventory(candidate)
    full = reference.is_dir()
    originals = inventory(reference) if full else {}
    manifest = originals['build.json'] if full else reference
    require(not full or original_xml is None, 'use --original-xml only with an index')
    require(sha(files['build.json']) == sha(manifest), 'build.json changed')
    meta = json.loads(manifest.read_bytes(), object_pairs_hook=unique)
    maps = [k for k in files if k.lower().endswith('.gmp')]
    require(len(maps) == 1 and maps[0].split('/')[1:3] == ['maps', 'EntryMap']
            and len(maps[0].split('/')) == 4, f'expected one EntryMap GMP, got {maps}')
    prefix = maps[0].split('/')[0] + '/'
    require(prefix.rstrip('/').endswith('_' + str(meta['release'])), 'release folder mismatch')
    expected = {maps[0]: meta['gmp']}
    for group in ('textures', 'monsters', 'source'):
        require(isinstance(meta[group], dict) and meta[group], f'empty {group}')
        for name, digest in meta[group].items():
            key = prefix + (SCRIPT if group == 'source' else '') + name
            require(key not in expected, f'duplicate path {key}')
            expected[key] = digest
    xml = prefix + XML
    indexed = expected.pop(xml)
    source = originals[xml] if full else original_xml
    if source is None:
        require(sha(files[xml]) == indexed, 'XML bytes changed, supply pinned --original-xml')
        source = files[xml]
    require(sha(source) == indexed, 'original XML does not match build.json')
    compare_xml(source, files[xml])
    for name, digest in expected.items():
        if full:
            require(sha(originals[name]) == digest, f'original SHA256 mismatch {name}')
        require(sha(files[name]) == digest, f'SHA256 mismatch {name}')
    print(f'GMP_SHA256 {meta["gmp"]} indexed_byte_equal={len(expected)}')
    for name in sorted(originals.keys() - expected.keys() - {xml}):
        require(sha(files[name]) == sha(originals[name]), f'SHA256 mismatch {name}')
    unknown = []
    for name in sorted(files.keys() - originals.keys() - expected.keys() - {xml, 'build.json'}):
        if name.startswith(prefix) and RUNTIME.fullmatch(name[len(prefix):]):
            print('RUNTIME', name)
        else:
            unknown.append(name)
    if full:
        require(not unknown, f'unexpected files {unknown}')
        print(f'FULL_PASS original_files={len(originals)}')
    else:
        print(f'INDEX_ONLY_PASS unindexed={len(unknown)} (use original Native directory for full check)')


def git(root, *args):
    return subprocess.check_output(['git', '--no-optional-locks', '-C', root, *args]).decode('utf8')


def git_path(root, *args):
    return Path(git(root, 'rev-parse', '--path-format=absolute', *args).rstrip('\r\n'))


def check_tree(root, apply=False):
    root = root.resolve()
    require(git_path(root, '--show-toplevel') == root, 'specify repository root')
    common = git_path(root, '--git-common-dir')
    records = git(root, 'worktree', 'list', '--porcelain', '-z').split('\0\0')
    require(Path(records[0].split('\0')[0].removeprefix('worktree ')) == root, 'specify main worktree')
    registered = {Path(row.split('\0')[0][9:]) for row in records if row.startswith('worktree ')}
    status = git(root, 'status', '--porcelain=v1', '-z', '-uall', '--no-renames')
    rules, dirty = [], []
    for row in filter(None, status.split('\0')):
        name = row[3:].rstrip('/')
        path = root / name
        if row.startswith('?? ') and path in registered and path.is_dir():
            for parent in [path, *path.parents]:
                if parent == root:
                    break
                plain(parent)
            require(git_path(path, '--show-toplevel') == path and
                    git_path(path, '--git-common-dir') == common, f'unverified {name}')
            require(not re.search(r'[\x00-\x1f*?\[\]\\]', name), f'unsafe exclude pattern {name!r}')
            rules.append('/' + name + '/')
            print('REGISTERED', rules[-1])
        else:
            dirty.append(row)
            print('DIRTY', row)
    if rules:
        target = common / 'info' / 'exclude'
        if apply:
            plain(target.parent)
            plain(target)
            old = target.read_bytes() if target.exists() else b''
            additions = [s.encode() for s in rules if s.encode() not in old.splitlines()]
            if additions:
                target.parent.mkdir(exist_ok=True)
                with target.open('ab') as stream:
                    stream.write((b'\n' if old and not old.endswith(b'\n') else b'') +
                                 b'\n'.join(additions) + b'\n')
            print('APPENDED', len(additions), target)
            return check_tree(root)
        quoted = str(root).replace("'", "''")
        print(f"python -B -X utf8 work/merge-gate/verify_release_gate.py --repo '{quoted}' --apply-exclude")
    require(not dirty, 'unrelated changes in production worktree')
    print(f'WORKTREE_PASS registered_untracked={len(rules)}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--candidate', type=Path)
    parser.add_argument('--reference', type=Path, help='trusted Native directory or build.json')
    parser.add_argument('--original-xml', type=Path)
    parser.add_argument('--repo', type=Path)
    parser.add_argument('--apply-exclude', action='store_true')
    args = parser.parse_args()
    if not (args.candidate or args.repo) or bool(args.candidate) != bool(args.reference) or (
            args.apply_exclude and not args.repo or args.original_xml and not args.candidate):
        parser.error('use --candidate and --reference [--original-xml], or --repo [--apply-exclude], or both')
    try:
        if args.candidate:
            verify(args.candidate, args.reference, args.original_xml)
        if args.repo:
            check_tree(args.repo, args.apply_exclude)
    except (ValueError, KeyError, TypeError, OSError, ET.ParseError, subprocess.CalledProcessError) as error:
        print('BLOCKED', error, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
