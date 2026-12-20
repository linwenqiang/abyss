"""#30 · Crop native Y3 frames without scaling, smoothing, or aligning by eye."""
from pathlib import Path
import hashlib,json,sys,shutil
from PIL import Image,ImageDraw,ImageFont,ImageChops
from ui_assets import W,ART,tables

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def compare(build):
    assert build.isdigit()
    from isolate import instrument
    import re
    private=W/'private'
    data=json.loads((private/(build+'.json')).read_bytes())
    session=(private/(build+'.session')).read_text()
    assert re.fullmatch('ab30_[a-f0-9]{32}_',data['prefix'])
    assert 'UI=0xff job=kill-on-close' in session and 'input=internal-scene-only' in session
    assert 'workWindows=0 empty=True closed=True' in session
    base=W/'stage'/('AbyssV02_'+build)/'maps/EntryMap'
    mp=private/('AbyssV02_'+build)/'maps/EntryMap'
    assert data['baseline']==sha(next(base.glob('*.gmp')))
    assert data['gmp']==sha(next(mp.glob('*.gmp')))
    for f in (W/'src').glob('*.lua'):
        assert sha(f)==sha(base/'script'/f.name)==data['source'][f.name],f
        assert (mp/'script'/f.name).read_text(encoding='utf8')==instrument(f.name,f.read_text(encoding='utf8'),data['prefix']),f
    frames=W/('frames'+build)
    frames.mkdir(exist_ok=True)
    log=next((mp/'script/.log').glob('lua_player*.log'))
    raw=log.read_text(encoding='utf8',errors='replace')
    assert '[AbyssV02] READY' in raw and 'distance=4200' in raw
    assert not any(s in raw for s in ('HUD_ERROR','PANEL_ERROR','stack traceback','[error]'))
    assert 'ISOLATED_COMPLETE' in raw and 'FRAME_ERROR' not in raw
    for state,num in [('fold',2),('tune',2),('wood',12),('camera',12)]:
        assert any('ISOLATED_FRAME '+state+' 1672x941 ' in line and line.endswith('wood='+str(num)) for line in raw.splitlines())
        src=Path('E:/y3/games/2.0/game/LocalData/mcp_screenshots')/(data['prefix']+state+'.png')
        assert Image.open(src).size==(1672,941)
        shutil.copyfile(src,frames/(state+'.png'))
    dest=ART.parent/('30-实机对照'+build)
    dest.mkdir(exist_ok=True)
    approved=json.loads((ART.parent/'29与31-联合看图01/核对.json').read_bytes())['images']
    panels=tables()['panels']
    slides=[]
    report={'session':session,'manifest':data,'log':sha(log),'build':build,'gmp':sha(next(mp.glob('*.gmp'))),'frames':{},'regions':{}}
    font=ImageFont.truetype('msyhbd.ttc',18)
    def add(label,path,desc):
        slides.append(dict(label=label,path=path.resolve().as_posix(),desc=desc))
    for state,ref,key,label,group in [
        ('fold','10B-折叠','折叠','折叠',['10B','F1','03']),
        ('tune','10A-对局','对局','对局',['10A']),
        ('camera','10A-镜头','镜头','镜头',['10A'])]:
        png=frames/(state+'.png')
        original=ART/(ref+'.png')
        assert sha(original)==approved[key]
        shot=Image.open(png).convert('RGB')
        art=Image.open(original).convert('RGB')
        assert shot.size==art.size==(1672,941),'Capture again at 1672x941'
        assert shot.getextrema()[0][1]>150
        if state!='fold':
            # Avoid presenting a duplicate frame when the client missed the input.
            prev=Image.open(frames/('fold.png' if state=='tune' else 'tune.png')).convert('RGB')
            box=(1130,158,1640,630)
            delta=ImageChops.difference(shot.crop(box),prev.crop(box)).convert('L')
            assert sum(delta.histogram()[15:])>6000,'Missing transition: '+state
        full=dest/('实机-'+label+'.png')
        shutil.copyfile(png,full)
        report['frames'][state]=sha(png)
        add('整屏'+label,full,'Y3 实机 · 原始客户区 1672 × 941 · 视距 4200')
        for name in group:
            r=panels[name]
            x,y,w,h=[r[k] for k in ('x','y','w','h')]
            rect=(x,y,x+w,y+h)
            title={'10A':label+'页','10B':'折叠条','F1':'主角卡','03':'底栏 03'}[name]
            image=Image.new('RGB',(2*w+36,h+58),'#0d171f')
            draw=ImageDraw.Draw(image)
            for col,(pic,tag) in enumerate(((art,'原稿'),(shot,'实机'))):
                left=12+col*(w+12)
                draw.text((left,10),tag,font=font,fill=('#bcd1e1','#7ce9c9')[col])
                image.paste(pic.crop(rect),(left,46))
            result=dest/(title+'.png')
            image.save(result)
            report['regions'][title]=[x,y,w,h,sha(result)]
            add(title,result,f'左为原稿，右为实机 · 两侧各 {w} × {h} px · 未缩放')
    wood=dest/'实机-补建材.png'
    shutil.copyfile(frames/'wood.png',wood)
    report['frames']['wood']=sha(wood)
    add('补建材',wood,'副本内定时调用面板回调 · 建材 2 → 12 · 未使用系统键鼠')
    (dest/'取证.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
    (dest/'顺序.json').write_text(json.dumps(slides,ensure_ascii=False,indent=2),encoding='utf8')
    print(dest)
if __name__=='__main__':compare(sys.argv[1])
