from pathlib import Path
from functools import lru_cache
import os, re, sys, math, json, shutil
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.pagesizes import A4
from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

folder=Path('work')
out=folder/'tmp'/'pdfs'
out.mkdir(parents=True,exist_ok=True)
source=(folder/'report.md').read_text('utf-8')
sections=re.split(r'(?m)^## (\d\d)　([^\n]+)\n',source)
title=source.splitlines()[0][2:].strip()
pages=[(int(n),heading,txt) for n,heading,txt in zip(sections[1::3],sections[2::3],sections[3::3])]
W,H=A4
L=41.5
R=W-L
X=R-L
for ref,ff in [('C','msyh.ttc'),('B','msyhbd.ttc'),('D','Deng.ttf'),('DB','Dengb.ttf'),('E','segoeui.ttf'),('EB','segoeuib.ttf')]:
 pdfmetrics.registerFont(TTFont(ref,'C:/Windows/Fonts/'+ff))
ink='#153339'
body='#23363E'
accent='#00746E'
teal='#086461'
quiet='#4A646D'
rule='#C9DBDC'
panel='#E9F5F2'
linkcol='#005E86'
navy='#1A4146'
white='#FFFFFF'
c=None
def fill(hex): c.setFillColor(HexColor(hex))
def rect(x,y,w,h,color):
 fill(color);c.rect(x,H-y-h,w,h,stroke=0,fill=1)
def line(x,y,x2,y2,color,width=0.6):
 c.setLineWidth(width);c.setStrokeColor(HexColor(color));c.line(x,H-y,x2,H-y2)
def label(x,y,s,f='C',sz=10,co=ink,align='l'):
 c.setFont(f,sz);fill(co)
 a={'l':c.drawString,'r':c.drawRightString,'c':c.drawCentredString}[align]
 a(x,H-y,s)
@lru_cache(None)
def width(s,font,sz): return pdfmetrics.stringWidth(s,font,sz)
def click(x,base,w,sz,url):
 c.linkURL(url,(x,H-base-2.8,x+w,H-base+sz),relative=0,thickness=0)
def jump(x,y,w,h,n):
 c.linkRect('转到第 %d 页'%n, 'y3-%d'%n, (x,H-y-h,x+w,H-y),relative=0,thickness=0)
special=re.compile(r'\*\*([^*]+?)\*\*|\[([^\]]+)\]\(([^)]+)\)')
chunk=re.compile(r'[0-9]{1,2}:[0-9]{2}:[0-9]{2}(?:[.][0-9]+)?|[0-9]+(?:–[0-9]+)+|[A-Za-z0-9]+(?:[._-][A-Za-z0-9]+)*(?:[%])?|.',re.S)
def formatted(s):
 j=0
 for m in special.finditer(s):
  if j<m.start():yield s[j:m.start()],False,None
  yield m.group(1) or m.group(2),bool(m.group(1)),m.group(3)
  j=m.end()
 if j<len(s):yield s[j:],False,None
nonstart='，。！：？；、）】」》％·－…’”〉,!?)]}./-%'
nonend='“‘（《【「〈([/→'
def rows(s,ww,sz,bold=False):
 atoms=[]
 for ss,b,url in formatted(s):
  f='B' if bold or b else 'C'
  for t in chunk.findall(ss):
   if width(t,f,sz)>ww-2: bits=list(t)
   else:bits=[t]
   for a in bits:
    atoms.append((a,f,url,width(a,f,sz)))
 lines=[]
 i=0
 while i<len(atoms):
  while i<len(atoms) and atoms[i][0]==' ':i+=1
  if i>=len(atoms): break
  j=i; w=0
  while j<len(atoms) and w+atoms[j][3]<=ww+0.06:
   w+=atoms[j][3];j+=1
  if j==i: j+=1
  if j<len(atoms):
   while j>i+1 and (atoms[j][0] in nonstart or atoms[j-1][0] in nonend): j-=1
   if j>i+1 and atoms[j-1][0]==' ': j-=1
   if j>i+1 and len(atoms)-j<=2 and sum(a[3] for a in atoms[j:]) < sz*2.3:
    q=j
    while q>i+1 and sum(a[3] for a in atoms[q:]) < sz*4.2:q-=1
    if sum(a[3] for a in atoms[q:])<ww and atoms[q][0] not in nonstart: j=q
  r=atoms[i:j]
  while r and r[-1][0]==' ':r.pop()
  if r: lines.append(r)
  i=j
 return lines
def drawrows(rs,x,y,sz,lead,co=body):
 for row in rs:
  parts=[]
  for ch,font,url,dx in row:
   if parts and (font,url)==tuple(parts[-1][1:3]):
    parts[-1][0]+=ch;parts[-1][3]+=dx
   else: parts.append([ch,font,url,dx])
  xx=x
  for ss,font,url,dx in parts:
   base=y+sz
   label(xx,base,ss,font,sz,linkcol if url else co)
   if url:
    click(xx,base,dx,sz,url)
    line(xx,base+1.6,xx+dx,base+1.6,'#77ABB9',0.4)
   xx+=dx
  y+=lead

def content(txt):
 b=[]
 for raw in re.split(r'\n\s*\n',txt.strip()):
  s=raw.strip()
  if not s:continue
  if s.startswith('> '): b.append(('note',s[2:]))
  elif s.startswith('### '): b.append(('h',s[4:]))
  elif s.startswith('|'):
   mat=[[u.strip() for u in ln.strip().strip('|').split('|')] for ln in s.splitlines()]
   assert all(len(a)==len(mat[0]) for a in mat)
   b.append(('table',mat[:1]+mat[2:]))
  elif s.startswith('*') and not s.startswith('**') and s.endswith('*'):b.append(('sources',s[1:-1]))
  else:b.append(('p',s))
 return b
COLS={(1,0):[.205,.400,.395],(2,0):[.145,.36,.495],(3,0):[.325,.17,.505],(3,1):[.20,.40,.40],(4,0):[.193,.439,.368],(5,0):[.222,.339,.439],(6,0):[.224,.364,.412],(6,1):[.269,.375,.356],(7,0):[.181,.819],(8,0):[.216,.378,.406],(9,0):[.184,.278,.538],(10,0):[.29,.71],(11,0):[.20,.35,.45],(12,0):[.239,.761],(13,0):[.228,.382,.390]}
def parse(n,txt):
 b=content(txt)
 if n==1: b.insert(1,('flow',None))
 if n==3: b.insert(2,('bar',None))
 if n==5: b.insert(next(i for i,a in enumerate(b) if a[0]=='h' and a[1].startswith('最小'))+1,('diagram',None))
 if n==13: b.insert(len(b)-1,('cost',None))
 return b
def layout(n,b,base,spacing=1.0):
 specs=[]
 table=0
 for k,v in b:
  if k in ('note','h','p','sources'):
   sz,lh,indent,before,after={
    'note':(base+.55,1.59,14,0,10.5),
    'h':(base+2,1.28,0,4.5,4.8),
    'p':(base,1.58,0,0,7.25),
    'sources':(max(8.6,base-1.75),1.50,0,4,0)
   }[k]
   if n>=14:
    if k=='h':after=2.7;before=3.1
    if k=='p':lh=1.46;after=5.8
   lead=sz*lh*spacing
   rr=rows(v,X-indent*2,sz,k=='h')
   pad={'note':9.0,'sources':7.9}.get(k,0)
   slots=len(rr)*lead+(2*pad if k=='note' else pad)-(lead-sz)*.45
   specs.append((k,before*spacing,after*spacing,slots,(rr,sz,lead,indent,pad)))
  elif k=='table':
   ratios=COLS[(n,table)]
   ww=[r*X for r in ratios]
   assert abs(sum(ww)-X)<.005
   table+=1
   t=[]
   fz=base-.84
   px=8.1
   for i,row in enumerate(v):
    sz=fz if i else fz-.06
    lead=sz*(1.47 if i else 1.38)*spacing
    rr=[rows(a,w-2*px,sz,i==0 or j==0) for j,(w,a) in enumerate(zip(ww,row))]
    py=(5.6 if i else 5.3)*spacing
    height=max(len(ar) for ar in rr)*lead+py*2-(lead-sz)*.36
    t.append((sz,lead,rr,height,py))
   specs.append((k,.5,8.6*spacing,sum(q[3] for q in t),(ww,t,px)))
  else:
   specs.append((k,0,6.5,{'flow':36,'bar':18,'diagram':62,'cost':47}[k],None))
 return specs
def hgt(specs):return sum(sum(d[1:4]) for d in specs)


def path_arrow(x0,y0,x1,y1,col):
 line(x0,y0,x1,y1,col,1.1)
 line(x1-3,y1-2.7,x1,y1,col,1.1);line(x1-3,y1+2.7,x1,y1,col,1.1)
def visual(k,y):
 if k=='flow':
  cells=[('你定方向',2),('分头制作',5),('同版集成',7),('独立复核',8),('你来试玩',12)]
  w=(X-4*22)/5
  for i,(t,n) in enumerate(cells):
   p=L+(w+22)*i; shaded=i in (0,4)
   rect(p,y+2,w,29,panel if shaded else '#EDF2F4')
   label(p+w*.5,y+21,t,'B',10.4,teal if shaded else ink,'c')
   if i<4: path_arrow(p+w+4,y+16.5,p+w+17,y+16.5,'#669895')
   jump(p,y+1,w,31,n)
 if k=='bar':
  x=L
  for i,(v,color,txt) in enumerate([(565.824,'#D8E5E8','0–1 路    20.0%'),(1086.58,'#479892','2–3 路    38.5%'),(1170.684,'#14645F','4 路    41.5%')]):
   dx=X*v/2823.088
   rect(x,y,dx-1,18,color)
   label(x+dx/2,y+12.7,txt,'B',9.1,ink if not i else white,'c')
   x+=dx
 if k=='diagram':
  def node(x,y,w,h,t,dark=False):
   rect(x,y,w,h,navy if dark else panel);label(x+w/2,y+h/2+3.65,t,'B',10.0,white if dark else teal,'c')
  a=L
  mid=y+29
  node(a,y+13,75,32,'总控定要求',True)
  node(a+103,y+1,127,24,'甲   攻击与命中')
  node(a+103,y+33,127,24,'乙   进阶与换模')
  node(a+259,y+13,107,32,'一位集成者',True)
  node(a+398,y+13,X-398,32,'同版独立验收')
  col='#508C89'
  line(a+75,mid,a+88,mid,col,1)
  for off in [-16,16]:
   line(a+88,mid,a+88,mid+off,col,1);path_arrow(a+88,mid+off,a+100,mid+off,col)
   line(a+230,mid+off,a+244,mid+off,col,1);line(a+244,mid+off,a+244,mid,col,1)
  path_arrow(a+244,mid,a+256,mid,col);path_arrow(a+366,mid,a+395,mid,col)
 if k=='cost':
  label(L,y+10,'理想耗时占比','B',10,ink)
  label(L,y+26,'假设串行占 60%','C',9,quiet)
  label(L,y+40,'不含额外协调成本','C',9,quiet)
  for j,(t,m) in enumerate([('一人',1),('三路',3),('十路',10)]):
   yy=y+j*15
   label(L+107,yy+10,t,'B',9.3,quiet)
   dx=X-192; x=L+139
   rect(x,yy+2,dx,9,'#E9EFF0');rect(x,yy+2,dx*.6,9,'#2C5B61');rect(x+dx*.6,yy+2,dx*.4/m,9,'#41A19B')
   label(R,yy+10,('%d%%'%round((.6+.4/m)*100)),'EB',10,ink,'r')
def drawtable(data,y):
 ww,tt,px=data
 sy=y
 for i,(sz,lead,rr,h,py) in enumerate(tt):
  rect(L,y,X,h,navy if i==0 else (white if i%2 else '#F0F6F6'))
  xx=L
  for j,(w,ar) in enumerate(zip(ww,rr)):
   start=y+(h-(len(ar)*lead-(lead-sz)*.36))/2.
   drawrows(ar,xx+px,start,sz,lead,white if not i else (teal if not j else body))
   xx+=w
   if j+1<len(ww):line(xx,y,xx,y+h,rule if i else '#45686B',.36)
  y+=h
  if i:line(L,y,R,y,rule,.46)
 line(L,sy+tt[0][3],L,y,rule,.38);line(R,sy+tt[0][3],R,y,rule,.38)

category=['','决策摘要','制作人视角','历史用时','交接复盘','分工方案','试验选型','首轮验证','增量交接','美术与玩法','战斗与事件','工程集成','产品迁移','效率评估','查证路径','查证路径']
def page_shell(n,h):
 c.bookmarkPage('y3-%d'%n)
 c.addOutlineEntry('%02d  %s'%(n,h),'y3-%d'%n,level=0,closed=False)
 for j,hh in enumerate([6.4,11,8.6]):
  rect(L+4.7*j,31-hh,3.1,hh,accent if j!=1 else ink)
 if n==1:
  label(L+20,31,'来自深渊     /     游戏制作决策','B',9.7,teal)
 else:
  label(L+20,31,title,'B',9.6,teal)
 label(R,31,'2026.12.17      /      '+category[n],'C',9.2,quiet,'r')
 line(L,42,R,42,rule,.8)
 if n==1:
  label(L,76,title,'B',25.7,ink)
  label(L,106,h,'B',16,accent)
  label(R,105,'01    /    15','EB',10.4,quiet,'r')
 else:
  label(L,80,'%02d'%n,'EB',22,accent)
  line(L+37,60,L+37,82,rule,1.25)
  label(L+49,80,h,'B',20.2 if len(h)>18 else 21.3,ink)
 pos=H-42
 line(L,pos,R,pos,rule,.6)
 label(L,pos+16,'只读调研     /     未启动制作或实测','C',8.6,quiet)
 if n>1:
  label(R-68,pos+16,'返回摘要','C',8.7,quiet,'r')
  jump(R-113,pos+3,47,17,1)
 label(R,pos+16,'%02d   /   %02d'%(n,len(pages)),'EB',9.4,teal,'r')
def page(n,h,s):
 page_shell(n,h)
 b=parse(n,s)
 start=123 if n==1 else 98
 bottom=H-55
 budget=bottom-start
 fontsize=12.25 if n<14 else 11.32
 while fontsize>9.4:
  specs=layout(n,b,fontsize,1.0)
  if hgt(specs)<=budget-5:break
  fontsize=round(fontsize-.08,2)
 space=1
 for percent in range(110,96,-1):
  space=percent/100
  specs=layout(n,b,fontsize,space)
  if hgt(specs)<=budget-3:break
 total=hgt(specs)
 assert total<=budget,(n,fontsize,total,budget)
 gap=budget-total
 extra=min(5, gap/(max(len(specs)-1,1)))
 print(f'{n:02d}   size {fontsize:05.2f}   space {space:4.2f}  used {total:.1f}  flex {gap:.1f}  bottomfree {gap-extra*(len(specs)-1):.1f}  {h}')
 y=start
 for j,(k,before,after,slots,data) in enumerate(specs):
  y+=before
  if k=='sources':y=bottom-slots
  if k in ('note','p','h','sources'):
   rr,sz,lead,indent,pad=data
   if k=='note':
    rect(L,y,X,slots,panel);rect(L,y,3.2,slots,accent)
   if k=='sources':
    line(L,y,R,y,rule,.54)
   drawrows(rr,L+indent,y+pad,sz,lead,{'p':body,'h':ink,'note':teal,'sources':quiet}[k])
  elif k=='table':drawtable(data,y)
  else:visual(k,y)
  y+=after+slots+(extra if j<len(specs)-1 else 0)
 c.showPage()
if __name__=='__main__':
 c=Canvas(str(out/'book.pdf'),pagesize=A4,pageCompression=1)
 c.setAuthor('Codex')
 c.setTitle(title)
 c.setSubject('《来自深渊》 · 生产方法、最小验证与扩量决策')
 c.setCreator('Codex · Y3 编辑器与生产流程研究')
 c.showOutline()
 for n,h,s in pages:page(n,h,s)
 c.save()

