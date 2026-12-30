"""Stage a test-only scene in a sibling copy. The shipping source and desktop guard stay immutable."""
import os,shutil,sys,json,subprocess,hashlib,re
from pathlib import Path
from PIL import Image
here=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(here))
from gate_9804 import verify_run,sha
out=here.parents[1]/'outputs/V0.20-holistic-biomes'
probe=here.parent/'biomeprobe'
def prepare():
    assert not probe.exists()
    probe.mkdir()
    for file in here.iterdir():
        if file.is_file() and file.suffix in ('.py','.lua','.cs','.json','.ps1'):shutil.copyfile(file,probe/file.name)
    for name in ['src','field','ui_v4_slices','samples','private/biome1','private/biome2','private/biome3']:
        shutil.copytree(here/name,probe/name)
    shutil.copyfile(here/'holistic/spent_scene.lua',probe/'spent_scene.lua')
    def add(name,before,after):
        p=probe/name
        text=p.read_text('utf8')
        assert text.count(before)==1
        p.write_text(text.replace(before,after),'utf8')
    add('scene_manifest.py',"SCENES={'tour':14","SCENES={'spent':7,'tour':14")
    add('scene_manifest.py',"WATCH_MOVEMENT=LIVE-{'tour_scene.lua'","WATCH_MOVEMENT=LIVE-{'spent_scene.lua','tour_scene.lua'")
    for name in ['capture_9804.py','private_scene.py']:
        add(name,"in ('tour_scene.lua','contrast_scene.lua'","in ('spent_scene.lua','tour_scene.lua','contrast_scene.lua'")
    add('capture_9804.py',"    if proof['scene']=='tour_scene.lua':\n","    if proof['scene']=='spent_scene.lua':\n        assert 'ISOLATED_COMPLETE SPENT' in log and log.count('RESOURCE shot=')==6\n    elif proof['scene']=='tour_scene.lua':\n")
def run(i,mode):
    tag='2094'+str(i)
    d=out/f'v{i}'
    env={**os.environ,'ABYSS_BIOME':str(i),'PYTHONUTF8':'1','ABYSS_TEST_SILENT':'1'}
    raw=probe/'private'
    if mode=='build':
        with open(raw/(tag+'.log'),'wb') as f:
            subprocess.run([sys.executable,'-B','build.py',tag,'--outputs',here.parents[2]/'outputs','--scene','spent_scene.lua'],cwd=probe,env=env,stdout=f,stderr=subprocess.STDOUT,check=True)
        return
    proof=json.loads((raw/(tag+'.json')).read_bytes())
    tour=json.loads((d/'tour.json').read_bytes())
    assert proof['scene_sha256']==sha(here/'holistic/spent_scene.lua')
    from proof import same_payload
    same_payload(proof,raw/f'AbyssV019_{tag}',tour,here/'private'/f'AbyssV019_2090{i}')
    assert proof['frame_sha256']==tour['frame_sha256']
    before=set(raw.glob('p0_*'))
    subprocess.run([sys.executable,'-B','capture_9804.py',tag],cwd=probe,env=env,check=True)
    folder,=set(raw.glob('p0_*'))-before
    for file,title in [('proof.json','.json'),('90.session','.session'),('window.csv','-window.csv'),('AbyssV02_90/maps/EntryMap/script/.log/lua_player01_test_account1.log','.log')]:
        shutil.copyfile(folder/file,d/('spent'+title))
    for s in 'ew':
        panel=Image.new('RGB',(3*400,2*280))
        for j in range(1,8):shutil.copyfile(folder/f'{s}{j}.png',d/f'spent-{s}{j}.png')
        for index,j in enumerate((1,2,7,3,4,5)):
            panel.paste(Image.open(d/f'spent-{s}{j}.png').crop((1080,555,1480,835)),(index%3*400,index//3*280))
        panel.save(d/f'stock-{s}.png')
    verify_run(d,'spent',7)
    assert len(re.findall('RESOURCE shot=.* x=1280.00 y=720.00',(d/'spent.log').read_text('utf8')))==6
    (d/'spent.txt').write_text(folder.name)
    print('PASS depletion',i,folder,flush=True)
if __name__=='__main__':
    if sys.argv[1]=='prepare':prepare()
    else:
        for i in sys.argv[2:]:run(int(i),sys.argv[1])
