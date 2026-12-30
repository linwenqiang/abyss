"""Check identity of four isolated sessions, art payloads and both environment representations."""
import json,re,hashlib,subprocess
from pathlib import Path
import numpy as np
def validate(native,out,project):
    import biome,build
    from verify_9804 import lua
    from gate_9804 import verify_run,sha
    here=Path(__file__).resolve().parents[1]
    manifest=json.loads((native/'build.json').read_bytes())
    expected=biome.source({p.name:p.read_bytes() for p in (here/'src').glob('*.lua')})
    assert manifest['source']=={k:hashlib.sha256(data).hexdigest() for k,data in expected.items()}
    assert 'scene' not in manifest and manifest['release']=='9901'
    def env(root,gmp):
        p=root/'maps/EntryMap'
        file,=p.glob('*.gmp')
        assert sha(file)==gmp
        e=build.check.unpack(build.check.parse(file.read_bytes())[1][26])
        config=json.loads((p/'engineeffectdata.json').read_bytes())
        assert config['fog']['height_fog_color']['items']==e['fog']['height_fog_color']==biome.color
        for k,field,value in [('fog','height_fog_density',biome.fog),('color_grading','total_control',biome.grade),('bloom','bloom_strength',biome.bloom)]:
            assert e[k][field]==config[k][field]==value
        return e
    ref=env(native/project,manifest['gmp'])
    sessions={}
    records={}
    for name,count in [('tour',14),('grid',5),('bench1',1),('bench2',1)]:
        verify_run(out,name,count)
        key=(out/f'{name}.txt').read_text()
        assert key not in sessions.values() and re.fullmatch('p0_[a-f0-9]{32}',key)
        sessions[name]=key
        from private_run import evidence_path
        dest=evidence_path(key)
        proof=json.loads((dest/'proof.json').read_bytes())
        assert proof==json.loads((out/f'{name}.json').read_bytes())
        assert proof['scene']==re.sub('[12]$','',name)+'_scene.lua'
        assert proof['scene_sha256']==sha(here/proof['scene']) and proof['frame_sha256']==sha(here/'private_frame.lua')
        # Y3 rewrites the index on boot. Compare the pinned pre-launch staging payload.
        tag=f"209{dict(tour=0,bench1=1,bench2=1,grid=2)[name]}{biome.V}"
        assert proof==json.loads((here/'private'/f'{tag}.json').read_bytes())
        staged=here/'private'/f'AbyssV019_{tag}'
        same_payload(proof,staged,manifest,native/project)
        assert env(staged,proof['gmp'])==ref
        log=(out/f'{name}.log').read_text('utf8')
        assert sha(dest/'90.session')==sha(out/f'{name}.session')
        assert sha(dest/'AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log')==sha(out/f'{name}.log')
        if name=='grid':
            rows=re.findall(r'SCALE name=(\w+) n=(\d+) min=(\S+) max=(\S+) variance=(\S+) writes=(\d+) radius=([\d.]+)\.\.([\d.]+)',log)
            assert len(set(r[0] for r in rows))==len(rows)==47
            assert all(a==b and float(var)==0 and w=='1' and r==s and int(n)>=(30 if label=='ghost' else 210) for label,n,a,b,var,w,r,s in rows)
            records['scales']=len(rows)
        elif name.startswith('bench'):
            record,=re.findall(r'LOAD_END count=30 frames=480 hz=([\d.]+) p95=([\d.]+)',log)
            records[name]=list(map(float,record))
    result=subprocess.check_output([lua,'holistic/depletion.lua',native/project/'maps/EntryMap/script/grove.lua'],cwd=here)
    records['depletion']=result.decode().strip()
    for name in ['AmberrootField','Vein','Spent','Hearth']:
        data=(biome.CACHE/f'{name}.mesh').read_bytes()
        assert hashlib.sha256(data).hexdigest() in manifest['monsters'].values()
        uv=np.frombuffer(data,'3f,4u1,2f',len(data)//42,len(data)//42*2)['f2']
        cells=(uv*4).astype(int)@[1,4]
        assert np.isin(cells,[8,9,10]).any()==(name!='Spent')
    records.update(sessions=sessions,environment=dict(density=biome.fog,color=biome.color,grade=biome.grade,bloom=biome.bloom),gmp=manifest['gmp'])
    records['scripts']={p.name:sha(p) for p in (here/'holistic').iterdir() if p.suffix in ('.py','.lua','.html')}
    (out/'verified.json').write_text(json.dumps(records,indent=2))

def same_payload(a,pa,b,pb):
    import xml.etree.ElementTree as ET
    from gate_9804 import sha
    key='custom/CustomImportRepo.local/resource.repository'
    assert {k for k in a['monsters']|b['monsters'] if a['monsters'].get(k)!=b['monsters'].get(k)}<={key}
    def normalized(root,proof):
        assert sha(root/key)==proof['monsters'][key]
        xml=ET.parse(root/key)
        for item in xml.findall('.//Item'):
            if item.findtext('Package')=='ui' and item.findtext('Type')=='Texture':
                for field in item.iter('CreationTime'):
                    assert field.text.isdigit()
                    field.text='0'
        return ET.tostring(xml.getroot())
    assert normalized(pa,a)==normalized(pb,b)
    assert all(a[k]==b[k] for k in ('textures','source','baseline','release'))
