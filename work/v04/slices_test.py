"""Offline V4 checks. Pass a read-only Y3 SDK script directory (same as replay.py)."""
from pathlib import Path
import math
import subprocess
import sys
import tempfile

import msgpack
import zstandard
from PIL import Image, ImageChops
from slices_v4 import HERE, paths, ids, assets, layout, generated, compile_art, verify_section

lua = next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
sdk = Path(sys.argv[1]).resolve()
adapter = (HERE.parent/'v02/verify.py').read_text('utf8').split("HARNESS = r'''", 1)[1].split('dofile(mainPath)', 1)[0]
assert generated.read_text('utf8') == compile_art()
assert len(ids) == len(set(ids.values())) == 40
assert [a['v4_index'] for a in layout['sockets']] == [3,2,6,4,5,1]


def check_whitelist():
    audio=[100005,100008,100013,100021,100198,100219,100350,112951,112978,129149]
    def section(icons, models, effects=audio):
        raw = msgpack.packb(dict(editor_icon=icons, editor_model=models,editor_sound=[100001,*effects,tail]), use_bin_type=True)
        return (0, zstandard.ZstdCompressor().compress(raw), None)
    tail = bytes([17])
    before = section([123,tail],[77,tail],[])
    valid = [123,*ids.values(),tail]
    models_ok=[77,134255819,134249948,134266583,134272098,134218397,134270756,134293114,134293115,134293111,134293112,134293113,134293101,134293102,134293108,
               134293109,134293110,134293128,*range(134294000,134294185),*range(134295000,134295004),*range(134295010,134295014),tail]
    import biome
    if (HERE/'src/fusion_layout.lua').exists():
        # Replace four coincident copies with 278 full-resolution batches and 25 close and 25 distant plates.
        assert models_ok[17]==134293128
        models_ok=models_ok[:17]+[*range(134295010,134295014),*range(134293116,134293122),
                  *range(134296000,134296025),*range(134296100,134296125),*range(134298000,134298278),tail]
    elif biome.V:
        # Independently pin the ore and exhausted stump. Reject the old table and reversed slots.
        for invalid in (models_ok,models_ok[:-1]+[134293117,134293116,tail]):
            try:
                verify_section(before,section(valid,invalid))
            except AssertionError:
                continue
            raise AssertionError('GMP 116 accepted missing or reordered resource models')
        models_ok[-1:-1]=[134293116,134293117]
    verify_section(before, section(valid,models_ok))
    try:
        verify_section(before,section(valid,models_ok,audio[:-1]+[101769]))
    except AssertionError:
        pass
    else:
        raise AssertionError('Accepted an avatar in place of a sound')
    for icons, models in [(valid[:-2]+[float(valid[-2]),tail],models_ok),
                          (valid[:-1]+[123,tail],models_ok), (valid[:-1],models_ok),
                          (valid,models_ok[:-2]+[tail]), (valid,[77,78,tail]), (valid[1:],models_ok)]:
        try:
            verify_section(before,section(icons,models))
        except AssertionError:
            continue
        raise AssertionError('GMP 116 accepted a non-whitelisted mutation')
    print('PASS GMP 116 rejects float ID, duplicate, missing tail, model change and missing old ID')


check_whitelist()


def check_preview():
    import field_assets as assets
    from field_chunks import texture
    original=assets.MODELS[134293101]
    for mid,channel in [(134293114,1),(134293115,0)]:
        name=assets.MODELS[mid]
        assert assets.mesh_data(name)==assets.mesh_data(original)
        for slot in ('n','m'):
            assert texture(name,slot).tobytes()==texture(original,slot).tobytes()
        image=texture(name,'d')
        assert image.getchannel(3).tobytes()==texture(original,'d').getchannel(3).tobytes()
        colors=image.resize((1,1)).getpixel((0,0))
        assert colors[channel]>2*colors[1-channel]
    print('PASS preview geometry, normals, mix map and alpha identical, distinct red/green albedo')


check_preview()


def probes(width, height):
    scale = min(width/1672, height/941)
    def point(x, y, hit, right=False):
        px = width-(1671-x)*scale if right else width/2+(x-835.5)*scale
        return f'{px/width} {(941-y)*scale/height} {hit}\n'
    for s in layout['sockets']:
        yield point(*s['center'], s['v4_index'], True)
        poly = s['polygon']
        for a,b in zip(poly, poly[1:]+poly[:1]):
            x,y = (a[0]+b[0])/2, (a[1]+b[1])/2
            dx,dy = b[0]-a[0], b[1]-a[1]
            length = math.hypot(dx,dy)
            for offset in (-1,0,1):
                yield point(x-offset*dy/length, y+offset*dx/length, 0 if offset<0 else s['v4_index'], True)
    for x,y in [(1495,788),(1529,714),(1394,718),(1495,657)]:
        yield point(x,y,0,True)
    for x,y,w,h in layout['actions']+layout['inventory']:
        yield point(x+.1,y+.1,-1)
        yield point(x+w-.1,y+h-.1,-1)
    yield point(366,775,0)
    yield point(1243,775,0)
    yield point(608,890,-1)


def compare(state, rows, width, height):
    # Invert observed screen rectangles, then independently recompose the
    # approved layers at source resolution. Also assert rectangular buttons.
    scale = min(width/1672,height/941)
    actual,reference = (Image.new('RGBA',(3342,1882)) for _ in range(2))
    names = ['hud_bottom_frame','portrait_'+('builder' if state=='hero' else 'wall'),
             'bar_bottom_track','icon_essence_purple','icon_element_cyan',
             'wheel_outer_frame','wheel_vortex_core','wheel_energy_ring','wheel_title_plate']
    names += [f'wheel_petal_{i:02}' for i in range(1,7)]
    actions = ['action_build_wall','action_repair','action_dismantle']
    names += actions[:1] if state=='hero' else actions[1:]
    expected = [(k,assets[k]['x'],assets[k]['y'],assets[k]['logical_w'],assets[k]['logical_h']) for k in names]
    expected += [('slot_item_bg',*r) for r in layout['inventory']]
    max_error = 0
    for key,x,y,w,h in expected:
        right = key.startswith('wheel_')
        matches = []
        for i,rx,ry,rw,rh,intercept in rows:
            if i != ids[key]:
                continue
            left = 1671-(width-rx)/scale if right else 835.5+(rx-width/2)/scale
            top = 941-(ry+rh)/scale
            error = max(abs(left-x),abs(top-y),abs(rw/scale-w),abs(rh/scale-h))
            if error<=2:
                matches.append((left,top,error))
                if key in actions:
                    assert intercept=='true'
                elif key!='slot_item_bg':
                    assert intercept=='false'
                assert 0<=rx and rx+rw<=width+.001 and 0<=ry and ry+rh<=height+.001
                if key=='hud_bottom_frame':
                    assert rx>210*scale and rx+rw<width-(1671-1380)*scale
        assert len(matches)==1,(state,key,x,y,matches)
        left,top,error = matches[0]
        max_error=max(max_error,error)
        layer=Image.open(paths[key])
        reference.alpha_composite(layer,(2*x,2*y))
        actual.alpha_composite(layer,(round(2*left),round(2*top)))
    assert not ImageChops.difference(reference,actual).getbbox(alpha_only=False)
    return max_error


with tempfile.TemporaryDirectory(dir=HERE) as d:
    case=Path(d)/'check.lua'
    case.write_text('for _,p in ipairs(arg) do assert(loadfile(p)) end','utf8')
    subprocess.run([lua,case,*sorted((HERE/'src').glob('*.lua'))],check=True)
    from native_adapter import current_camera
    case.write_text(current_camera(adapter)+(HERE/'slices_test.lua').read_text('utf8'),'utf8')
    for w,h in [(1280,720),(1920,1080),(2560,1440),(2560,1080),(1024,768)]:
        points=Path(d)/'hits.txt'
        points.write_text(''.join(probes(w,h)),'utf8')
        result=subprocess.run([lua,case,'local','-',HERE/'src/?.lua',str(w),str(h),d,points],
                              cwd=sdk,stdout=subprocess.PIPE,check=True)
        states={'hero':[], 'wall':[]}
        for line in result.stdout.decode('utf8').splitlines():
            if line.startswith('DRAW'):
                _,state,i,*rect,flag=line.split()
                states[state].append((int(i),*(float(v)*h/1080 for v in rect),flag))
        error=max(compare(k,v,w,h) for k,v in states.items())
        print(f'PASS {w}x{h} hero+wall reassembly max {error:.4f}px, {len(points.read_text().splitlines())} hits')
