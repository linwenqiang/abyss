"""Pinned runtime Y3 payload. Only the repository index is merged."""
import hashlib
import math
import subprocess
import json
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / 'outputs/V0.14/assets'
# The Lua table is the source of runtime and editor data. The accepted models
# remain an independent lower bound, even when a new type reuses an old pack.
def registry(script):
    lua = next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
    code = b"""
local kinds=dofile('bestiary.lua').kinds
for id,k in pairs(kinds) do
    assert(id==k.id and k.radius>0 and k.reach>=k.radius and k.fps>0 and k.peak>0)
    local clips=k.clips
    print(k.pack,k.model,('%.17g'):format(k.yaw),clips.walk,clips.idle,clips.attack,clips.death)
end
"""
    rows = subprocess.check_output([lua, '-'], input=code, cwd=script).decode('utf8')
    packages = {}
    for row in sorted(rows.splitlines()):
        folder, model, yaw, *clips = row.split('\t')
        assert Path(folder).name == folder and folder not in ('.','..')
        data = int(model), float(yaw), frozenset(clips)
        assert packages.setdefault(folder, data) == data
    assert len({v[0] for v in packages.values()}) == len(packages)
    assert {134255819,134249948,134266583,134270756} <= {v[0] for v in packages.values()}
    return packages


BOOK = registry(HERE/'src')
PACKS = {name: data[0] for name, data in BOOK.items()}
import field_assets
IDS = list(PACKS.values()) + list(field_assets.MODELS)
REPO = Path('custom/CustomImportRepo.local/resource.repository')


def entries(root):
    return ET.parse(root / REPO).findall('.//Item')


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def pinned_release():
    # The production root owns outputs. Nested worktrees share its pinned archive.
    folder = 'outputs/V0.17/Y3-Abyss-V017/Native-9704/AbyssV017_9704'
    local = HERE.parents[1] / folder
    return local if (local / REPO).is_file() else HERE.parents[2] / folder


def source_entries(origin, mid):
    if (origin / REPO).is_file():
        return entries(origin)
    # The 9704 release retains all nine GUID records per package in one index.
    release = pinned_release()
    assert digest(release / REPO) == 'bdb1f7238b65b4214ec09e6ea84d2dc4b7938b76efb1d1690ff2c42ab90aef02'
    return [e for e in entries(release) if e.findtext('Package') == f'custom_model/{mid}']


def restore_assets():
    # Fresh worktrees omit the large V0.14 payload. Only accept exact pinned bytes.
    release = pinned_release()
    for path, expected in json.loads((HERE/'monsters.json').read_bytes()).items():
        dest = ASSETS/path
        name = Path(*Path(path).parts[1:])
        if name == REPO or dest.exists():
            continue
        data = (release/name).read_bytes()
        if name.parent.as_posix() == 'editor_table/editormodel':
            data = json.dumps(dict(json.loads(data),yaw=0),indent=4,separators=(', ',': '),ensure_ascii=False).encode()
        assert hashlib.sha256(data).hexdigest() == expected, name
        dest.parent.mkdir(exist_ok=True,parents=True)
        dest.write_bytes(data)


def register(root):
    restore_assets()
    pinned = json.loads((HERE / 'monsters.json').read_bytes())
    result = {}
    repo = ET.parse(root / REPO)
    seen = {e.findtext('GUID') for e in entries(root)}
    for folder, mid in PACKS.items():
        origin = ASSETS / folder
        for path in sorted(origin.rglob('*')):
            if not path.is_file():
                continue
            name = path.relative_to(origin)
            sha = pinned.pop(path.relative_to(ASSETS).as_posix())
            assert digest(path) == sha, path
            if name == REPO:
                continue
            target = root / name
            assert not target.exists(), name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
            if name == Path(f'editor_table/editormodel/{mid}.json'):
                table = json.loads(target.read_bytes())
                assert table['yaw'] == 0
                # editormodel uses radians. Unit:set_facing uses Y3 degrees.
                table['yaw'] = BOOK[folder][1]
                target.write_text(json.dumps(table, indent=4), 'utf8')
                sha = digest(target)
            result[name.as_posix()] = sha
        group = source_entries(origin, mid)
        if not (origin / REPO).exists():
            pinned.pop(f'{folder}/{REPO.as_posix()}')
        assert len(group) == 9
        for item in group:
            guid = item.findtext('GUID')
            assert guid and guid not in seen and item.findtext('Package') == f'custom_model/{mid}'
            seen.add(guid)
            repo.find('Items').append(item)
    assert not pinned
    for p in field_assets.register(root,repo):
        result[p.relative_to(root).as_posix()]=digest(p)
    repo.write(root / REPO, encoding='utf-8', xml_declaration=True)
    path = root / 'maps/EntryMap/cloudresdependence.json'
    deps = json.loads(path.read_bytes())
    deps['editor_model']['items'] = sorted(deps['editor_model']['items'] + IDS)
    path.write_text(json.dumps(deps, ensure_ascii=False, indent=4), 'utf8')
    result[REPO.as_posix()] = digest(root / REPO)
    return result


def verify(root, base, assets):
    for name, sha in assets.items():
        assert digest(root / name) == sha, name
    items = {i.findtext('GUID'): ET.tostring(i).strip() for i in entries(root)}
    assert len(items) == len(entries(root))
    for group in [entries(base), *(source_entries(ASSETS/k, mid) for k, mid in PACKS.items())]:
        for e in group:
            assert items[e.findtext('GUID')] == ET.tostring(e).strip()
    field_assets.verify(root,entries(root))
    assert registry(root/'maps/EntryMap/script') == BOOK
    for mid in PACKS.values():
        model = json.loads((root / f'editor_table/model/{mid}.json').read_bytes())
        name = f'editor_table/editormodel/{mid}.json'
        folder = next(key for key, value in PACKS.items() if value == mid)
        expected = json.loads((ASSETS / folder / name).read_bytes())
        assert json.loads((root / name).read_bytes()) == dict(expected, yaw=-math.pi / 2)
        assert model['model_id'] == mid and set(model['anims']) == BOOK[folder][2]
    print('PASS',len(IDS),'models,',len(PACKS)*9+6*len(field_assets.MODELS),'GUIDs, original entries, clips, yaw and pinned payload')
