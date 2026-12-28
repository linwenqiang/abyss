"""Stage immutable FBX inputs. Only --run starts the isolated editor."""
from pathlib import Path
import sys,json,shutil,subprocess,uuid,time,hashlib
from PIL import Image
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
TOOLS=ROOT.parent.parent/'来自深渊-3D工具与源资产'
OUT=ROOT/'outputs/V0.14-pipeline'
def shell():
    return shutil.which('pwsh') or Path.home()/'.cache/codex-runtimes/codex-primary-runtime/dependencies/native/powershell/pwsh.exe'

def idle():
    rows=subprocess.check_output(['tasklist.exe','/FO','CSV','/NH']).decode('mbcs').lower()
    if any(s.startswith(('"game_x64h','"y3')) for s in rows.splitlines()):
        raise RuntimeError('Y3 busy, wait')

def stage(base):
    src=TOOLS/'monsters-stage3-bosses-expansion/assets/B4/Y3'
    cfg=json.loads((src/'resource_map.json').read_bytes())
    check=json.loads((src/'tangents/check.json').read_bytes())
    assert check['target_layout']=='T4H_B4H'
    for p,key in [(src/cfg['model_file'],'source_sha256'),(src/'tangents'/check['reference_buffer'],'reference_sha256')]:
        assert hashlib.sha256(p.read_bytes()).hexdigest()==check[key]
    whale,crest=base/'B4',base/'wave'
    whale.mkdir(parents=True)
    crest.mkdir()
    for p in [*src.glob('*.fbx'),*src.glob('*.tga')]:
        shutil.copyfile(p,whale/p.name)
    shutil.copyfile(src.parent/'single_play_death/die.fbx',whale/'die.fbx')
    blender=next((TOOLS/'tools/portable-blender').glob('*/blender.exe'))
    subprocess.run([blender,'-b','-t','3','--python-exit-code','1','-P',HERE/'crest.py','--',crest],
                   creationflags=subprocess.CREATE_NO_WINDOW,check=True)
    im=Image.new('RGB',(64,128))
    for j in range(128):
        for i in range(64):
            v=(1-j/127)**3
            im.putpixel((i,j),(int(64+188*v),int(186+68*v),int(235+20*v)))
    im.save(crest/'foam.png')
    configs=[(whale,cfg),(crest,dict(model_name='FrostCrest',model_file='FrostCrest.fbx',
        material=cfg['material'],animations={},meshes=[dict(name='FrostCrest',textures=dict(diffuse='foam.png'))]))]
    for target,c in configs:
        c['base_path']=target.as_posix()
        (target/'resource_map.json').write_text(json.dumps(c,ensure_ascii=False),'utf8')
    return configs
def run(base,configs):
    sys.path[:0]=[str(ROOT.parent/'work/v02'),str(Path.home()/'.dsh/skills/eca-json-builder')]
    from import32 import connect,preflight
    from mcp_client import McpClient
    guard=ROOT.parent/'work/art77/Private30.cs'
    assert hashlib.sha256(guard.read_bytes()).hexdigest()=='342b0814d97371bd0066fa5dd9ee7194cd25a8a99f89bc76457e6961bc867853'
    silent=base/'Private30.cs'
    code=guard.read_text('utf8')
    assert code.count(' --dx11 --console')==1
    silent.write_text(code.replace(' --dx11 --console',' -nosound --dx11 --console'),'utf8')
    guard=silent
    project=base/'AbyssV02_editor'
    shutil.copytree(ROOT.parent/'work/demo0321/Abyss0321',project,ignore=shutil.ignore_patterns('archive','.log','*.log'))
    header=project/'header.project'
    meta=json.loads(header.read_bytes())
    meta.update(project_name=project.name,project_id=201564390203674704987853668231905189131+uuid.uuid4().int%100000000)
    header.write_text(json.dumps(meta),'utf8')
    command=f"""$ErrorActionPreference='Stop'; $env:__COMPAT_LAYER='RunAsInvoker'
Add-Type -Path '{guard}'
[Private30]::ImportTower((Resolve-Path ./AbyssV02_editor).Path)"""
    idle()
    preflight()
    ids={}
    with (base/'editor.log').open('wb') as log:
        proc=subprocess.Popen([shell(),'-NoProfile','-NonInteractive','-Command',command],cwd=base,stdout=log,stderr=subprocess.STDOUT,creationflags=subprocess.CREATE_NO_WINDOW)
        try:
            editor=connect(proc,project,McpClient)
            for target,cfg in configs:
                records=project/'editor_table/editormodel'
                before=set(records.glob('*.json'))
                print(editor.call('import_editor_fbx_model',dict(fbx_path=(target/cfg['model_file']).as_posix(),resource_map_json=(target/'resource_map.json').as_posix())),flush=True)
                for _ in range(26):
                    new=set(records.glob('*.json'))-before
                    if new:
                        row,=new
                        if (project/'editor_table/model'/row.name).exists():
                            ids[target.name]=int(row.stem)
                            break
                    time.sleep(1)
                else: raise RuntimeError('no model record')
            editor.call('save_editor')
            time.sleep(3)
        finally:
            (project/'finished').write_text('stop')
            assert proc.wait()==0,'isolation or cleanup failure'
    assert 'workWindows=0 empty=True closed=True' in (base/'editor.session').read_text()
    (base/'ids.json').write_text(json.dumps(ids))
    print(ids)
if __name__=='__main__':
    base=OUT/'imports'/('import_'+uuid.uuid4().hex[:8])
    print(base,flush=True)
    configs=stage(base)
    if '--run' in sys.argv:run(base,configs)
