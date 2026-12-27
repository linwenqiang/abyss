"""Derive an immutable V0.4 trial or a private replay from Native-6612."""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import msgpack
import zstandard

W = Path(__file__).resolve().parent
V02 = W.parent / 'v02'
sys.path.insert(0, str(W.parent / 'demo0322/audit'))
import check
import slices_v4

BASE_GMP = 'f4dfbce016e12f09dc0b1494c80eeb24fb4e92c0cde442a1975a60b44682ea1e'
MAP = Path('maps/EntryMap')


def repack(root, original):
    # The unchanged packer reads a sibling stage and writes only its private copy.
    with tempfile.TemporaryDirectory(dir=root.parent) as tmp:
        folder = Path(tmp)
        base = folder / 'stage/AbyssV02_40' / MAP
        base.mkdir(parents=True)
        shutil.copyfile(original, base / original.name)
        shutil.copyfile(V02 / 'pack.cjs', folder / 'pack.cjs')
        target = folder / 'private/AbyssV02_40' / MAP
        target.mkdir(parents=True)
        shutil.copytree(root / MAP / 'script', target / 'script')
        subprocess.run(['node', str(folder / 'pack.cjs'), str(check.LIB),
                        'private/AbyssV02_40'], check=True)
        shutil.copyfile(target / original.name, root / MAP / original.name)


def check_sdk(sc):
    sdk = sc / 'y3'
    init = (sdk / 'init.lua').read_text(encoding='utf8')
    modules = {key: sdk.joinpath(*mod.split('.')).with_suffix('.lua')
               for key, mod in re.findall(r"y3\.(\w+)\s*=\s*require 'y3\.([^']+)'", init)}
    bodies = {key: path.read_text(encoding='utf8') for key, path in modules.items() if path.is_file()}
    bodies['GameAPI'] = '\n'.join(p.read_text(encoding='utf8') for p in (sdk / 'meta').glob('gameapi*.lua'))
    bodies['Unit'] = (sdk / 'meta/unit.lua').read_text(encoding='utf8')
    source = '\n'.join(p.read_text(encoding='utf8') for p in sc.glob('*.lua'))
    source = re.sub(r'--.*', '', source)
    if "require 'y3.develop.arg'" in source:
        assert 'GameAPI.lua_get_start_args()' in (sdk/'develop/arg.lua').read_text(encoding='utf8')
        source = source.replace("require 'y3.develop.arg'", '')
    refs = set(re.findall(r'y3\.(\w+)\.(\w+)', source))
    refs.update(('GameAPI', name) for name in re.findall(r'GameAPI\.(\w+)', source))
    for mod, name in refs:
        if mod not in ('config', 'const'):
            assert re.search(r'(?m)^function \w+\.' + name + r'\(', bodies[mod]), (mod, name)
    methods = set(re.findall(r':(\w+)\s*\(', source)) - {
        'format', 'gmatch', 'match', 'gsub', 'sub', 'find', 'read', 'close', 'write', 'event'}
    declared = set(re.findall(r'(?m)^function \w+:(\w+)\(', '\n'.join(bodies.values())))
    assert methods <= declared, methods - declared
    print('SDK references checked', len(refs), len(methods))


def verify(root, original):
    check_sdk(root / MAP / 'script')
    inv = check.inventory(root)
    gmp = (MAP / original.name).as_posix()
    old, before = check.parse(original.read_bytes())
    head, after = check.parse(inv[gmp])
    assert old == head and list(before) == list(after)
    assert [k for k in before if before[k] != after[k]] == [88, 116]
    assert before[88][::2] == after[88][::2]
    slices_v4.verify(root, original.parents[2], before[116], after[116])
    check.match_scripts(check.script_hashes(after[88][1]), inv)
    check.check_assets(inv)
    check.check_ground(after, {k[len(check.ENTRY):]: v for k, v in inv.items()
                               if k.startswith(check.ENTRY)})
    deps = json.loads(inv[check.ENTRY + 'cloudresdependence.json'])
    table = msgpack.unpackb(zstandard.ZstdDecompressor().decompress(after[116][1]),
                            strict_map_key=False)
    assert all(sorted(v[:-1]) == deps[k]['items'] for k, v in table.items())
    for mid in (134256050, 134243132):
        assert mid in deps['editor_model']['items']
        for kind in ('editormodel', 'model', 'resmodel'):
            assert inv[f'editor_table/{kind}/{mid}.json']
    return check.sha(inv[gmp])


def build(outputs, tag, scene=None):
    if not __debug__:
        raise RuntimeError('Build checks require Python assertions')
    assert tag.isascii() and tag.isdigit()
    base = outputs / 'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612'
    original, = (base / MAP).glob('*.gmp')
    assert check.sha(original.read_bytes()) == BASE_GMP
    files = {p.name: p.read_bytes() for p in (W / 'src').glob('*.lua')}
    for p in (W.parent / 'v03/src').glob('*.lua'):
        assert (base / MAP / 'script' / p.name).read_text(encoding='utf8') == p.read_text(encoding='utf8')
        assert p.name in files
    notes = files['release_notes.lua'].decode('utf8')
    assert 'V0.5 · Native-' + tag + "'" in notes, 'Update release notes for this build'
    for name, data in files.items():
        check.no_qa(name, data)
    root = W / ('private' if scene else 'stage') / ('AbyssV05_' + tag)
    assert not root.exists() and not any(p.is_symlink() or p.is_junction()
                                        for p in base.rglob('*'))
    shutil.copytree(base, root, ignore=shutil.ignore_patterns('.log', '*.log', 'abyss_*.*'))
    header = root / 'header.project'
    meta = json.loads(header.read_bytes())
    meta.update(project_name='AbyssV05', project_id=211563490203674704987853668231905189132)
    header.write_text(json.dumps(meta, ensure_ascii=False, indent=4), encoding='utf8')
    sc = root / MAP / 'script'
    (sc / '.log').mkdir()
    assert not list(sc.glob('*.lua')) or {p.name for p in sc.glob('*.lua')} <= files.keys()
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=W, text=True).strip()
    manifest = dict(commit=commit, source={k: check.sha(v) for k, v in files.items()}, baseline=BASE_GMP)
    if scene:
        from private_scene import instrument
        instrument(files, scene, manifest)
    for name, data in files.items():
        (sc / name).write_bytes(data)
    slices_v4.register(root, base)
    repack(root, original)
    slices_v4.pack(root / MAP)
    manifest['gmp'] = verify(root, original)
    (root.parent / (tag + '.json')).write_text(json.dumps(manifest, indent=2), encoding='utf8')
    print('PASS L0', root, manifest['gmp'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('tag')
    parser.add_argument('--outputs', type=Path, default=W.parents[1] / 'outputs')
    parser.add_argument('--scene', type=Path)
    args = parser.parse_args()
    build(args.outputs.resolve(), args.tag, args.scene)
