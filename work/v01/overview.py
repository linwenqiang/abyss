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
label(1774,66,'当前   DEMO 03.3.0    /    单人试玩',25,text,'b','r')
label(1774,120,'下一步  复核反馈     ·     推荐 High',25,gold,'r','r')
seg([(60,198),(1780,198)],brass,1.5);diamond(60,198,5,gold);diamond(1780,198,5,gold)
# Main chronology
xline=1060
seg([(xline,236),(xline,1133)],line)
label(64,257,'从空地到双人短局',35,text,'s',space=2)
label(1005,260,'每版只加一个主要变化',23,grey,'r','r')
seg([(62,306),(1010,306)],line)
rows=[
('01','空地战斗','已交付','走位、锁定、撤退。巨蝎会先手，战斗结束能重开。'),
('02','自由镜头与调参','待复测','F8 实时调节并自动保存。F1 双按回中，按住跟随。'),
('03','木墙与巨蝎','待试玩','03.3.0   固定东侧来敌，换墙向比较首伤和撤退机会。'),
('04','据点后续','待做','等直墙试玩反馈，再排射击塔、采集和完整怪潮。'),
('05','两家互援','待做','两人分建或合建。队友遇袭，我来得及赶过去吗？'),
('06','救人和重建','待做','有人活着就能救援、重建。全员阵亡才判失败。'),
('1.0','首领与共同胜负','目标','看懂冲撞预兆，守住缺口，合力击败「裂篱」。')]
for i,(num,head,state,desc) in enumerate(rows):
    y=310+i*117
    cl=[green,gold,gold,grey,grey,grey,gold][i]
    if i==2:
        rect(63,y+2,1010,y+113,'#2B2B26')
        rect(63,y+2,68,y+113,gold)
    if i<6: seg([(103,y+65),(103,y+169)],'#536560' if not i else '#40565C',2)
    if i==0:
        ring(103,y+56,18,green,'#183C38',2)
        check(103,y+56,9)
    elif i==2:
        diamond(103,y+56,19,gold);diamond(103,y+56,15,'#2B2B26')
        poly([(99,y+48),(99,y+64),(110,y+56)],gold)
    elif i==6:
        diamond(103,y+56,13,brass);diamond(103,y+56,10,bg);diamond(103,y+56,4,gold)
    else:
        ring(103,y+56,10,'#678086',bg,2)
    label(149,y+58,num,39,cl,'n')
    label(237,y+34,head,29,cl if i<3 else text,'b')
    label(237,y+79,desc,24,muted if i!=2 else text,'r',cap=766)
    label(977,y+35,state,23,cl,'b','r')
    if i<6:seg([(144,y+116),(1010,y+116)],line if i>1 else '#4C4C40')
# Camera schematic
L=1113
label(L,256,'本版先试什么',35,text,'s',space=2)
label(1776,260,'03.3.0',23,gold,'r','r')
seg([(L,306),(1778,306)],line)
for i,(key,title,desc) in enumerate([
 ('1/3','选一只或三只','Esc 收起清单，空格开始，30 秒后从东侧来。'),
 ('B','逐节筑墙','Q 选墙，绿色落位。走近后施工 2 秒。'),
 ('T','换一个方向','首节左键前转向。R 重开后试相同节数。')]):
    y=334+125*i
    rect(L,y,L+75,y+73,'#23393E',brass,1)
    label(L+38,y+36,key,29,gold,'b','c')
    label(L+103,y+14,title,25,text,'b')
    label(L+103,y+57,desc,22,muted,'r',cap=559)
label(L,704,'回到起点等怪，比较首伤时间、退路和生存结果。',22,grey,cap=666)
seg([(L,744),(1778,744)],line)
label(L,792,'F7  局内反馈',33,text,'s')
label(1778,794,'待手测',22,gold,'r','r')
tests=['Esc 收起，1 或 3，空格  ·  30 秒后从东侧来敌', 'B → Q，左键点绿色格  ·  走近施工，完工才扣 1 木', 'R 重开，首节按 T 换向  ·  接两端，比较绕路与首伤', '选 3 开局，右键点指定怪  ·  三只主动追，死一只继续', '战中 B 建造，右键取消  ·  施工时仍受击，取消不扣木', '连按 R 后再空格开始  ·  满血 5 木，无旧墙旧怪']
for i,s in enumerate(tests):
    ty=845+i*51
    rect(L+2,ty-10,L+22,ty+10,None,'#80989B',2)
    label(L+44,ty,s,20,muted,cap=615)
rect(0,1154,W,H,deep)
seg([(62,1154),(1778,1154)],brass,1.5)
diamond(76,1205,7,gold);label(105,1205,'03.3.0  已交付',24,gold,'b')
label(346,1205,'每项点通过或未通过，再点已选项撤销。重开保留。',24,muted)
label(1775,1205,'V0.1 首环   /   单人一批',23,grey,'r','r')
im.resize((W,H),Image.Resampling.LANCZOS).save(out/'来自深渊-版本总览.png')
print(W,H)

