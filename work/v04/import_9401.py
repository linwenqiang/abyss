"""Check staged FBX and SDK offline. --run uses the existing private editor guard only."""
from pathlib import Path
import sys,json,shutil,subprocess,uuid,time,os,hashlib
from verify_9201 import HERE,ROOT,shell
pack=Path('F:/AIspace/来自深渊-3D工具与源资产/monsters-stage2-pack')
sys.path.insert(0,str(pack))
import prepare_y3
def stage(base):
    import build
    sdk=ROOT.parent/'outputs/V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script'
    sc=base/'script'
    shutil.copytree(sdk/'y3',sc/'y3')
    for f in (HERE/'src').glob('*.lua'):
        build.check.no_qa(f.name,f.read_bytes())
        shutil.copyfile(f,sc/f.name)
    build.check_sdk(sc)
    configs=[]
    for i in (5,6):
        folder,cfg,files=prepare_y3.record(i,'one-shot')
        tangents=pack/'evidence/tangents'/folder
        data=json.loads((tangents/'check.json').read_bytes())
        assert data['target_layout']=='T4H_B4H' and data['source_sha256']==files[0][1]
        assert prepare_y3.checksum(tangents/data['reference_buffer'])==data['reference_sha256']
        target=base/folder
        target.mkdir()
        for path,h in files:
            dest=target/path.name
            shutil.copyfile(path,dest)
            assert prepare_y3.checksum(dest)==h
        cfg['base_path']=target.as_posix()
        (target/'resource_map.json').write_text(json.dumps(cfg,ensure_ascii=False),'utf8')
        configs.append((target,cfg))
        print('PASS',folder,'T4H_B4H',data['corners'],'corners, FBX + 4 clips + 3 maps')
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
    base=HERE/'private'/('import_'+uuid.uuid4().hex[:8])
    print(base,flush=True)
    configs=stage(base)
    if '--run' in sys.argv:run(base,configs)
