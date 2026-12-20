"""#30 · Crop native Y3 frames without scaling, smoothing, or aligning by eye."""
from pathlib import Path
import hashlib,json,sys,shutil
from PIL import Image,ImageDraw,ImageFont,ImageChops
from ui_assets import W,ART,tables

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def compare(build):
    assert build.isdigit()
    from isolate import instrument,fingerprint,resources
    import re
    private=W/'private'
    data=json.loads((private/(build+'.json')).read_bytes())
    session=(private/(build+'.session')).read_text()
    assert re.fullmatch('ab30_[a-f0-9]{32}_',data['prefix'])
    assert 'UI=0xff job=kill-on-close' in session and 'input=internal-scene-only' in session
    assert 'workWindows=0 empty=True closed=True' in session
    base=W/'stage'/('AbyssV02_'+build)/'maps/EntryMap'
    mp=private/('AbyssV02_'+build)/'maps/EntryMap'
    assert data['resources']==fingerprint(base.parents[1])
    # Y3 serializes the repository again at startup, reordering entries by GUID.
    import xml.etree.ElementTree as ET
    repo='custom/CustomImportRepo.local/resource.repository'
    src_assets=resources(base.parents[1])
    run_assets=resources(mp.parents[1])
    src_assets.pop(repo)
    run_assets.pop(repo)
    assert src_assets==run_assets
    def catalog(root):
        xml=ET.parse(root/repo).getroot()
        assert xml.tag=='Repository' and len(xml)==1 and xml[0].tag=='Items'
        entries=list(xml[0])
        assert len({x.findtext('GUID') for x in entries})==len(entries)
        xml[0][:]=sorted(entries,key=lambda x:x.findtext('GUID'))
        return ET.canonicalize(ET.tostring(xml,encoding='unicode'),strip_text=True)
    assert catalog(base.parents[1])==catalog(mp.parents[1])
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
    for state,num in [('fold',2),('tune',2),('wood',12),('camera',12),('preview',12),('blocked',1),('built',10),('side',10),('selected',10),('fight',10),('tuned',10)]:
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
    assert 'actual=15.0' in raw and 'actual=20.0' in raw and 'HERO_ATTACK attr=48.0 actual=48.0' in raw
    for marker in ('NATIVE_TOWER mast=134256050 bow=134243132','RANGE 601 hp=162','RANGE 600 hp=147','RANGE 599 hp=132','RANGE 650 hp=112','RANGE 651 hp=112','CROSSINGS passed','PREVIEW_RANGE 650','HERO_DELTA 48','PASSAGE x='):
        assert marker in raw,marker
    report['combat']=[line.split(']: ')[-1] for line in raw.splitlines() if any(s in line for s in ['NATIVE_TOWER','RANGE ','[Tower] hit','HERO_ATTACK','PASSAGE','REFUND','CROSSINGS','PREVIEW_RANGE','HERO_DELTA'])]
    for state,label,ref,key in [('built','射击塔同框','01-同框','同框'),('preview','可建预览','02-可建','可建'),('blocked','禁建预览','03-禁建','禁建'),('selected','选中射击塔','04-选中','选中'),('side','弩座转向',None,None),('fight','开火',None,None),('tuned','试调后',None,None)]:
        src=frames/(state+'.png')
        full=dest/('实机-'+label+'.png')
        shutil.copyfile(src,full)
        report['frames'][state]=sha(src)
        if ref:
            original=ART.parent/'31-射击塔送审01'/(ref+'.png')
            assert sha(original)==approved[key]
            # Equal-size, native-pixel windows around the #31 grid centre and the Y3 tower.
            w,h=(544,360) if state=='built' else (744,700)
            result=dest/(label+'.png')
            pair=Image.new('RGB',(2*w+36,h+58),'#0d171f')
            draw=ImageDraw.Draw(pair)
            boxes=[]
            for i,(file,x,y,title) in enumerate([(original,929,528,'定版原稿'),(src,1008,488,'Y3 实机 · 4200 视距')]):
                box=(x-w//2,y-h//2,x+w//2,y+h//2)
                boxes.append(box)
                left=12+i*(w+12)
                draw.text((left,10),title,font=font,fill=('#bcd1e1','#7ce9c9')[i])
                pair.paste(Image.open(file).convert('RGB').crop(box),(left,46))
            pair.save(result)
            report['regions'][label]=[boxes,sha(result)]
            add(label,result,'两侧原生像素，不缩放。右图为 Y3 原生双模型塔，射程按世界距离投影。')
        add('整屏'+label,full,'Y3 实机 · 1672 × 941 · 视距 4200')
    (dest/'取证.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
    (dest/'顺序.json').write_text(json.dumps(slides,ensure_ascii=False,indent=2),encoding='utf8')
    print(dest)
if __name__=='__main__':compare(sys.argv[1])
