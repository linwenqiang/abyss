"""Build V0.1 isolated baseline work/v01_arch from Demo 03.3.2 clean ZIP.
Integrates Builder model 134255026 via repository-relative paths (no hardcoded drive letters).
Never modifies work/v012, work/sboxC3, work/builderGame, or outputs/ legacy packages.
"""
from pathlib import Path
import sys
import shutil
import subprocess
import json
import struct
import zipfile
import msgpack
import zstandard as zstd

BUILDER_MODEL_ID = 134255026
BUILDER_CUSTOM_PATHS = [
    'Char/134255026',
    'OriginalRes/model/建筑者验证样模03.package',
    'CustomImportRepo.local/Material/8f/{8f2a8a40-2556-44b0-bee3-d051dd8bbe56}',
    'CustomImportRepo.local/Mesh/ae/{ae8a0ce0-9b8b-4843-a8c6-144c568bcaa7}',
    'CustomImportRepo.local/Model/de/{de0e87ce-fb5e-4b3f-b71c-a84a07fe62eb}',
    'CustomImportRepo.local/Physics/13/{13cc9597-8d21-4d58-bb2c-f9842cf812bc}',
    'CustomImportRepo.local/Skeleton/cc/{ccf3f4b9-ddf6-44cd-829a-943a322576e1}',
    'CustomImportRepo.local/Texture/45/{4522b9c4-7cc8-4698-afd4-d60f4016d579}',
    'CustomImportRepo.local/Texture/f6/{f674547b-8724-4468-b36f-a7c2b7643c94}',
]
BUILDER_CUSTOM_FILES = [
    'CustomImportRepo.local/Mesh/8a/{8add41c4-12f3-418b-bfc9-057e693af983}/resource.meta',
    'CustomImportRepo.local/resource.repository',
    'folder_info/custom_icon_folder_info.py',
    'folder_info/custom_model_folder_info.py',
    'folder_info/custom_res_icon_folder_info.py',
    'folder_info/custom_res_model_folder_info.py',
]


def _patch_section_116(gmp_path: Path, cloud_path: Path, model_id: int) -> None:
    b = gmp_path.read_bytes()
    end = 48 + int.from_bytes(b[46:48], 'big') * 6
    pos = end
    found = None
    for index in range(48, end, 6):
        key, n = struct.unpack_from('>HI', b, index)
        stop = pos + (n & 0x7FFFFFFF)
        if key >= 200 and (n >> 31):
            stop += 4 + int.from_bytes(b[stop:stop + 4], 'big')
        if key == 116:
            pay = b[pos:stop]
            magic_idx = pay.index(bytes.fromhex('28b52ffd'))
            assert magic_idx == 0, f'unexpected section 116 header: {pay[:magic_idx].hex()}'
            raw = zstd.ZstdDecompressor().decompress(pay[magic_idx:], max_output_size=2_000_000)
            obj = msgpack.unpackb(raw, strict_map_key=False)
            found = (index, pos, stop, obj)
            break
        pos = stop
    assert found is not None, 'GMP section 116 not found'
    index, pos, stop, obj = found
    assert all(x[-1] == b'\x11' for x in obj.values()), 'unexpected section 116 sentinel'
    items = obj['editor_model'][:-1]
    if model_id not in items:
        obj['editor_model'].insert(-1, model_id)
    new_pay = zstd.ZstdCompressor(level=3).compress(msgpack.packb(obj))
    out_buf = bytearray(b[:pos] + new_pay + b[stop:])
    struct.pack_into('>I', out_buf, 18, len(out_buf) - 46)
    struct.pack_into('>I', out_buf, index + 2, len(new_pay))
    gmp_path.write_bytes(out_buf)

    cloud = json.loads(cloud_path.read_bytes())
    cloud_items = set(cloud['editor_model']['items']) | {model_id}
    cloud['editor_model']['items'] = sorted(cloud_items)
    assert all(sorted(v[:-1]) == cloud[k]['items'] for k, v in obj.items()), 'section 116 vs cloudresdependence mismatch'
    cloud_path.write_text(json.dumps(cloud, indent=4), encoding='utf-8')


def integrate_builder_model(root: Path, proj_dir: Path) -> None:
    # 校验只读源资产目录（仓库相对路径，绝不硬编码绝对盘符）
    src_y3 = root / 'outputs/美术/角色/建筑者/03/Y3'
    for req in ('Builder.fbx', 'Builder_01_d.tga', 'idle1.fbx', 'walk.fbx', 'attack.fbx'):
        assert (src_y3 / req).is_file(), f'missing builder source asset: {src_y3 / req}'

    b_custom = root / 'work/builderGame/release/BuilderNative/custom'
    dst_custom = proj_dir / 'custom'
    assert b_custom.is_dir(), f'missing imported builder custom assets: {b_custom}'
    for rel in BUILDER_CUSTOM_PATHS:
        s, d = b_custom / rel, dst_custom / rel
        assert s.is_dir(), f'missing builder dir: {s}'
        if d.exists():
            shutil.rmtree(d)
        shutil.copytree(s, d)
    for rel in BUILDER_CUSTOM_FILES:
        s, d = b_custom / rel, dst_custom / rel
        assert s.is_file(), f'missing builder file: {s}'
        d.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(s, d)

    entry = proj_dir / 'maps/EntryMap'
    gmp_path = next(entry.glob('*.gmp'))
    cloud_path = entry / 'cloudresdependence.json'
    _patch_section_116(gmp_path, cloud_path, BUILDER_MODEL_ID)

w = Path(__file__).resolve().parent
root = w.parents[1]
out = root / 'outputs'
sys.path.insert(0, str(w.parent / 'demo0322/audit'))
import check

FOLDER = 'Y3-Abyss-V01'
BASE_NAME = 'Y3-Abyss-Demo0332'
BASE_SHA = 'dca29dd7a587c26be6c575c0273cf2e834ae26feda8eab6b41facd5b2177c911'
PROJECT_ID = 211563490203674704987853668231905189101
PROJECT_NAME = 'AbyssV01'

clean_parent = w / 'clean'
clean = clean_parent / BASE_NAME
source = out / (BASE_NAME + '.zip')
assert source.is_file(), f'missing baseline zip: {source}'
assert check.sha(source.read_bytes()) == BASE_SHA, 'baseline SHA mismatch'
clean_parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(source) as z:
    assert z.testzip() is None
    z.extractall(clean_parent)

stage = w / 'stage' / FOLDER
p = stage / PROJECT_NAME
sc = p / check.SCRIPT
baseline = clean / 'Abyss0332'

if stage.exists():
    shutil.rmtree(stage)
shutil.copytree(baseline, p)

hdr = json.loads((p / 'header.project').read_bytes())
hdr.update(project_id=PROJECT_ID, project_name=PROJECT_NAME)
(p / 'header.project').write_text(json.dumps(hdr, ensure_ascii=False, indent=4), encoding='utf8')

for f in (w / 'src').glob('*.lua'):
    check.no_qa(f.name, f.read_bytes())
    shutil.copyfile(f, sc / f.name)

assert {x.name for x in sc.glob('*.lua')} >= {'buildings.lua', 'wall.lua', 'grove.lua', 'builder_visual.lua', 'field_hud.lua', 'main.lua'}
assert not list(sc.rglob('abyss_*.*')), 'local config leaked into script dir'
assert not any(f.is_file() for f in sc.rglob('*.log')), 'log file leaked into script dir'

subprocess.run(['node', str(w / 'pack.cjs'), str(check.LIB), str(p.relative_to(w))], check=True)
integrate_builder_model(root, p)
shutil.copyfile(w / 'Play.cmd', stage / 'Play.cmd')
(stage / '先看这里.txt').write_text((w / 'play.txt').read_text(encoding='utf8'), encoding='utf-8-sig')

zpath = w / (FOLDER + '.zip')
with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED, compresslevel=4) as z:
    for f in sorted(stage.rglob('*')):
        if f.is_file() or not any(f.iterdir()):
            z.write(f, f.relative_to(stage.parent).as_posix())

dst_parent = w / 'unzip'
dst = dst_parent / FOLDER
if dst.exists():
    shutil.rmtree(dst)
with zipfile.ZipFile(zpath) as z:
    assert z.testzip() is None
    z.extractall(dst_parent)

assert check.inventory(dst) == check.inventory(stage)
a = check.inventory(baseline)
b = check.inventory(dst / p.name)
gmp, = [k for k in b if k.endswith('.gmp')]
for f in set(a) | set(b):
    if f not in (gmp, 'header.project', f'{check.ENTRY}cloudresdependence.json') and not f.startswith(check.SCRIPT) and not f.startswith('custom/'):
        assert a[f] == b[f], f'unexpected file diff: {f}'

head, sections = check.parse(b[gmp])
h0, s0 = check.parse(a[gmp])
assert h0 == head and list(s0) == list(sections)
changed = [k for k in s0 if s0[k] != sections[k]]
assert changed == [88, 116], f'unexpected GMP section diffs: {changed}'
hashes = check.script_hashes(sections[88][1])
check.match_scripts(hashes, b)
check.check_assets(b)
check.check_ground(sections, {k[len(check.ENTRY):]: v for k, v in b.items() if k.startswith(check.ENTRY)})
print('PASS L0 script_files', len(hashes), 'changed_sections', changed, 'builder_model', BUILDER_MODEL_ID, 'ZIP_SHA256', check.sha(zpath.read_bytes()))

# 同步一份免解压直玩目录到 outputs/V0.1/Y3-Abyss-V01/，方便本机测试直接双击 Play.cmd
playable_root = out / 'V0.1'
playable_dir = playable_root / FOLDER
playable_root.mkdir(parents=True, exist_ok=True)
if playable_dir.exists():
    shutil.rmtree(playable_dir)
shutil.copytree(stage, playable_dir)
shutil.copyfile(zpath, playable_root / (FOLDER + '.zip'))
print('READY playable dir:', (playable_dir / 'Play.cmd').as_posix())

verify_py = w / 'verify.py'
if verify_py.is_file():
    subprocess.run([sys.executable, '-B', str(verify_py), str(dst / p.name / check.SCRIPT)], check=True)
