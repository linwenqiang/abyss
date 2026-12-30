"""Derive an immutable V0.18 trial or a private replay from Native-6612."""
import argparse
import json
import re
import shutil
import subprocess
import sys
import struct
import tempfile
from pathlib import Path

import msgpack
import zstandard

W = Path(__file__).resolve().parent
V02 = W.parent / 'v02'
sys.path.insert(0, str(W.parent / 'demo0322/audit'))
import check
import slices_v4
import monsters
import biome

BASE_GMP = 'f4dfbce016e12f09dc0b1494c80eeb24fb4e92c0cde442a1975a60b44682ea1e'
MAP = Path('maps/EntryMap')


def install_anchor(hud,mp):
    # SceneUI templates are indexed by UID, not by CommandHUD widget path.
    scene,=[d for d in hud['ui_data'] if d['name']=='SceneUI']
    assert not scene['children']
    def panel(name,uid,children):
        return dict(name=name,uid=uid,type=7,children=children,event_list=[],visible=True,
                    pos_data=[0.,0.,0.,0.,1,1,b'\x11'],size=[1.,1.],open_adapter=False,
                    adapter_option=[False]*4+[0]*4,scene_ui_name='AbyssAnchor',prefab_sub_key=None,
                    swallow_touches=False)
    pivot=panel('Pivot','c4a9daf7-260b-4bce-852f-360fba635553',[])
    scene['children']=[panel('AbyssAnchor','f134a467-960c-4a02-93f4-52348ac6773e',[pivot])]
    def meter(name,uid):
        bar=panel(name,uid,[])
        bar.update(type=5,visible=False,bg_image=134291010,image=134291063,scene_ui_name=None)
        return bar
    site=panel('WorkSite','7e9e7d53-9267-44de-9024-ef9a103d07c2',[
        meter('Work','4c09bed0-a311-47d8-bd47-6c3fa60164cb')])
    site['scene_ui_name']='WorkSite'
    scene['children'].append(site)
    command,=[d for d in hud['ui_data'] if d['name']=='CommandHUD']
    energy=meter('Surge','4f8e7057-fd62-42e9-9b7d-ea58689df792')
    command['children'].append(energy)
    if mp:
        def loose(o):
            if isinstance(o,dict):return {k:loose(v) for k,v in o.items()}
            if isinstance(o,list):
                if o and o[-1]==b'\x11':return {'__tuple__':True,'items':o[:-1]}
                return [loose(v) for v in o]
            return o
        path=mp/'ui/CommandHUD.json'
        doc=json.loads(path.read_bytes())
        doc['children'].append(loose(energy))
        path.write_text(json.dumps(doc,ensure_ascii=False,indent=4),'utf8')
        (mp/'ui/SceneUI.json').write_text(json.dumps(loose(scene),indent=4),'utf8')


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
        'format', 'gmatch', 'match', 'gsub', 'sub', 'find', 'read', 'close', 'write', 'flush', 'event'}
    declared = set(re.findall(r'(?m)^function \w+:(\w+)\(', '\n'.join(bodies.values())))
    assert methods <= declared, methods - declared
    print('SDK references checked', len(refs), len(methods))


def prototypes(root, original, probe):
    # Keep both representations of Y3's unit table and the loose JSON in sync.
    path=root/MAP/original.name
    data=path.read_bytes()
    _,parts=check.parse(data)
    editor=json.loads(check.unpack(parts[25880]))
    runtime=msgpack.unpackb(check.unzip(parts[25880][2]),strict_map_key=False)
    triggers=check.unpack(parts[20])
    # static footprint (map units), dynamic radius (Y3 grid). 520020 is scenery only.
    variants={520021:(.75/1.5,1.),520025:(.70/.445,1.),520026:(1.45/1.01,2.),
              520027:(.52,1.),520028:(.68/1.42,1.),520029:(.70/.5,1.),
              520030:(.70/.565,1.),520031:(.70/.368,1.),520032:(.70/.364,1.),520033:(.70/.565,1.),
              520034:(0.,0.)}  # Preview only, no static or dynamic pathing.
    if probe:
        variants.update({520022:(.75,0.),520023:(0.,1.),520024:(.75,1.)})
    for key,(radius,grid) in variants.items():
        assert key not in runtime and str(key) not in editor
        fields=dict(key=key,uid=str(key),_ref_=key,collision_radius_2=radius,dynamic_collision_r=grid)
        editor[str(key)]=dict(editor['520020'],**fields)
        runtime[key]=dict(runtime[520020],**fields)
        triggers['trigger_dict'][key]=triggers['trigger_dict'][520020]
        target=root/MAP/f'editor_table/editorunit/{key}.json'
        target.write_text(json.dumps(editor[str(key)],indent=4),'utf8')
    def encode(v):
        return zstandard.ZstdCompressor().compress(msgpack.packb(v,use_bin_type=True))
    env=check.unpack(parts[26])
    env['fog'].update(height_fog=True,height_fog_density=biome.fog,height_fog_end=-.5)
    env['fog']['height_fog_color']=biome.color
    env['sky_light']['sky_light_const_tod_time']=19.20
    env['sky_light']['sky_light_enable_time_of_day']=True
    env['bloom']['bloom_strength']=biome.bloom
    if biome.V: env['color_grading']['total_control']=biome.grade
    loose=root/MAP/'engineeffectdata.json'
    config=json.loads(loose.read_bytes())
    for key in ('fog','sky_light','bloom'):
        config[key].update(env[key])
    if biome.V: config['color_grading'].update(env['color_grading'])
    config['fog']['height_fog_color']={'__tuple__':True,'items':env['fog']['height_fog_color']}
    loose.write_text(json.dumps(config,indent=4),'utf8')
    from polished import hide_defaults
    hud=check.unpack(parts[10])
    hide_defaults(hud,root/MAP)
    install_anchor(hud,root/MAP)
    parts[10]=(0,encode(hud),None)
    parts[26]=(0,encode(env),None)
    parts[20]=(0,encode(triggers),None)
    parts[25880]=(1,encode(json.dumps(editor,indent=4)),encode(runtime))
    header=bytearray(data[:48])
    body=bytearray()
    for k,(flag,b,aux) in parts.items():
        header.extend(struct.pack('>HI',k,len(b)|(flag<<31)))
        body.extend(b)
        if aux is not None:
            body.extend(struct.pack('>I',len(aux))+aux)
    struct.pack_into('>I',header,18,len(header)+len(body)-46)
    path.write_bytes(header+body)
    return variants


def verify(root, original, variants, isolated):
    check_sdk(root / MAP / 'script')
    inv = check.inventory(root)
    gmp = (MAP / original.name).as_posix()
    old, before = check.parse(original.read_bytes())
    head, after = check.parse(inv[gmp])
    # Verify prototype isolation separately so the script/UI pass can only touch 88/116.
    proto_head, proto = check.parse(isolated)
    assert old == proto_head == head and list(before) == list(proto) == list(after)
    assert {k for k in before if before[k] != proto[k]} == {10,20,25880,26}
    from polished import hide_defaults
    original_hud=check.unpack(before[10])
    hide_defaults(original_hud,None)
    install_anchor(original_hud,None)
    assert check.unpack(after[10])==original_hud
    for name in ('GameHUD','CommandHUD'):
        loose=json.loads((original.parent/'ui'/f'{name}.json').read_bytes())
        hide_defaults({'ui_data':[loose]},None)
        packed=json.loads((root/MAP/'ui'/f'{name}.json').read_bytes())
        if name=='CommandHUD':
            meter=packed['children'].pop()
            assert meter['name']=='Surge' and meter['type']==5 and not meter['visible']
        assert packed==loose
    assert [k for k in proto if proto[k] != after[k]] == [88,116]
    env=check.unpack(after[26])
    assert env['fog_war']==check.unpack(before[26])['fog_war']
    assert env['fog']['height_fog'] and env['sky_light']['sky_light_enable_time_of_day']
    assert env['fog']['height_fog_density']==biome.fog
    assert before[88][::2] == after[88][::2]
    slices_v4.verify(root, original.parents[2], before[116], after[116])
    for section in (20,25880):
        if section==20:
            tables=[check.unpack(t[20])['trigger_dict'] for t in (before,after)]
        else:
            tables=[msgpack.unpackb(check.unzip(t[25880][2]),strict_map_key=False) for t in (before,after)]
            old_editor,new_editor=[json.loads(check.unpack(t[25880])) for t in (before,after)]
        old,new=tables
        for key,(radius,grid) in variants.items():
            fields=dict(key=key,uid=str(key),_ref_=key,collision_radius_2=radius,dynamic_collision_r=grid)
            assert new.pop(key)==(old[520020] if section==20 else dict(old[520020],**fields))
            if section==25880:
                assert new_editor.pop(str(key))==dict(old_editor['520020'],**fields)==json.loads(
                    inv[check.ENTRY+f'editor_table/editorunit/{key}.json'])
        assert new==old
    assert old_editor==new_editor
    print('PASS GMP isolated prototypes', sorted(variants), 'sections 20/25880 and HUD 10, environment 26, scripts/UI 88/116 only')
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


def build(outputs, tag, scene=None, queue=False, scratch=None):
    assert not queue or (scene and scene.name=="siege_probe.lua")
    if not __debug__: raise RuntimeError('Build checks require Python assertions')
    assert tag.isascii() and tag.isdigit()
    base = outputs / 'V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612'
    original, = (base / MAP).glob('*.gmp')
    assert check.sha(original.read_bytes()) == BASE_GMP
    files = {p.name: p.read_bytes() for p in (W / 'src').glob('*.lua')}
    if scene and (scene.name,tag) in {('hit_scene.lua','99104'),('crowd_scene.lua','99211')}:
        from hit_reference import reference
        files=reference()
    for p in (W.parent / 'v03/src').glob('*.lua'):
        assert (base / MAP / 'script' / p.name).read_text(encoding='utf8') == p.read_text(encoding='utf8')
        assert p.name in files
    files = biome.source(files)
    notes = files['release_notes.lua'].decode('utf8')
    version = re.search(r"'V0\.(?:18(?:\.[123])?|19|20|21|22) · Native-([0-9]+)'", notes)
    assert version and (scene or version[1] == tag), 'Update release notes for this build'
    for name, data in files.items():
        check.no_qa(name, data)
    dest = scratch or W / ('private' if scene else 'stage')
    project = 'AbyssV022' if version[1]=='10007' else 'AbyssV021' if version[1]=='10006' else 'AbyssV020' if version[1] in ('10001','10002') else 'AbyssV019' if version[1]=='9901' else 'AbyssV018'
    root = dest / (project + '_' + tag)
    assert not root.exists() and not any(p.is_symlink() or p.is_junction()
                                        for p in base.rglob('*'))
    shutil.copytree(base, root, ignore=shutil.ignore_patterns('.log', '*.log', 'abyss_*.*'))
    import a5_assets
    slices_v4.register(root,base,a5_assets.make(dest/'tide_art'))
    assets=monsters.register(root)
    textures={}
    for key, source in slices_v4.paths.items():
        guid=slices_v4.bundle.guid('v4_'+key+slices_v4.bundle.md5(source.read_bytes()))
        path=slices_v4.REPO/'Texture'/guid[:2]/('{'+guid+'}')/'texture'
        textures[path.as_posix()]=check.sha((root/path).read_bytes())
    assert len(textures)==64 and slices_v4.ids['surge_fill']==134291063
    header = root / 'header.project'
    meta = json.loads(header.read_bytes())
    meta.update(project_name=project, project_id=211563490203674704987853668231905189703)
    header.write_text(json.dumps(meta, ensure_ascii=False, indent=4), encoding='utf8')
    sc = root / MAP / 'script'
    (sc / '.log').mkdir()
    assert not list(sc.glob('*.lua')) or {p.name for p in sc.glob('*.lua')} <= files.keys()
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=W, text=True).strip()
    manifest = dict(monsters=assets, commit=commit, release=version[1], textures=textures, source={k: check.sha(v) for k, v in files.items()}, baseline=BASE_GMP)
    if scene:
        from private_scene import instrument
        instrument(files, scene, manifest, queue)
    for name, data in files.items():
        (sc / name).write_bytes(data)
    variants=prototypes(root,original,scene and scene.name=='native_probe.lua')
    prototype=root/MAP/original.name
    isolated=prototype.read_bytes()
    manifest['prototype']=check.sha(isolated)
    repack(root, prototype)
    slices_v4.pack(root / MAP)
    manifest['gmp'] = verify(root, original, variants, isolated)
    monsters.verify(root,base,assets)
    if version[1]=='10007':
        from fluid_assets import install
        install(root,manifest)
    (root.parent / (tag + '.json')).write_text(json.dumps(manifest, indent=2), encoding='utf8')
    print('PASS L0', root, manifest['gmp'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('tag')
    parser.add_argument('--outputs', type=Path, default=W.parents[1] / 'outputs')
    parser.add_argument('--scene', type=Path)
    parser.add_argument('--queue', action='store_true', help='Run the reserved-seat replacement scene')
    parser.add_argument('--check', action='store_true', help='Rebuild and verify in a disposable staging directory')
    args = parser.parse_args()
    if args.check:
        with tempfile.TemporaryDirectory(dir=W) as temp:
            build(args.outputs.resolve(), args.tag, args.scene, args.queue, Path(temp))
    else:
        build(args.outputs.resolve(), args.tag, args.scene, args.queue)
