"""Validate two unmodified frame sources and publish a local, offline comparison."""
from pathlib import Path
import csv, hashlib, json, re, shutil, sys
from PIL import Image, ImageStat, ImageChops
here=Path(__file__).resolve().parent
root=here.parents[1]
dest=root/'outputs/V0.14/验真'
pin=json.loads((here/'9401.json').read_bytes())
names=dict(line='渊流冲撞 · 直线预警',parry='棘甲截停 · 三秒破绽',throat='吞潮蓄能 · 喉核读条',
           interrupt='疾锋与汲能 · 呛断',fan='半血裂潮 · 扇形与五只援军',fuse='过载爆囊 · 死亡倒计时',
           shatter='爆囊炸开 · 护甲下降',root='蓄撞与扎根',shell='吞垒兽掀甲',siphon='灯鳗吸附 · 第二页背包',
           load30='五类常规怪 · 30 只',reset='重开清场')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def inspect(folder):
    data=json.loads((folder/'manifest.json').read_bytes())
    assert data['source']==pin['gmp'] and data['release_commit']==pin['commit'] and data['only_section']==88
    session=(folder/'90.session').read_text()
    assert all(token in session for token in ['input=internal-scene-only','workWindows=0 empty=True closed=True','driverDesktopClosed=True'])
    log=(folder/'engine.log').read_text('utf8')
    assert not re.search(r'FRAME_ERROR|HUD_ERROR|PANEL_ERROR|\[\s*error\s*\]|stack traceback',log,re.I)
    assert 'BOOT V0.14 · Native-9401' in log
    shots=re.findall(r'P0SHOT (\d+) ([\d.]+) \d+ [^\r\n]+? (\d+)\s*$',log,re.M)
    rows=list(csv.reader((folder/'windows.csv').read_text().splitlines()))
    assert len(shots)==len(rows)>0
    combat=data['scene']=='depth9401'
    if combat:
        assert 'ISOLATED_COMPLETE DEPTH 12' in log and 'DEPTH_ARMOR armor=2' in log
        rate=re.search(r'DEPTH_FPS count=30 frames=(\d+) real=([\d.]+) hz=([\d.]+) configured=(\d+)',log)
        assert rate and abs(int(rate[1])/float(rate[2])-float(rate[3]))<.03
        assert 28<=float(rate[3])<=32 and rate[4]=='30'
        print(rate[0])
    else:
        assert 'ISOLATED_COMPLETE NATURAL win' in log
        assert re.findall(r'NATURAL tag=phase .*?stage=fight wave=(\d)',log)==list('1234')
    out=dest/data['scene']
    out.mkdir(parents=True,exist_ok=True)
    for item in ('engine.log','90.session','manifest.json','windows.csv'):
        shutil.copyfile(folder/item,out/item)
    cards=[]
    for i,((index,stamp,zoom),row) in enumerate(zip(shots,rows),1):
        assert i==int(index)==int(row[1]) and row[0]=='w'+index and zoom=='42'
        assert 'P0SIZE '+index+' 2560 1440' in log
        assert row[-6:]==['0','0','2560','1440','2560','1440']
        images=[]
        links=[]
        for src,label in [('e','引擎'),('w','窗口')]:
            file=folder/f'{src}{i}.png'
            with Image.open(file) as im:
                assert im.size==(2560,1440) and max(ImageStat.Stat(im.convert('RGB')).stddev)>8
                images.append(im.convert('RGB').resize((320,180)))
            shutil.copyfile(file,out/file.name)
            assert sha(file)==sha(out/file.name)
            path=out.name+'/'+file.name
            links.append(f'<a href="{path}">{label}原图<img loading="lazy" src="{path}"></a>')
        delta=sum(ImageStat.Stat(ImageChops.difference(*images)).mean)/3
        assert delta<25,(i,delta)
        if combat:
            title=names[re.search(rf'DEPTH_FRAME i={i} label=(\w+)',log)[1]]
        else:
            title=re.search(rf'NATURAL tag=shot{i}-([^ ]+)',log)[1]
        cards.append(f'<section><h3>{i:02}　{title}　·　{stamp} 秒</h3><div>{"".join(links)}</div></section>')
    print(out,len(cards),'pairs')
    return ''.join(cards)
if __name__=='__main__':
    groups=[inspect(here/'runs'/tag) for tag in sys.argv[1:3]]
    if len(sys.argv)>3:
        fail=here/'runs'/sys.argv[3]
        assert 'ISOLATED_COMPLETE NATURAL lose' in (fail/'engine.log').read_text('utf8')
        first=json.loads((fail/'manifest.json').read_bytes())
        assert first['source']=='cf7fed23628428d15211c57c9b7e5adb0727a24f1369e2de60202ee9ecada6e1'
        assert 'workWindows=0 empty=True closed=True' in (fail/'90.session').read_text()
        before=here/'runs/p0_edece95d30644dd5'
        assert json.loads((before/'manifest.json').read_bytes())['source']==first['source']
        assert 'workWindows=0 empty=True closed=True' in (before/'90.session').read_text()
        (dest/'预警改前').mkdir(exist_ok=True)
        for name in ('engine.log','90.session','windows.csv','manifest.json','e6.png','w6.png'):
            shutil.copyfile(before/name,dest/'预警改前'/name)
        (dest/'旧路线').mkdir(exist_ok=True)
        for name in ('engine.log','90.session','windows.csv','manifest.json','e8.png','w8.png','e9.png','w9.png'):
            shutil.copyfile(fail/name,dest/'旧路线'/name)
    page="""<!doctype html><meta charset=utf-8><title>9401 战斗对照</title>
<style>body{background:#101c24;color:#ecf2eb;font:16px/1.6 system-ui;margin:4vw}a{color:#8de2dc}h3{color:#f6cb85}div{display:grid;grid-template-columns:1fr 1fr;gap:14px}img{display:block;width:100%}section{margin-bottom:3rem}h2{border-top:1px solid #597a83;padding-top:1rem}</style>
<h1>V0.14-B　战斗深度与新模因</h1>
<p>Native-9401　·　2560 × 1440　·　视距 4200　·　点击查看原图。左侧为引擎帧，右侧为同编号首次窗口采样，两路存在时间差。</p>
<p><a href="#combat">拆招专项</a>　<a href="#waves">四波实战</a>　<a href="启动复验/启动窗口.png">冷启动</a></p>
<h2 id="combat">拆招与压力场景</h2><p>私桌副本设置站位、生命和构筑，生产时钟结算技能与伤害。压力计时段不截图。</p>"""
    page+=groups[0]+'<h2 id="waves">自然四波</h2><p>开局 8 木，24 秒准备，10 秒休整。自动路线使用游戏内指令。</p>'+groups[1]
    if len(sys.argv)>3:
        page+='<h2>同机位返工 · 仅右图为交付版</h2><p>首轮 348bc20 的细红虚线与首领扇形重叠。交付版改为橙色外圈、金色收缩圈和剩余秒数。</p><div><a href="预警改前/e6.png">改前<img loading="lazy" src="预警改前/e6.png"></a><a href="depth9401/e6.png">改后<img loading="lazy" src="depth9401/e6.png"></a></div><h2>反例 · 首轮 348bc20 旧路线第三波失守</h2><p>原路线反复造空壳，已有棘甲和过载未装入。<a href="旧路线/engine.log">战斗记录</a></p><div><a href="旧路线/e8.png">第三波开场<img loading="lazy" src="旧路线/e8.png"></a><a href="旧路线/e9.png">战败<img loading="lazy" src="旧路线/e9.png"></a></div>'
    (dest/'对照.html').write_text(page,'utf8')
