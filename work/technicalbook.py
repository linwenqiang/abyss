from pathlib import Path
from functools import lru_cache
import os, re, sys, math, json, shutil
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.pagesizes import A4
from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

folder=Path('work')
out=folder/'tmp'/'tech'
out.mkdir(parents=True,exist_ok=True)
source=(folder/'technical.md').read_text('utf-8')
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
nonend='“‘（《【「〈([→'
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
  if s.startswith('!['):b.append(('picture',s))
  elif s.startswith('> '): b.append(('note',s[2:]))
  elif s.startswith('### '): b.append(('h',s[4:]))
  elif s.startswith('|'):
   mat=[[u.strip() for u in ln.strip().strip('|').split('|')] for ln in s.splitlines()]
   assert all(len(a)==len(mat[0]) for a in mat)
   b.append(('table',mat[:1]+mat[2:]))
  elif s.startswith('*') and not s.startswith('**') and s.endswith('*'):b.append(('sources',s[1:-1]))
  else:b.append(('p',s))
 return b
COLS={
 1:[.201,.393,.406],2:[.241,.368,.391],3:[.216,.417,.367],4:[.237,.221,.542],5:[.23,.408,.362],
 6:[.229,.40,.371],7:[.173,.449,.378],8:[.22,.38,.4],9:[.218,.357,.425],10:[.211,.347,.442],
 11:[.219,.356,.425],12:[.319,.138,.139,.139,.265],13:[.243,.394,.363],14:[.221,.311,.468],
 15:[.194,.426,.380],16:[.219,.374,.407],17:[.315,.685],18:[.212,.788],19:[.255,.745],
 20:[.271,.729],21:[.193,.413,.394],22:[.368,.632],23:[.329,.671],24:[.222,.778],25:[.25,.75]
}
def parse(n,txt):
 b=content(txt)
 if n==1: b.insert(1,('flow',None))
 if n==15: b.insert(1,('diagram',None))
 if n==18: b.insert(2,('bar',None))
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
    'sources':(max(8.45,base-1.75),1.50,0,4,0)
   }[k]
   if n>=23:
    if k=='h':after=2.7;before=3.1
    if k=='p':lh=1.46;after=5.8
   lead=sz*lh*spacing
   rr=rows(v,X-indent*2,sz,k=='h')
   pad={'note':9.0,'sources':7.9}.get(k,0)
   slots=len(rr)*lead+(2*pad if k=='note' else pad)-(lead-sz)*.45
   specs.append((k,before*spacing,after*spacing,slots,(rr,sz,lead,indent,pad)))
  elif k=='table':
   ratios=COLS[n]
   assert len(ratios)==len(v[0]),(n,v[0])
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
   specs.append((k,0,6.5,{'flow':39,'bar':43,'diagram':59,'picture':X*1057/1920}[k],None))
 return specs
def hgt(specs):return sum(sum(d[1:4]) for d in specs)


def path_arrow(x0,y0,x1,y1,col):
 line(x0,y0,x1,y1,col,1.1)
 line(x1-3,y1-2.7,x1,y1,col,1.1);line(x1-3,y1+2.7,x1,y1,col,1.1)
def visual(k,y):
 if k=='flow':
  cells=[('技术结论',2),('启动溯源',3),('原图与包',12),('架构选择',14),('试验判据',21)]
  w=(X-4*6)/5
  for i,(t,n) in enumerate(cells):
   p=L+(w+6)*i
   rect(p,y+1,w,33,navy if i==0 else '#EAF2F4')
   label(p+8,y+21.35,'%02d'%n,'EB',9.2,('#91E2CE' if i==0 else accent))
   label(p+27,y+21.6,t,'B',10.7,white if i==0 else ink)
   jump(p,y+1,w,33,n)
 if k=='bar':
  x=L
  for k1,(count,color,txt) in enumerate([(108,'#03877D','战斗时 108'),(1232,'#A14E3A','失败后 1,232'),(433,'#CD8733','等待升级 433')]):
   dx=X*count/1773
   rect(x,y,dx-1,17,color)
   xx=L+k1*(X/3+4)
   rect(xx,y+26,8,8,color)
   label(xx+14,y+35,txt+'  /  %.1f%%'%(100*count/1773),'B',10.0,body)
   x+=dx
 if k=='diagram':
  def node(x,y,w,h,t,dark=False):
   rect(x,y,w,h,navy if dark else panel);label(x+w/2,y+h/2+3.65,t,'B',10.0,white if dark else teal,'c')
  a=L
  mid=y+28
  node(a,y+12,78,32,'玩家体验',True)
  node(a+104,y+1,123,23,'玩法与数值')
  node(a+104,y+32,123,23,'动作与资源')
  node(a+253,y+12,109,32,'保存并冻结版本',True)
  node(a+389,y+1,X-389,23,'独立验证')
  node(a+389,y+32,X-389,23,'本人试玩')
  col='#508C89'
  line(a+78,mid,a+91,mid,col,1)
  line(a+362,mid,a+376,mid,col,1)
  for off in [-15.5,15.5]:
   line(a+91,mid,a+91,mid+off,col,1);path_arrow(a+91,mid+off,a+102,mid+off,col)
   line(a+227,mid+off,a+240,mid+off,col,1);line(a+240,mid+off,a+240,mid,col,1)
   line(a+376,mid,a+376,mid+off,col,1);path_arrow(a+376,mid+off,a+387,mid+off,col)
  path_arrow(a+240,mid,a+251,mid,col)
 if k=='picture':
  path=re.search(r'!\[[^\]]+\]\(([^)]+)\)',source).group(1).replace('file:///','')
  dh=X*1057/1920
  c.drawImage(path,L,H-y-dh,width=X,height=dh,mask='auto',preserveAspectRatio=True,anchor='c')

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

category=['','决策摘要','技术边界','启动取证','启动取证','共进程模式','技能与服务','执行链路','结果可信度','重载与重开','工程持久化','图形与隔离','原图对照','包内实物','选型比较','生产流程','并行内容','战斗与寻路','操作与回执','多人同步','平台交付','最小试验','判定标准','技术附录','源码索引','本机索引']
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
  label(L,76,title,'B',24.3,ink)
  label(L,106,h,'B',16,accent)
  label(R,105,'01    /    %02d'%len(pages),'EB',10.4,quiet,'r')
 else:
  label(L,80,'%02d'%n,'EB',22,accent)
  line(L+37,60,L+37,82,rule,1.25)
  label(L+49,80,h,'B',min(21.3,(X-49)*20/width(h,'B',20)),ink)
 pos=H-42
 line(L,pos,R,pos,rule,.6)
 label(L,pos+16,'只读调研     /     未改工程，未启动游戏','C',8.6,quiet)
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
 fontsize=12.28 if n<23 else 11.6
 while fontsize>9.15:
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
  if k=='sources':
    assert y<=bottom-slots+0.02,(n,y,bottom-slots)
    y=bottom-slots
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
 c.setSubject('《来自深渊》与 MinPlay · 技术依据、可靠性、成品质量与验收')
 c.setCreator('Codex · Y3 编辑器与生产流程研究')
 c.showOutline()
 for n,h,s in pages:page(n,h,s)
 c.save()

