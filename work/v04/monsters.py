"""Pinned stage-one Y3 payload. Only the repository index is merged."""
import hashlib
import math
import json
import shutil
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / 'outputs/V0.10/assets'
IDS = [134255819, 134249948, 134266583, 134270756]
PACKS = dict(zip(('01_m1', '02_m2', '03_m3', '10_boss'), IDS))
REPO = Path('custom/CustomImportRepo.local/resource.repository')


def entries(root):
    return ET.parse(root / REPO).findall('.//Item')


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def register(root):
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
                table['yaw'] = -math.pi / 2
                target.write_text(json.dumps(table, indent=4), 'utf8')
                sha = digest(target)
            result[name.as_posix()] = sha
        group = entries(origin)
        assert len(group) == 9
        for item in group:
            guid = item.findtext('GUID')
            assert guid and guid not in seen and item.findtext('Package') == f'custom_model/{mid}'
            seen.add(guid)
            repo.find('Items').append(item)
    assert not pinned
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
    for source in [base, *(ASSETS / k for k in PACKS)]:
        for e in entries(source):
            assert items[e.findtext('GUID')] == ET.tostring(e).strip()
    for mid in IDS:
        model = json.loads((root / f'editor_table/model/{mid}.json').read_bytes())
        name = f'editor_table/editormodel/{mid}.json'
        folder = next(key for key, value in PACKS.items() if value == mid)
        expected = json.loads((ASSETS / folder / name).read_bytes())
        assert json.loads((root / name).read_bytes()) == dict(expected, yaw=-math.pi / 2)
        assert model['model_id'] == mid and set(model['anims']) == {'attack1_x','idle1','walk','die'}
        assert f'model={mid}' in (root / 'maps/EntryMap/script/tide.lua').read_text('utf8')
    print('PASS 4 models, 36 GUIDs, original repository entries and pinned payload')
