"""Reconstruct the Lua adapter layout. Run python -B work/sboxC3/qa/preview.py [script-directory]."""
import json
import subprocess
import sys
import tempfile
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
W = HERE.parent
OUT = W.parent/'临时/C3-layout'
ART = W.parents[1]/'outputs/美术'
PNG = {p.stem:p for folder in ('接入-战斗03','接入-控制台04') for p in (ART/folder/'png').glob('*.png')}
SRC = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else W/'src'
CWD = SRC if (SRC/'y3').exists() else W.parents[1]/'outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script'
QA = W.parent/'v012/qa'
LUA = next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
FIELDS = 'state id parent visible z x y ax ay w h left bottom image texture font horizontal vertical red green blue alpha opacity intercepts text'.split()

def capture(width,height):
    # Same prefix and runtime as verify.py, recording fields its mock normally drops.
    source=(QA/'adapter-release.lua').read_text(encoding='utf8').split('local function tap(x,y)')[0]
    source=source.replace("assert(path==arg[9]", "assert(path:sub(1,#arg[9]+1)==arg[9]..'/' or path==arg[9]")
    source=source.replace('dofile(main)',(W/'runtime.lua').read_text(encoding='utf8')+'\ndofile(main)')
    marker='    function obj:set_visible(v)'
    assert source.count(marker)==1
    source=source.replace(marker,"""    function obj:set_text_alignment(h,v) self.halign=h;self.valign=v end
    function obj:set_image_color(r,g,b,a) self.red=r;self.green=g;self.blue=b;self.alpha=a end
    obj.set_text_color=obj.set_image_color
    function obj:set_alpha(value) self.opacity=value end
"""+marker)
    source+='\n'+(HERE/'capture.lua').read_text(encoding='utf8')
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        cmd=[LUA,'-',W.parent/'duel/review/probe.lua','local',SRC/'main.lua',SRC/'?.lua',
             str(width),str(height),'new',QA/'hud.lua',tmp,'sandbox','release']
        result=subprocess.run(cmd,input=source.encode(),cwd=CWD,capture_output=True,timeout=35)
    if result.returncode:
        raise RuntimeError((result.stdout[-500:]+result.stderr).decode(errors='replace'))
    states={s:{} for s in ['initial','F8','hero','wave','camera','world','B','fight']}
    for line in result.stdout.decode().splitlines():
        if not line.startswith('NODE\t'):
            continue
        n=dict(zip(FIELDS,line.split('\t')[1:],strict=True))
        for k in n.keys()-{'state','id','parent','texture','horizontal','vertical','text'}:
            n[k]=float(n[k])
        n['text']=bytes.fromhex(n['text']).decode()
        states.setdefault(n['state'],{})[n['id']]=n
    if 'fold' not in states:
        print('SKIP fold: lab.fold unavailable, no folded preview generated')
    return states

@lru_cache(None)
def font(size):
    return ImageFont.truetype('C:/Windows/Fonts/msyh.ttc',size)

@lru_cache(None)
def asset(name):
    return Image.open(PNG[name]).convert('RGBA')

def render(width,height,state,nodes):
    assert nodes
    scale=height/1080
    canvas=Image.new('RGBA',(width,height),'#425853')
    # A small watermark on empty ground, below all UI.
    draw=ImageDraw.Draw(canvas)
    draw.text((width*.12,height*.14),f'离线布局 · {state}',font=font(14),fill='#b1c6bf',anchor='mm')
    def opacity(n):
        # Component opacity cascades. Image tint only affects that image, never child labels.
        parent=nodes.get(n['parent'])
        return min(255,max(0,n['opacity']))/255*(opacity(parent) if parent else 1)
    def stack(n):
        # Adapter's prebuilt clip controls have a dotted name instead of a parent reference.
        if n['id']=='CommandHUD':
            return ()
        parent=nodes.get(n['parent'])
        return (stack(parent) if parent else ())+ (n['z'],)
    def rect(n):
        l,b=n['left'],n['bottom']
        return round(l*scale),height-round((b+n['h'])*scale),round((l+n['w'])*scale),height-round(b*scale)
    warnings=[]
    for n in sorted(nodes.values(),key=stack):
        if not n['visible']:
            continue
        l,t,r,b=rect(n)
        w,h=r-l,b-t
        if min(w,h)<=0:
            if n['text']:
                warnings.append((n['id'],'empty text bounds',n['text']))
            continue
        color=tuple(round(n[c]) for c in ['red','green','blue'])+(round(n['alpha']*opacity(n)),)
        if not color[3]:
            continue
        if n['texture']!='-':
            layer=asset(n['texture']).resize((w,h),Image.Resampling.LANCZOS)
            if min(color)<255:
                layer=ImageChops.multiply(layer,Image.new('RGBA',(w,h),color))
        elif n['text']:
            layer=Image.new('RGBA',(w,h))
            drawer=ImageDraw.Draw(layer)
            face=font(max(1,round(n['font']*scale)))
            x0,y0,x1,y1=drawer.multiline_textbbox((0,0),n['text'],font=face)
            tw,th=x1-x0,y1-y0
            x={'left':0,'right':w-tw}.get(n['horizontal'],(w-tw)/2)-x0
            y={'top':0,'bottom':h-th}.get(n['vertical'],(h-th)/2)-y0
            drawer.multiline_text((round(x),round(y)),n['text'],font=face,fill=color)
            if tw>w or th>h:
                warnings.append((n['id'],'text overflow',n['text'],tw,th,w,h))
            if l+x+x0<0 or t+y+y0<0 or l+x+x1>width or t+y+y1>height:
                warnings.append((n['id'],'outside screen',n['text'],l,t,r,b))
        elif n['id']=='GameHUD.mini_map.mini_map_o':
            layer=Image.new('RGBA',(w,h),'#243b33')
            ImageDraw.Draw(layer).text((w/2,h/2),'小地图占位',anchor='mm',font=font(13),fill='#9bac9f')
        elif n['image']:
            warnings.append((n['id'],'unmapped icon',n['image']))
            layer=Image.new('RGBA',(w,h),'#304443')
        else:
            continue
        parent=nodes.get(n['parent'])
        if parent and parent['id'].endswith('_clip'):
            a,c,d,e=rect(parent)
            cl,ct,cr,cb=max(l,a),max(t,c),min(r,d),min(b,e)
            if cl>=cr or ct>=cb:
                continue
            layer=layer.crop((cl-l,ct-t,cr-l,cb-t))
            l,t=cl,ct
        canvas.alpha_composite(layer,(l,t))
    path=OUT/f'{width}x{height}-{state}'
    canvas.convert('RGB').save(path.with_suffix('.png'))
    path.with_suffix('.json').write_text(json.dumps(dict(warnings=warnings,nodes=nodes),ensure_ascii=False,indent=2),encoding='utf8')
    print(path.name,'nodes',len(nodes),'warnings',warnings)

if __name__=='__main__':
    OUT.mkdir(exist_ok=True,parents=True)
    for wh in [(1920,1080),(1024,768)]:
        for state,nodes in capture(*wh).items():
            render(*wh,state,nodes)
