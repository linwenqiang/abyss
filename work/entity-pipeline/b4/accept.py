"""B4 evidence adapters. No process launch, no inference of audible audio."""
from pathlib import Path
import re,sys,json,math,shutil,csv
from PIL import Image,ImageStat
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent))
from pipeline import inspect_plan,load,Plugin
from checks import POOL


def physical(c,t):
    d=t['live']
    x,y,r=d['contact']
    if r!=50 or not 380<=math.hypot(x,y)<=385:
        return 'player clearance'
    if len(d['walls'])<4:return 'four impacts required'
    for _,_,x,y,wx,wy,r in d['walls']:
        if r!=t['behavior']['collision_radius'] or not 438<=math.hypot(wx-x,wy-y)<=443:
            return 'native collision radius or wall clearance'


def heading(c,t):
    directions=set()
    if not math.isclose(t['live']['yaw'],-math.pi/2,abs_tol=1e-6):
        return 'B4 mesh axis not calibrated'
    for target,actual,x,y,wx,wy,_ in t['live']['walls']:
        expected=math.degrees(math.atan2(wx-x,wy-y))%360
        directions.add(expected)
        if any(abs((v-expected+180)%360-180)>c['angle_max_deg'] for v in (target,actual)):
            return 'wall bearing mismatch'
    if directions!={0,90,180,270}:return 'missing directions'


def rate(c,t):
    d=t['live']
    if len(d['crowd'])!=c['crowd'] or d['hz']<c['min_hz']:return 'crowd or tick budget'
    if len(d['leads'])<8 or min(d['leads'])<c['warning_min_ms']-1:return 'short telegraph'


def effects(c,t):
    d=t['live']
    if not {105630,105180,101734}<=set(d['particles']):return 'missing native FX'
    hits={(who,before-after,weak) for who,before,after,weak in d['damage']}
    if not {(0,75,0),(1,80,0),(1,160,1)}<=hits:return 'missing hit or weak multiplier'


def pairs(c,t):
    if t['live']['frames']!=list(range(1,11)):return 'missing dual source or HUD band'


EXTRA=(
    Plugin('native-body',{'arena','solid'},('form','behavior'),physical),
    Plugin('mesh-axis',{'arena','wall_attack'},('form','behavior'),heading),
    Plugin('tick-budget',{'arena','telegraph'},('behavior',),rate,('min_hz','crowd')),
    Plugin('combat-receipts',{'arena','phase_change'},('behavior','feedback'),effects),
    Plugin('paired-hud',{'arena'},('feedback',),pairs),
)


def collect(run,out):
    root=run/'AbyssV02_90'
    sc=root/'maps/EntryMap/script'
    log=(sc/'.log/lua_player01_test_account1.log').read_text('utf8')
    session=(run/'90.session').read_text()
    assert 'workWindows=0 empty=True closed=True' in session and 'input=internal-scene-only' in session
    assert 'ISOLATED_COMPLETE' in log and '[error]' not in log and 'FRAME_ERROR' not in log
    out.mkdir(parents=True,exist_ok=True)
    (out/'engine.log').write_text(log,'utf8')
    for name in ('90.session','window.csv'):shutil.copyfile(run/name,out/name)
    def rows(event):
        return [list(map(float,s.split())) for s in re.findall(r'B4 '+event+r' ([^\n]+)',log)]
    times=rows('TIME')
    phases=rows('PHASE')
    leads=[round((b-a)*1000,2) for (u,a),(v,b) in zip(phases,phases[1:]) if (u,v) in [(30,66),(105,141)]]
    mid=re.search(r'B4 START (\d+)',log)[1]
    yaw=json.loads((root/f'editor_table/editormodel/{mid}.json').read_bytes())['yaw']
    data=dict(particles=sorted(set(map(int,re.findall(r'B4FX (\d+) true',log)))),damage=rows('DAMAGE'),contact=rows('CONTACT')[0],walls=rows('WALL'),yaw=yaw,
              crowd=sorted({uid for uid,model in rows('CROWD') if model==134255819}),
              hz=(times[1][0]-times[0][0])/(times[1][1]-times[0][1]),leads=leads,frames=[])
    samples=list(csv.reader((run/'window.csv').read_text().splitlines()))
    for n,frame,w,h,d in rows('P0SHOT'):
        i=int(n)
        sample=next((int(r[0]) for r in samples if int(r[1])==i),None)
        if not sample or (w,h,d)!=(2560,1440,42):continue
        for path,key in [(run/f'e{i:04}.png','engine'),(run/f'p{sample:03}.png','window')]:
            if not path.exists():break
            try:
                with Image.open(path) as source:source.load()
            except OSError:
                break
            with Image.open(path) as im:
                if im.size!=(2560,1440) or max(ImageStat.Stat(im).stddev)<10:break
                # Check a filled segment of the fixed HUD, separately from visual occlusion review.
                rgb=im.convert('RGB').crop((960,81,1130,103))
                if sum(1 for r,g,b in rgb.get_flattened_data() if b>140 and g>120 and b-r>50)<100:break
            shutil.copyfile(path,out/f'{key}-{i}.png')
        else:data['frames'].append(i)
    return data


if __name__=='__main__':
    run=Path(sys.argv[1])
    out=run.parent/'验真/9501'
    plan=load(HERE/'intent.json')
    data=plan['tracks']['live']=collect(run,out)
    result=inspect_plan(plan,POOL+EXTRA)
    result['scope']='offline analysis of isolated Y3 capture'
    (out/'verdict.json').write_text(json.dumps(dict(result=result,data=data,run=run.name),indent=2),'utf8')
    print(result,data['frames'],data['hz'],data['leads'])
    sys.exit(int(bool(result['failures'])))
