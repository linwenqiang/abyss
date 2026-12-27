"""Native Pillow scene shared by Tk and off-screen previews. No project writes."""
import math
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageOps

BLUE='#3368e9'
INK='#192b47'
MUTED='#62738b'
BG='#f3f6fa'
PAPER='#ffffff'
STROKE='#d7e0ec'
PAD=18

# Geometry is in logical canvas units, never device pixels.
LAYOUT={
 'history': (0,94,236,314), 'now':(302,24,606,430),
 'next':(974,33,325,223), 'pending':(986,292,303,155),
 'art0':(0,555,308,225), 'art1':(334,555,286,213),
 'review':(452,555,214,172),
 'concept':(708,555,287,205), 'art2':(1017,555,282,205),
 'checks':(0,936,352,208),'handoff':(380,936,425,236),'requests':(833,936,466,210),
 'core':(-628,105,338,186),'route':(-628,322,338,145),
 'plan0':(-628,512,338,313),'plan1':(1588,441,338,221),
 'plan3':(1588,704,338,138),'plan2':(1588,113,338,285)
}
SECTIONS=[
 ('版本脉络','history',0,'#8192ac'),('当前试玩','now',0,BLUE),
 ('下一步','next',0,'#7e67cf'),('界面美术','art0',0,BLUE),
 ('角色与模型','concept',0,'#4c9992'),('试玩与交付','checks',0,'#468681'),
 ('玩法设计','core',0,BLUE),('灵感与备选','plan2',0,'#b7853a')]
@lru_cache(150)
def font(size,bold=False):
    return ImageFont.truetype('C:/Windows/Fonts/msyh'+('bd' if bold else '')+'.ttc',max(1,int(size)))
def label(d,x,y,s,n=14,col=INK,b=False,anchor='lm'):
    d.text((round(x),round(y)),str(s),fill=col,font=font(n,b),anchor=anchor)
def clip(s,n,width,b=False):
    f=font(n,b)
    s=str(s).replace('\n',' ')
    if f.getlength(s)<=width:return s
    lo,hi=0,len(s)
    while lo<hi:
        m=(lo+hi+1)//2
        if f.getlength(s[:m]+'…')<=width:lo=m
        else:hi=m-1
    return s[:lo]+'…'
def wrapped(d,x,y,s,width,n,spacing,count,col=INK,b=False):
    f=font(n,b)
    lines=[]
    for para in s.split('\n'):
        part=''
        for char in para:
            if part and f.getlength(part+char)>width:
                lines.append(part);part=''
                if len(lines)>count:break
            part+=char
        lines.append(part)
        if len(lines)>count:break
    for i,line in enumerate(lines[:count]):
        if i==count-1 and len(lines)>count:line=clip(line+'…',n,width,b)
        label(d,x,y+i*spacing,line,n,col,b)
def pill(d,x,y,txt,c=BLUE,bg='#edf3ff',n=13):
    wid=round(font(n,True).getlength(txt))+22
    d.rounded_rectangle((x,y-13,x+wid,y+13),radius=9,fill=bg)
    label(d,x+11,y-1,txt,n,c,True)
    return wid
@lru_cache(40)
def panel(w,h,bg=PAPER,r=14):
    img=Image.new('RGBA',(w+2*PAD,h+2*PAD))
    mask=Image.new('L',img.size)
    ImageDraw.Draw(mask).rounded_rectangle((PAD+1,PAD+6,PAD+w-2,PAD+h+4),radius=r,fill=30)
    shadow=Image.new('RGBA',img.size,'#314d72')
    shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(7)))
    img.alpha_composite(shadow)
    ImageDraw.Draw(img).rounded_rectangle((PAD,PAD,PAD+w-1,PAD+h-1),radius=r,fill=bg,outline=STROKE if bg==PAPER else '#e2d9ad')
    return img
@lru_cache(40)
def photo(path,stamp,w,h,cover):
    try:
        with Image.open(path) as im:
            if im.width*im.height>65_000_000:return None
            im=ImageOps.exif_transpose(im).convert('RGBA')
            if cover:return ImageOps.fit(im,(w,h),Image.Resampling.LANCZOS)
            return ImageOps.contain(im,(w,h),Image.Resampling.LANCZOS)
    except (OSError,ValueError,Image.DecompressionBombError):return None
def frame(card,path,x,y,w,h,cover=False):
    tile=Image.new('RGBA',(w,h),'#edf2f8')
    try: pic=photo(path,Path(path).stat().st_mtime_ns,w,h,cover) if path else None
    except OSError:pic=None
    if pic:tile.alpha_composite(pic,((w-pic.width)//2,(h-pic.height)//2))
    else:label(ImageDraw.Draw(tile),w/2,h/2,'图片暂不可用',14,MUTED,anchor='mm')
    mask=Image.new('L',(w,h))
    ImageDraw.Draw(mask).rounded_rectangle((0,0,w-1,h-1),radius=9,fill=255)
    card.paste(tile,(x,y),mask)

def card_image(c,level=1):
    if c.get('style'):
        import version_scene
        return version_scene.draw(c,level)
    k=c['key'];w,h=c['w'],c['h'];lines=c['lines'];kind=c.get('kind')
    sticky=k=='pending' or kind=='note'
    bg={'yellow':'#fff4c1','mint':'#dff6e9','blue':'#e2eeff','pink':'#ffe6e7'}.get(c.get('color'),'#fff5ce') if sticky else PAPER
    base=panel(w,h,bg).copy()
    card=base.crop((PAD,PAD,PAD+w,PAD+h))
    d=ImageDraw.Draw(card)
    if k=='now':
        frame(card,c.get('path'),8,8,w-16,332,True)
        pill(d,22,34,c.get('picture_label','界面稿'),'#334864','#f6f9fd',12)
        label(d,22,370,c['title'],25,INK,True)
        pill(d,w-100,370,'可试玩' if c.get('ready') else '版本记录','#107660','#def6eb')
        label(d,23,405,clip(lines[0],16,w-52),16,MUTED)
    elif k=='history':
        label(d,20,28,'已发布',17,INK,True)
        label(d,w-19,28,'查看全部',12,BLUE,anchor='rm')
        show=lines[:4]
        if show:d.line((23,70,23,70+(len(show)-1)*60),fill='#cedbf3',width=2)
        for i,s in enumerate(show):
            ver,_,subtitle=s.partition(' · ');y=68+i*60
            d.ellipse((18,y-5,28,y+5),fill='#e8effd',outline='#7593ce',width=2)
            label(d,42,y,ver,15,INK,True)
            label(d,42,y+23,clip(subtitle,13,w-52),13,MUTED)
        if not show:label(d,20,75,'暂无其他发布记录',14,MUTED)
    elif k=='next':
        pill(d,18,31,c['tag'], '#7150bb','#f1edff')
        label(d,18,72,clip(c['title'],19,w-36,True),19,INK,True)
        for i,s in enumerate(lines[:3]):
            a,_,b=s.partition(' · ');y=114+i*38
            d.line((18,y-19,w-18,y-19),fill='#edf0f7')
            label(d,20,y,clip(a,14,w-38 if not b else w-120),14,MUTED)
            if b:label(d,w-20,y,clip(b,14,97,True),14,'#148066' if b=='已接手' else INK,True,'rm')
    elif sticky:
        d.polygon([(w-30,h-1),(w-2,h-29),(w-30,h-29)],fill='#ffffff')
        label(d,18,25,c['tag'],13,'#89651f' if k=='pending' or c.get('color')=='yellow' else MUTED,True)
        if k=='pending':
            label(d,18,62,clip(c['title'],17,w-36,True),17,'#4a3b1c',True)
            wrapped(d,18,101,'\n'.join(lines),w-42,14,23,2,'#796338')
        else:wrapped(d,18,60,c['text'],w-42,18,28,(h-69)//28+1)
    elif c.get('path') or kind=='image' or k in ('art0','art1','art2','concept'):
        frame(card,c.get('path'),7,7,w-14,h-56,k in ('art0','art1','art2'))
        label(d,15,h-26,clip(c['title'],15,w-91,True),15,INK,True)
        label(d,w-15,h-26,c['tag'],12,MUTED,anchor='rm')
    else:
        accent={'checks':'#297765','handoff':'#297765','requests':'#297765','plan2':'#aa731d','plan3':MUTED}.get(k,BLUE)
        label(d,19,26,clip(c['tag'],13,w-32,True),13,accent,True)
        label(d,19,59,clip(c['title'],18,w-37,True),18,INK,True)
        if k=='checks':
            flags=c['flags'];n=len(flags)
            if n:
                step=(w-40)/n
                for i,f in enumerate(flags):
                    a=20+i*step
                    d.rounded_rectangle((a,91,a+max(1,step-4),99),4,fill={'1':'#52b693','2':'#e78360'}.get(f,'#dce6f3'))
            for i,s in enumerate(lines[:3]): label(d,19,126+i*28,clip(s,14,w-36),14,MUTED)
        else:
            for i,s in enumerate(lines[:max(1,(h-91)//27+1)]):
                yy=95+i*27
                if yy>h-19:break
                label(d,19,yy,clip(s,14,w-36),14,MUTED)
    base.paste(card,(PAD,PAD))
    return base

def connector(a,b):
    x,y,w,h=a;u,v,r,t=b
    x+=w/2;y+=h/2;u+=r/2;v+=t/2
    if abs(x-u)>=abs(y-v):
        sign=1 if u>x else -1
        x+=sign*w/2;u-=sign*r/2
        a1,a2=(x+(u-x)*.48,y),(u-(u-x)*.48,v)
    else:
        sign=1 if v>y else -1
        y+=sign*h/2;v-=sign*t/2
        a1,a2=(x,y+(v-y)*.48),(u,v-(v-y)*.48)
    return [tuple(round((1-j/32)**3*p+3*(1-j/32)**2*(j/32)*p1+3*(1-j/32)*(j/32)**2*p2+(j/32)**3*q)
             for p,p1,p2,q in zip((x,y),a1,a2,(u,v))) for j in range(33)]

@lru_cache(4)
def dots(w,h,step):
    img=Image.new('RGB',(w+step,h+step),BG)
    d=ImageDraw.Draw(img)
    for y in range(0,h+step,step):
        for x in range(0,w+step,step):d.rectangle((x,y,x+1,y+1),fill='#d4deeb')
    return img
def inside(box,x,y):
    a,b,w,h=box
    return a<=x<a+w and b<=y<b+h

def icon(d,name,x,y,c):
    # Compact stroke icons in the floating tools
    def line(*points): d.line([(x+a,y+b) for a,b in points],fill=c,width=2,joint='curve')
    def rect(a,b,r,t):d.rounded_rectangle((x+a,y+b,x+r,y+t),2,outline=c,width=2)
    def circle(a,b,r):d.ellipse((x+a-r,y+b-r,x+a+r,y+b+r),outline=c,width=2)
    if name=='pick':d.polygon([(x-7,y-9),(x+8,y+2),(x+1,y+3),(x-3,y+10)],fill=c)
    elif name=='note':
        rect(-8,-8,8,8);line((1,8),(1,1),(8,1));line((-4,-3),(3,-3))
    elif name=='image':
        rect(-9,-7,9,7);circle(4,-2,1);line((-7,4),(-3,0),(0,3),(2,1),(7,6))
    elif name=='link':
        circle(-6,6,3);circle(6,-6,3);line((-4,4),(-4,-1),(4,-1),(4,-4))
    elif name=='search':circle(-2,-2,6);line((3,3),(8,8))
    elif name=='refresh':
        d.arc((x-7,y-7,x+7,y+7),-41,245,fill=c,width=2);line((0,-2),(-5,-6),(-2,-10))
    elif name=='home':
        circle(0,0,7);circle(0,0,2)
        for i in (-1,1):line((i*6,0),(i*10,0));line((0,i*6),(0,i*10))
    elif name in ('undo','redo'):
        s=-1 if name=='redo' else 1
        line((-2*s,-7),(-8*s,-1),(-2*s,5));line((-8*s,-1),(2*s,-1),(7*s,4),(7*s,7))
    elif name in ('minus','plus'):
        line((-6,0),(6,0))
        if name=='plus':line((0,-6),(0,6))

@lru_cache(128)
def _control_text(s,n,col,b,anchor):
    # Keep small labels only, never cache the full window for a toolbar.
    left,top,right,bottom=font(n,b).getbbox(s,anchor=anchor)
    tag=Image.new('RGBA',(right-left+4,bottom-top+4))
    label(ImageDraw.Draw(tag),2-left,2-top,s,n,col,b,anchor)
    return tag,left-2,top-2


def controls(img,mode,scale,hint,undo,redo,hover=''):
    def label(d,x,y,s,n=14,col=INK,b=False,anchor='lm'):
        tag,left,top=_control_text(s,n,col,b,anchor)
        img.paste(tag,(round(x)+left,round(y)+top),tag)
    w,h=img.size
    actions={}
    def block(x,y,width,height=46):
        p=panel(width,height,r=13)
        img.paste(p,(x-PAD,y-PAD),p)
    d=ImageDraw.Draw(img)
    compact=w<1024
    block(18,16,182 if compact else 232)
    d.rounded_rectangle((28,24,58,54),8,fill=BLUE)
    for j in (5,0,-5):
        d.polygon([(43,32+j),(53,37+j),(43,42+j),(33,37+j)],fill='#ffffff' if j<0 else '#b1d1ff',outline=BLUE)
    label(d,69,38,'来自深渊',16,INK,True)
    label(d,151,39,'0.8' if compact else '设计全貌  0.8',12,MUTED)
    def btn(name,x,y,ww,s='',active=False,enabled=True):
        actions[name]=(x,y,ww,34)
        if active or hover==name:d.rounded_rectangle((x,y,x+ww-1,y+34),8,fill='#e8efff' if active else '#f1f4fa')
        color=(BLUE if active else '#32496a') if enabled else '#abb8ce'
        if name in ('fit','percent'):label(d,x+ww//2,y+16,s,13,color,False,'mm')
        else:
            icon(d,name,x+17 if s else x+ww//2,y+17,color)
            if s:label(d,x+33,y+16,s,14,color,True)
    widths=[37,39,39,39,37,37] if compact else [42,82,82,82,40,40]
    total=sum(widths)+22
    x=(w-total)//2
    block(x,16,total);x+=6
    for i,(name,txt) in enumerate(zip(('pick','note','image','link','undo','redo'),('','便签','图片','连线','',''))):
        if i==4:
            d.line((x+4,28,x+4,50),fill=STROKE);x+=10
        btn(name,x,22,widths[i],'' if compact else txt,mode==name,undo if name=='undo' else redo if name=='redo' else True)
        x+=widths[i]
    width=124 if compact else 232
    x=w-18-width
    block(x,16,width)
    for i,(name,txt) in enumerate(zip(('home','search','refresh'),('当前','定位','刷新'))):
        btn(name,x+5+i*(38 if compact else 74),22,38 if compact else 74,'' if compact else txt)
    x=w-221; y=h-60
    block(x,y,203,44)
    btn('minus',x+4,y+5,36);btn('percent',x+40,y+5,57,f'{scale:.0%}')
    btn('plus',x+98,y+5,36);btn('fit',x+136,y+5,62,'全貌')
    nav=[('world','世界'),('systems','玩法'),('input','交互'),('art','美术'),('future','分镜'),
         ('archive','主线'),('gallery','界面'),('review','塔' if compact else '射击塔'),('studio','创作区')]
    step=46 if compact else 67
    nav.append(('library','成果库'))
    width=step*len(nav)+30
    block(18,h-60,width,44)
    x=25
    for key,title in nav:
        ww=step
        actions[key]=(x,h-55,ww,34)
        if hover==key:d.rounded_rectangle((x,h-55,x+ww-1,h-21),8,fill='#e8efff')
        label(d,x+ww/2,h-39,title,13 if compact else 14,BLUE if key=='studio' else '#32496a',True,'mm')
        x+=ww
    span=w-width-290
    if span>135:
        n=13
        hint=clip(hint,n,span-24)
        ww=round(font(n).getlength(hint))+24
        x=round(40+width+(span-ww)/2)
        block(x,h-55,ww,36)
        label(d,x+ww/2,h-38,hint,n,'#4b6180',anchor='mm')
    return actions
