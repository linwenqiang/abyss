from pathlib import Path
import sys, re, hashlib, json
from itertools import groupby
import pypdf, pdfplumber
from PIL import Image
import technicalbook as a
src=a.out/'book.pdf'
real=Path('outputs')/'Y3底层技术可行性与生产架构重评.pdf'
if len(sys.argv)>1:
 src=real
 assert src.with_suffix('.md').read_bytes()==Path('work/technical.md').read_bytes()
 assert src.read_bytes()==(a.out/'book.pdf').read_bytes()
pdf=pypdf.PdfReader(src)
assert len(pdf.pages)==len(a.pages)==25
assert all(pdf.get_destination_page_number(d)==i for i,d in enumerate(pdf.outline))
assert len(pdf.outline)==25
web_urls=set(re.findall(r'\]\((https?://[^)]+)\)',a.source))
def compact(s):return re.sub(r'\s+','',s)
su=set()
jumps=0
issues=[]
probes=0
def inspect(line,pt,n):
 global probes
 t=compact(''.join(s for s,b,u in a.formatted(line)))
 if t not in pt:issues.append(('text',n,t[:90]))
 probes+=1
with pdfplumber.open(src) as p:
 for i,pg in enumerate(pdf.pages):
  n,h,raw=a.pages[i]
  pt=compact(pg.extract_text(extraction_mode='plain'))
  assert not any(x in pt for x in ['\ufffd','\ufffc','\x00','TODO','turn4view'])
  assert compact(h) in pt
  for k,v in a.content(raw):
   if k=='picture':
    assert n==12 and len(pg.images)>=1
    continue
   if k!='table':inspect(v,pt,n)
   else:
    for row in v:
     for cell in row:inspect(cell,pt,n)
  for annotation in pg.get('/Annots',[]):
   ann=annotation.get_object()
   if (q:=ann.get('/A')) and '/URI' in q:
    su.add(str(q['/URI']))
   if '/Dest' in ann:
    assert ann['/Dest'][0].idnum in [page.indirect_reference.idnum for page in pdf.pages]
    jumps+=1
  pp=p.pages[i];cs=pp.chars
  assert min(x['x0'] for x in cs)>35 and max(x['x1'] for x in cs)<pp.width-35, (i,'margin')
  assert min(x['top'] for x in cs)>13 and max(x['bottom'] for x in cs)<pp.height-17, (i,'margin-y')
  groups={}
  for ch in cs:
   if ch['text'].strip():
    groups.setdefault(round(ch['doctop'],2),[]).append(ch)
  for gt,row in groups.items():
   row.sort(key=lambda x:x['x0'])
   for start,end in zip(row,row[1:]):
    if start['x1']-end['x0']>0.8: issues.append(('overlap',n,start['text'],end['text']))
  for key,fr in pg['/Resources']['/Font'].items():
   font=fr.get_object()
   if font['/Subtype']=='/TrueType':
    assert font['/ToUnicode'] and font['/FontDescriptor']['/FontFile2']
  print(f'{n:2}: {len(pt):4} glyphs | {len(cs):4} chars | bounds {min(x["x0"] for x in cs):.2f}–{max(x["x1"] for x in cs):.2f}')
print('Source blocks & cells:',probes,'  URL sets:',len(web_urls),len(su),'  internal jumps:',jumps,'  issues:',len(issues))
print(issues[:8])
assert web_urls==su and jumps==len(a.pages)+4 and not issues,(web_urls-su,su-web_urls,issues[:2])
print('PDF sha256',hashlib.sha256(src.read_bytes()).hexdigest()[:16])
for j in range((len(a.pages)+2)//3):
 w,h=501,709
 board=Image.new('RGB',(w*3+12*4,h+24),'#C7D3D5')
 for z in range(3):
  if j*3+z>=len(a.pages):break
  with Image.open(a.out/f'page-{j*3+z+1:02d}.png') as im:
   im.thumbnail((w,h),Image.Resampling.LANCZOS)
   board.paste(im,(12+(w+12)*z,12))
 board.save(a.out/f'row{j}.png')

