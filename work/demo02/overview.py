"""Render the project status sheet from its version list. No game assets used."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from functools import lru_cache
import math,random
out = Path(__file__).resolve().parents[2]/"outputs"
S,W,H=2,1840,1260
im=Image.new('RGB',(W*S,H*S),'#111C22')
d=ImageDraw.Draw(im)
bg='#111C22'; deep='#0D171C'; text='#F2EDDA'; muted='#B7C6C6'; grey='#8FA7AB'
gold='#E8BD76'; brass='#887352'; green='#72DDC5'; line='#364A50'; faint='#22343B'; red='#F58065'
def box(b):return tuple(round(a*S) for a in b)
def rect(x,y,r,b,c,stroke=None,w=1):
    d.rectangle(box((x,y,r,b)),fill=c,outline=stroke,width=w*S)
def seg(P,c=line,w=1):
    d.line([box(i) for i in P],fill=c,width=round(S*w),joint='curve')
def poly(P,c):
    d.polygon([box(i) for i in P],fill=c)
def ring(x,y,r,c,fill=None,w=1):
    d.ellipse(box((x-r,y-r,x+r,y+r)),fill=fill,outline=c,width=round(w*S))
def diamond(x,y,r,c):
    poly([(x-r,y),(x,y-r),(x+r,y),(x,y+r)],c)
def spot(x,y):
    poly([(x+10,y-8),(x+4,y+10),(x,y+2),(x-10,y-2)],green)
@lru_cache(None)
def font(size,f):
    fs={'r':'msyh.ttc','b':'msyhbd.ttc','s':'NotoSerifSC-VF.ttf','n':'bahnschrift.ttf','en':'georgia.ttf'}
    t=ImageFont.truetype('C:/Windows/Fonts/'+fs[f],round(size*S))
    if f=='s':t.set_variation_by_axes([700])
    return t
def label(x,y,s,sz=25,c=text,f='r',align='l',space=0,cap=None):
    ft=font(sz,f)
    wi=sum(ft.getlength(k)/S for k in s)+space*(len(s)-1) if space else ft.getlength(s)/S
    if cap: assert wi<=cap,(s,wi,cap)
    x=x-(wi if align=='r' else wi/2 if align=='c' else 0)
    assert x>=0 and x+wi<W-1,(x,s,wi)
    if space:
        for k in s:
            d.text(box((x,y)),k,fill=c,font=ft,anchor="lm")
            x+=ft.getlength(k)/S+space
    else:d.text(box((x,y)),s,fill=c,font=ft,anchor="lm")
def check(x,y,size=10,c=green):
    seg([(x-size,y),(x-size*.24,y+size*.72),(x+size,y-size*.69)],c,3)
def corner(x,y,sx,sy,ln=15,color=brass):
    seg([(x,y+ln*sy),(x,y),(x+ln*sx,y)],color,2)
def arrow(x,y,l,c):
    seg([(x,y),(x+l,y)],c,2)
    seg([(x+l-9,y-7),(x+l,y),(x+l-9,y+7)],c,2)
def contours():
    # Subdued, non-geographic header linework.
    for i in range(22):
        path=[]
        for x in range(770,W,4):
            y=3+i*10+22*math.sin(x*.013+i*.06)+9*math.sin(x*.021+i*.095)+6*math.sin(x*.034-i*.027)
            if 10<y<183:path.append((x,y))
            elif path:
                if len(path)>1:seg(path,'#1A2B31',.8)
                path=[]
        if len(path)>1:seg(path,'#1A2B31',.8)
rect(0,0,W,7,gold);rect(0,8,W,198,deep)
contours()
# Layered descent emblem
seg([(61,67),(95,45),(129,67),(95,122),(61,67)],gold,2)
poly([(67,65),(95,78),(123,65),(95,92)],gold)
poly([(81,62),(95,52),(109,62),(95,68)],green)
poly([(85,91),(95,97),(105,91),(95,111)],gold)
label(154,79,'来自深渊',57,text,'s',space=5)
seg([(447,53),(447,108)],brass,2)
label(480,81,'版本总览',39,gold,'s',space=4)
label(65,151,'最小 1.0 目标',25,gold,'b')
label(257,151,'两人选址筑防，遇袭时能赶去支援，最后合力击败「裂篱」。',26,muted,'r')
label(1774,66,'当前   DEMO 02     /     候选   DEMO 03',25,text,'b','r')
label(1774,120,'03  选址与第一段墙     ·     推荐 High',25,gold,'r','r')
seg([(60,198),(1780,198)],brass,1.5);diamond(60,198,5,gold);diamond(1780,198,5,gold)
# Main chronology
xline=1060
seg([(xline,236),(xline,1133)],line)
label(64,257,'从空地到双人短局',35,text,'s',space=2)
label(1005,260,'每版只加一个主要变化',23,grey,'r','r')
seg([(62,306),(1010,306)],line)
rows=[
('01','空地战斗','已交付','走位、锁定、撤退。巨蝎会先手，战斗结束能重开。'),
('02','自由镜头与界面','待试玩','人可以留在原地，镜头先去看路，回头还能点准钳尖。'),
('03','选址与第一段墙','待做','带一段墙的材料落脚。换个墙位，怪物的路线会变吗？'),
('04','第一笔投入','待做','拿到首波资源后，选择加固营地，或强化下潜者。'),
('05','两家互援','待做','两人分建或合建。队友遇袭，我来得及赶过去吗？'),
('06','救人和重建','待做','有人活着就能救援、重建。全员阵亡才判失败。'),
('1.0','首领与共同胜负','目标','看懂冲撞预兆，守住缺口，合力击败「裂篱」。')]
for i,(num,head,state,desc) in enumerate(rows):
    y=310+i*117
    cl=[green,gold,grey,grey,grey,grey,gold][i]
    if i==1:
        rect(63,y+2,1010,y+113,'#2B2B26')
        rect(63,y+2,68,y+113,gold)
    if i<6: seg([(103,y+65),(103,y+169)],'#536560' if not i else '#40565C',2)
    if i==0:
        ring(103,y+56,18,green,'#183C38',2)
        check(103,y+56,9)
    elif i==1:
        diamond(103,y+56,19,gold);diamond(103,y+56,15,'#2B2B26')
        poly([(99,y+48),(99,y+64),(110,y+56)],gold)
    elif i==6:
        diamond(103,y+56,13,brass);diamond(103,y+56,10,bg);diamond(103,y+56,4,gold)
    else:
        ring(103,y+56,10,'#678086',bg,2)
    label(149,y+58,num,39,cl,'n')
    label(237,y+34,head,29,cl if i<2 else text,'b')
    label(237,y+79,desc,24,muted if i!=1 else text,'r',cap=766)
    label(977,y+35,state,23,cl,'b','r')
    if i<6:seg([(144,y+116),(1010,y+116)],line if i>1 else '#4C4C40')
# Camera schematic
L=1113
label(L,256,'空地怎么看',35,text,'s',space=2)
label(1776,260,'02  移镜示意',23,gold,'r','r')
seg([(L,306),(1778,306)],line)
mx,my,n=L,338,321
rect(mx,my,mx+n,my+n,'#1B3433','#7F9883',1)
for i in range(1,10):
    seg([(mx+n*i/10,my),(mx+n*i/10,my+n)],'#284440')
    seg([(mx,my+n*i/10),(mx+n,my+n*i/10)],'#284440')
for i,j in [(0,0),(1,0),(0,1),(1,1)]:corner(mx+n*i,my+n*j,1-i*2,1-j*2,15,gold)
# Map zoomed to the current commandable area only. Coordinates from Demo01 at instant release.
mapxy=lambda x,y:(mx+n*(.5+x/7000),my+n*(.5+y/7000))
a,b=mapxy(-260,105);u,v=mapxy(260,-105)
ring(a,b,16,'#487668',None,1.5)
spot(a,b); diamond(u,v,8,red)
r,t=mx+99,my+126
for xt,yt,dx,dy in [(r,t,1,1),(r+118,t,-1,1),(r,t+69,1,-1),(r+118,t+69,-1,-1)]:
    corner(xt,yt,dx,dy,13,'#A5BBB0')
rx,ry=mx+169,my+46
rect(rx,ry,rx+122,ry+70,'#244543',gold,2)
seg([(rx+51,ry+35),(rx+71,ry+35)],gold,1.5)
seg([(rx+61,ry+25),(rx+61,ry+45)],gold,1.5)
for i in range(0,18,2):
    q=i/18; z=(i+1.12)/18
    def at(q):return (mx+223+q*8+13*math.sin(q*math.pi),my+170-q*47)
    seg([at(q),at(z)],gold,2)
seg([(mx+231,my+132),(mx+231,my+123),(mx+240,my+126)],gold,2)
label(mx+14,my+23,'看远处',20,gold,'b')
label(mx+15,my+294,'角色留在原地',20,muted,'r')
zx=1474
spot(zx+9,366);label(zx+39,366,'下潜者',24,text,'b')
diamond(zx+9,419,8,red);label(zx+39,419,'放出的巨蝎',24,text,'r')
rect(zx,465,zx+19,478,None,gold,2);label(zx+39,471,'移开后的视野',24,text,'r')
seg([(zx,507),(1778,507)],line)
label(zx,548,'先把镜头移到远处。',22,muted)
label(zx,588,'双击 F1 回到角色，',22,muted)
label(zx,628,'随后仍能自由移开。',22,muted)
label(L,698,'图示为当前可移动区域。没有基地、道路或资源点。',22,grey,cap=666)
seg([(L,744),(1778,744)],line)
label(L,792,'02  试玩清单',33,text,'s')
label(1778,794,'待手测',22,gold,'r','r')
tests=['鼠标推边、中键拖动，松手不拉回。','左键点小地图只移镜，人物不跟走。','双按 F1 回中，再移镜仍能看远处。','移镜后点钳能打，点钳外能撤。','按钮能看全、能点，不会穿透到地面。']
for i,s in enumerate(tests):
    ty=859+i*58
    rect(L+2,ty-10,L+22,ty+10,None,'#80989B',2)
    label(L+44,ty,s,24,muted,cap=615)
rect(0,1154,W,H,deep)
seg([(62,1154),(1778,1154)],brass,1.5)
diamond(76,1205,7,gold);label(105,1205,'02  已交付',24,gold,'b')
label(316,1205,'战斗与重开已实测。移镜修正后待试玩，请试拖动、回中和点钳。',24,muted)
label(1775,1205,'单人训练场   /   尚未联机',23,grey,'r','r')
im.resize((W,H),Image.Resampling.LANCZOS).save(out/'来自深渊-版本总览.png')
print(W,H)

