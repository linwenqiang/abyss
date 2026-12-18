"""Offline verification. python -B work/demo0322/audit/check.py [project-directory | --self-test]
Reads only files. Does not load the project, execute Lua, or import a project module.
"""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import pickletools
import re
import struct
import subprocess
import sys
import zlib

import art
import msgpack
from PIL import Image
import zstandard

DEMO = Path(__file__).resolve().parents[1]
BASE = DEMO.parents[1] / 'outputs/Y3-Abyss-Demo01/Abyss01'
ENTRY = 'maps/EntryMap/'
SCRIPT = ENTRY + 'script/'
LIB = Path.home() / 'Documents/deepseek-harness/default-workspace/y3-research/y3-helper/src/tools/gmpGenerate.ts'
TERRAIN = {3:'navimap.data', 12:'terrain.json', 31:'minimapimage.png', 93:'texture.json',
           105:'texturefoliage.json', 114:'resourceobjectdata.data'}
BASE_TREE = '202b53daf7b30fc2ebb0c44b3eb3817db5138a9644d3209babb8dc2a1f07921f'
APPROVED = ('main.lua','pointer.lua','field_hud.lua','camera02.lua','camera_panel.lua','camera_store.lua','wall.lua','checklist.lua','buildings.lua','ui_images.lua')
ID = 211563490203674704987853668231905188178
QA = re.compile(rb'(?i)(?<![a-z])qa(?![a-z])|screenshot_func_for_lua|mcp_screenshots|testTimer|'
                rb'(?<![a-z])(?:dofile|loadfile)\s*\(|Duel01|PlayTest|ColdTest|probe\.lua|pointer_test|'
                rb'\\AIspace\\|/AIspace/|work/demo0[123]|[A-Z]:[/\\]')


def check(condition, detail):
    if not condition:
        raise ValueError(detail)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def inventory(root):
    check(root.is_dir(), f'No project at {root}')
    result = {}
    for p in sorted(root.rglob('*')):
        check(not p.is_symlink() and not p.is_junction(), f'Unexpected link {p}')
        if p.is_file():
            result[p.relative_to(root).as_posix()] = p.read_bytes()
    return result


def tree_hash(files):
    return sha(b''.join(k.encode()+b'\0'+hashlib.sha256(v).digest() for k,v in files.items()))


def read(stream, size):
    data = stream.read(size)
    check(len(data) == size, f'Truncated record at {stream.tell()}')
    return data


def integer(stream, width):
    return int.from_bytes(read(stream, width), 'big')


def parse(raw):
    f = io.BytesIO(raw)
    uid, version, size, meta, count = struct.unpack('>16sHI24sH', read(f, 48))
    check(version == 73 and size == len(raw)-46 and count == 75, 'Bad v73 header')
    table = list(struct.iter_unpack('>HI', read(f, count*6)))
    sections = {}
    for key,length in table:
        check(key not in sections, f'Duplicate section {key}')
        flag = length >> 31
        body = read(f, length & 0x7fffffff)
        aux = read(f, integer(f, 4)) if key >= 200 and flag else None
        sections[key] = (flag, body, aux)
    check(not f.read(), 'Trailing GMP payload')
    return (int.from_bytes(uid, 'big'), version, meta), sections


def unzip(data):
    return zstandard.ZstdDecompressor().decompress(data, allow_extra_data=False)


def unpack(part):
    return msgpack.unpackb(unzip(part[1]), strict_map_key=False)


def check_ground(sections, loose):
    check(83 not in sections, 'Grid section unexpectedly present')
    check(unpack(sections[114]) == {'resource_object':{}}, 'Scene objects present')
    check(unpack(sections[4]) == {'decoration':{'decoration':[]}}, 'Decorations present')
    check(unpack(sections[19]) == {'unit':{}}, 'Preplaced units present')
    check(json.loads(loose['unit.json']) == {'unit':{}}, 'Preplaced editor units')
    for k,fn in TERRAIN.items():
        if k == 114:
            # Compare the serialized empty dictionary without unpickling untrusted bytes.
            check(zlib.decompress(loose[fn]) == bytes.fromhex(
                '80059518000000000000007d948c0f7265736f757263655f6f626a656374947d94732e'),
                'Editor objects present')
            continue
        data = sections[k][1] if k == 31 else unzip(sections[k][1])
        expected = zlib.decompress(loose[fn]) if k in (3,93,105) else loose[fn]
        check(data == expected, f'Editor data differs from section {k}')
        if k == 3:
            check(struct.unpack_from('<4i', data, 8) == (-640,-640,640,640), 'Wrong nav bounds')
            check(struct.unpack_from('<II', data, 28) == (256,256), 'Wrong nav dimensions')
            check(data[96:] == struct.pack('<H',400)*65536 + bytes(262144), 'Nonuniform navigation')
        elif k == 12:
            check(struct.unpack_from('<II', data) == (64,64), 'Wrong terrain extent')
        elif k == 31:
            with Image.open(io.BytesIO(data)) as im:
                check(im.size == (192,192) and im.getcolors(1) == [(36864,(57,71,21,255))], 'Unexpected minimap')
        elif k == 105:
            check(data == bytes(28), 'Unexpected foliage')
    grid = zlib.decompress(loose['grid.data'])
    check([v for op,v,_ in pickletools.genops(grid) if op.name == 'BINBYTES'] == [bytes(256*256*4)],
          'Nonempty editor obstacle grid')


def compare_sections(current, base):
    check(list(current) == list(base), 'Section index differs')
    for k,s in current.items():
        if k in (88,10,116):
            check(s != base[k], f'Stale section {k}')
            check(s[0] == 0 and s[2] is None, 'Invalid script section flag')
        else:
            expected = base[k]
            check(s == expected, f'Unexpected section or auxiliary data {k}')


# The local Y3 extension source supplies the format parameter. Neither the builder
# nor its extension code is executed. Only SHA-256 values return from Node.
DECODE = r"""
const fs = require('node:fs'), crypto = require('node:crypto');
const code = fs.readFileSync(process.argv[1], 'utf8');
const value = code.match(/aesEncryptBase64\(raw, '([^']+)'/)[1];
const key = crypto.createHash('sha1').update(value).digest().subarray(0,16);
const hashes = JSON.parse(fs.readFileSync(0, 'utf8')).map(cipher => {
    const aes = crypto.createDecipheriv('aes-128-cbc', key, key);
    return crypto.createHash('sha256').update(aes.update(cipher,'base64')).update(aes.final()).digest('hex');
});
process.stdout.write(JSON.stringify(hashes));
"""


def script_hashes(body):
    data = io.BytesIO(body)
    check(read(data, 14) == struct.pack('>8sHI', b'SCLDVER:', 2, 16), 'Invalid script header')
    names, payload, seen = [], [], set()
    while data.tell() < len(body):
        name = read(data, integer(data,2)).decode().replace('\\','/')
        check(not set(name.split('/')) & {'','.','..'} and ':' not in name and '\0' not in name,
              f'Invalid script path {name!r}')
        check(name.casefold() not in seen, f'Duplicate script {name}')
        seen.add(name.casefold())
        enc = unzip(read(data, integer(data,4)))
        check(base64.b64encode(base64.b64decode(enc, validate=True)) == enc, f'Invalid encoding {name}')
        names.append(name)
        payload.append(enc.decode('ascii'))
    values = subprocess.check_output(['node','-e',DECODE,str(LIB)], input=json.dumps(payload).encode())
    return dict(zip(names,json.loads(values),strict=True))


def match_scripts(hashes, files):
    expected = {name[len(SCRIPT):]:sha(buf.removeprefix(b'\xef\xbb\xbf'))
                for name,buf in files.items() if name.startswith(SCRIPT)}
    diff = sorted(k for k in hashes.keys() | expected.keys() if hashes.get(k) != expected.get(k))
    check('main.lua' in hashes and not diff, f'Package/loose script differences {diff[:12]}')


def no_qa(name, buf):
    marker = QA.search(name.encode() + b'\n' + buf)
    if marker:
        raise ValueError(f'QA, old entry or external dependency in {name} at {marker.group()!r}')



def references():
    old = {k:v for k,v in inventory(BASE).items() if not k.startswith(SCRIPT+'.log/')}
    check(tree_hash(old) == BASE_TREE, 'Demo01 source tree changed')
    gmp, = [k for k in old if k.endswith('.gmp')]
    header, sections = parse(old[gmp])
    return old, gmp, header, sections


def verify_project_header(data, original):
    expected = json.loads(original) | {'project_name':'AbyssDemo0322', 'project_id':ID}
    ph = json.loads(data)
    check(ph == expected and type(ph['project_id']) is int, 'Project metadata changed')
    return ph


def verify_changes(current, old, gmp):
    check(not (old.keys()-current.keys()), f'Missing project files {old.keys()-current.keys()}')
    delta = sorted(k for k,v in current.items() if old.get(k) != v)
    expected = art.verify(current,old) | {'header.project',gmp} | {SCRIPT+name for name in APPROVED}
    check(set(delta) == expected, f'Unexpected or missing changes {set(delta)^expected}')
    for name in APPROVED:
        source = DEMO/'src'/name
        buf = current[SCRIPT+name]
        no_qa(name, buf)
        check(source.is_file() and source.read_bytes() == buf, f'Not clean release source {name}')
    original=(DEMO.parent/'demo02/src/pointer.lua').read_text(encoding='utf8')
    picking=original.split('function M.hit',1)[0].split('local M = {}',1)[1]+'function M.hit'+original.split('function M.hit',1)[1].split('\nend\n',1)[0]+'\nend\n'
    check(picking in current[SCRIPT+'pointer.lua'].decode().replace('\r\n','\n'), 'Picking code drifted')
    return delta


def check_assets(current):
    wall=json.loads(current[ENTRY+'editor_table/editorunit/520002.json'])
    check(wall['model']==134268084, 'Wall unit uses wrong display model')
    for key,expected in ((134268084,(145.97,102.03,123.61)),(134270153,(124.78,83.19,65.39))):
        model=json.loads(current[f'editor_table/model/{key}.json'])
        editor=json.loads(current[f'editor_table/editormodel/{key}.json'])
        check(model['model_id']==editor['model_id']==key and editor['size']==1 and editor['yaw']==0,
              'Editor model transform differs from assumed default')
        box=model['box']['items']
        dims=tuple(round((box[i+3]-box[i])*100,2) for i in (0,2,1))
        check(dims==expected and max(abs(box[i]) for i in (0,2,3,5))<=.75,
              f'Unexpected unscaled extent for {key}: {dims}')
        print('MODEL',key,model['name'],'box cm',dims,'within 150 x 150 before engine transformations')
    print('Wall editor body_size',wall['body_size'],'runtime appearance unverified')


def audit(project):
    current = inventory(project)
    old, gmp, original_header, baseline = references()
    delta = verify_changes(current, old, gmp)
    header, parts = parse(current[gmp])
    check(header == original_header, 'Header identity, version or timestamps changed')
    ph = verify_project_header(current['header.project'],old['header.project'])
    mh = json.loads(current[ENTRY+'header.map'])
    check(ph['entry_map']['id'] == mh['id'] == header[0] == int(Path(gmp).stem)
          and mh['version'] == header[1] and ph['entry_map']['name'] == 'EntryMap', 'Entry mismatch')
    compare_sections(parts, baseline)
    art.sections(*({k:unpack(p[k]) for k in (10,116)} for p in [parts,baseline]))
    loose = {k[len(ENTRY):]:v for k,v in current.items() if k.startswith(ENTRY)}
    check_ground(parts, loose)
    check_assets(current)
    print('GMP',sha(current[gmp]),'75 sections, 72 preserved, plus UI, dependencies, scripts')
    print('Scene objects 0, decorations 0, preplaced units 0, 65536 uniform nav cells')
    hashes = script_hashes(parts[88][1])
    match_scripts(hashes, current)
    print('Section 88 matches',len(hashes),'loose files')
    for name in APPROVED:
        print(name,hashes[name])
    print('Files',len(current),'tree SHA256',tree_hash(current),'changes',len(delta))
    print('PASS static project verification only')


def self_test():
    old, gmp, header, baseline = references()
    raw = old[gmp]
    changed = baseline | {k:(0,b'replaced',None) for k in (88,10,116)}
    compare_sections(changed, baseline)
    loose = {k[len(ENTRY):]:v for k,v in old.items() if k.startswith(ENTRY)}
    check_ground(baseline, loose)
    hashes = script_hashes(baseline[88][1])
    match_scripts(hashes, old)
    ph = old['header.project']
    good = json.loads(ph) | {'project_name':'AbyssDemo0322', 'project_id':ID}
    verify_project_header(json.dumps(good),ph)
    print('Known inputs verified. Demo01 files',len(old),'script entries',len(hashes))
    for label, callback in [
        *[('stale section '+str(k),lambda k=k: compare_sections(changed | {k:baseline[k]}, baseline)) for k in (88,10,116)],
        ('changed terrain',lambda: compare_sections(changed | {3:(0,b'',None)},baseline)),
        ('changed metadata',lambda: compare_sections(changed | {19:(0,b'',None)},baseline)),
        ('stale header',lambda: verify_project_header(ph,ph)),
        ('wrong version',lambda: verify_project_header(json.dumps(good|{'version':18}),ph)),
        ('injected script',lambda: match_scripts(hashes | {'qa.lua':'x'},old)),
        ('stale main',lambda: match_scripts(hashes,old | {SCRIPT+'main.lua':b'x'})),
        ('QA in source',lambda: no_qa('main.lua',b"trace('QA_START')")),
        ('truncated',lambda: parse(raw[:-1])),
        ('extra bytes',lambda: parse(raw+b'\0')),
    ]:
        try:
            callback()
        except ValueError as exc:
            print('Rejected',label,'-',exc)
        else:
            raise RuntimeError('Missed counterexample '+label)
    print('PASS verifier self-test. No candidate certification.')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('project', type=Path, nargs='?', default=DEMO/'Abyss0322')
    p.add_argument('--self-test', action='store_true')
    args = p.parse_args()
    try:
        self_test() if args.self_test else audit(args.project)
    except (ValueError, OSError, KeyError, zstandard.ZstdError) as exc:
        sys.exit('FAIL '+str(exc))
