import sys,tempfile,json
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parent))
import board as b
from unittest.mock import Mock
s=b.home.collect();cs=b.cards(s)
assert set(b.v.LAYOUT)-{'review'} <= {c['key'] for c in cs}
assert all(b.v.card_image(c).size==(c['w']+36,c['h']+36) for c in cs)
real_upstream=b.upstream
try:
 digest=b.hashlib.sha256((b.home.ROOT/'outputs/来自深渊-版本清单.md').read_bytes()).hexdigest()
 good=dict(to='Y3-美术',title='图标',state='待接手',files={'outputs/来自深渊-版本清单.md':digest})
 bad=dict(to='Y3-开发',title='旧稿',state='待复查',warning='附件已失效',files={'outputs/来自深渊-版本清单.md':'hash'})
 b.upstream=lambda:([good,bad],None)
 card=next(c for c in b.cards(s) if c['key']=='requests')
 assert len(card['links'])==1 and '附件已失效' in ''.join(card['detail'])
 b.upstream=lambda:([],'读取故障')
 card=next(c for c in b.cards(s) if c['key']=='requests')
 assert '读取' in card['lines'][0] and '读取故障' in card['detail'][0]
 b.upstream=lambda:([],None)
 card=next(c for c in b.cards(s) if c['key']=='requests')
 assert card['lines']==['暂无已分发需求']
 # Old ledger keys are display aliases only. Text, card IDs and file evidence must survive.
 old_role,new_role='Y3-角色与模型','Y3-模型哥'
 note='引用原话 '+old_role
 model=dict(good,to=old_role,title='样模',id='test-model',rev=1,plan_version='0.1',note=note)
 draft=b.pathref(s['docs']['hud'])
 draft_hash=b.hashlib.sha256(draft.read_bytes()).hexdigest()
 ticket=dict(id='test-draft',owner=old_role,state='待确认',title='角色与模型',at='2026-12-17',note=note,
             draft={draft.relative_to(b.home.ROOT).as_posix():draft_hash})
 b.upstream=lambda:([model,dict(model,id='previous',plan_version='0.0')],None)
 display={c['key']:c for c in b.cards(dict(s,receipts=[ticket]))}
 assert display['next']['lines']==['模型哥 · 待接手']
 assert display['requests']['lines']==[new_role+'     待接手 2']
 assert display['pending']['title']=='模型哥   角色与模型'
 for key in ('next','requests','pending'):
  item=display[key]
  assert new_role in ''.join(item['detail']) and note in ''.join(item['detail'])
  assert item['links'] and all(' · '+new_role+' · ' in a['label'] for a in item['links'])
 review=display['review-test-draft-'+draft_hash]
 assert new_role in review['lines'][0] and review['path']==draft
 assert model['to']==ticket['owner']==old_role
 assert any(title=='角色与模型' and key=='concept' for title,key,*_ in b.v.SECTIONS)
 print('PASS model role labels, counts, draft, attachment, unchanged text and source keys')
finally:b.upstream=real_upstream
with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent) as tmp:
 oldroot,oldout=b.home.ROOT,b.home.OUT
 try:
  b.home.ROOT=Path(tmp);b.home.OUT=Path(tmp)/'outputs'
  docs=[]
  for folder in ('美术','开发'):
   p=b.home.OUT/folder/'说明.md';p.parent.mkdir(parents=True);p.write_text(folder,encoding='utf8');docs.append(p)
  for suffix in ('.py','.lnk','.exe','.cmd'):
   p=b.home.OUT/('危险'+suffix);p.write_text('test',encoding='utf8');docs.append(p)
  files={p.relative_to(b.home.ROOT).as_posix():b.hashlib.sha256(p.read_bytes()).hexdigest() for p in docs}
  row=dict(plan_version='0.1',to='Y3-美术',state='待接手',files=files)
  assets=b.request_assets([row]);assert len(assets)==2 and assets[0]['path']!=assets[1]['path']
  assert b.request_assets([dict(row,state='已撤回'),dict(row,warning='旧稿')])==[]
  docs[0].write_text('已变更',encoding='utf8')
  assert b.safe_asset(assets[0]['path'],assets[0]['hash']) is None
  assert b.safe_asset(Path(tmp)/'outside.md') is None
 finally:b.home.ROOT,b.home.OUT=oldroot,oldout
print('PASS attachment duplicates, withdrawal, unsafe extensions and changed hashes')
# Exercise the actual upstream reader with isolated in-memory records.
spec=b.importlib.util.spec_from_file_location('test_handoff',b.home.ROOT/'work/handoff.py')
h=b.importlib.util.module_from_spec(spec);spec.loader.exec_module(h)
assert h.inbox({'items':{}},h.LEAD)==[]
with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parent) as tmp:
 original_root=h.ROOT
 try:
  h.ROOT=Path(tmp)
  folder=h.ROOT/'outputs/主策划';folder.mkdir(parents=True)
  names=[]
  for name in ('原稿','美术','模型','开发'):
   path=folder/(name+'.md');path.write_text(name,encoding='utf8')
   names.append(path.relative_to(h.ROOT).as_posix())
  db={'items':{}}
  turns=iter(['00000000-0000-0000-0000-%012d'%i for i in range(1,5)])
  def apply(action,**extra):
   old=db['items'].get('test-plan',{})
   e=dict(id='test-plan',rev=old.get('rev',0),action=action,note='隔离测试',turn=next(turns),**extra)
   h.transition(db,e,h.PLAN)
  apply('送审',title='测试',files=[names[0]])
  routes={role:dict(priority='必需',note='测试需求',files=[name]) for role,name in zip(h.RECIPIENTS,names[1:])}
  apply('定版分发',scope='版本范围',plan_version='0.1',routes=routes)
  rows=h.inbox(db,h.LEAD);assert len(rows)==3 and all(r['state']=='待接手' and not r['warning'] for r in rows)
  b.upstream=lambda:(rows,None)
  try:
   card=next(c for c in b.cards(s) if c['key']=='next')
   assert '0.1' in card['title'] and len(card['lines'])==3 and '待接手' in ''.join(card['lines'])
   assert b.human_record({'note':'已领取','files':{'secret':'sha256'}})=='说明 已领取'
  finally:b.upstream=real_upstream
  (folder/'美术.md').write_text('变更',encoding='utf8')
  rows=h.inbox(db,h.LEAD);assert any(r['state']=='待复查' and r['warning'] and not r['files'] for r in rows)
  assert b.current_routes(rows)==[]
  (folder/'美术.md').write_text('美术',encoding='utf8')
  apply('撤回')
  rows=h.inbox(db,h.LEAD);assert all(r['state']=='已撤回' and r['warning'] for r in rows)
  assert b.current_routes(rows)==[]
 finally:h.ROOT=original_root
print('PASS actual inbox empty, dispatched, drift and withdrawal')
assert all(b.pathref(c['img']).is_file() for c in cs if c['img'])

import hashlib
from unittest.mock import patch
from PIL import Image
base=b.BASE
queue=b.home.ROOT/'work/handoffs/queue.json'
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
original=digest(queue)
def mouse(x,y):return SimpleNamespace(x=round(x),y=round(y))
def click(view,p):
 e=mouse(*p);view.down(e);view.up(e);view.render()
def drag(view,p,offset):
 start=mouse(*p);end=mouse(start.x+offset[0],start.y+offset[1])
 view.down(start);view.move(end);view.up(end);view.render()
def toolbar(view,button):
 x,y,w,h=view.actions[button];click(view,(x+w/2,y+h/2))

with tempfile.TemporaryDirectory(dir=base) as tmp:
 tmp=Path(tmp)
 for wh in [(800,560),(1024,700),(1366,768),(1440,900),(1920,1080),(2560,1440)]:
  app=b.Board(None,tmp,size=wh)
  assert app.render().size==wh
  for k in ('history','now','pending','next'):
   x,y,w,h=app.bounds(app.bykey[k])
   assert x>0 and y>62 and x+w<wh[0] and y+h<wh[1]-62,(wh,k)
  for k,(x,y,w,h) in app.actions.items():
   assert 0<=x<x+w<=wh[0] and 0<=y<y+h<=wh[1]
   assert app.tool(x+w/2,y+h/2)==k
 print('PASS six screen sizes and hit zones')
 app=b.Board(None,tmp);app.render()
 toolbar(app,'studio')
 pic=tmp/'ref.png';Image.new('RGBA',(360,240),'#9990cd').save(pic)
 note=app.insert('note','一棵可以培育的树',app.world(200,200))
 image=app.insert('image',pic,app.world(800,270))
 pic.unlink();app.render()
 toolbar(app,'link')
 click(app,app.center(app.bykey[note]));click(app,app.center(app.bykey[image]))
 assert app.state['edges']==[[note,image]]
 assert not app.connect(image,note) and not app.connect(note,note)
 old=app.paths[0][1]
 p=app.center(app.bykey[note]);drag(app,p,(50,80))
 assert app.paths[0][1][0]!=old[0] and app.paths[0][1][-1]==old[-1]
 app.change(note,'先种一棵树，再考虑采集。','mint')
 app.render();click(app,app.paths[0][1][16]);app.command('delete');assert not app.state['edges']
 app.command('undo');assert app.state['edges']==[[note,image]]
 app.selected=image;app.remove();assert not app.state['edges'] and image not in app.bykey
 app.command('undo');assert app.bykey[image]['path'].is_file()
 app.command('redo');assert image not in app.bykey
 app.command('undo');assert app.bykey[image]['path'].is_file()
 drag(app,(640,700),(26,-20))
 point=app.world(431,310);app.zoomat(1.25,431,310)
 assert all(abs(a-b)<1e-7 for a,b in zip(point,app.world(431,310)))
 assert app.refresh()
 restored=b.Board(None,tmp)
 assert restored.state['objects']==app.state['objects'] and restored.state['edges']==[[note,image]]
 assert restored.pos==app.pos and restored.state['camera']==[app.z,app.ox,app.oy]
 assert restored.bykey[note]['color']=='mint' and restored.bykey[image]['path'].is_file()
 for k in ('now',note,image):
  restored.locate(restored.bykey[k])
  # The usable region between upper and lower docks is four pixels below center.
  assert b.math.dist(restored.center(restored.bykey[k]),(720,454))<0.01
 restored.fit();restored.render()
 for c in restored.cs:
  x,y,w,h=restored.bounds(c)
  assert x>=0 and y>=60 and x+w<=1441 and y+h<=841
 with patch.object(b.home,'collect',side_effect=FileNotFoundError('无项目资料')):
  assert not restored.refresh() and 'now' in restored.bykey
  empty=b.Board(None,tmp);assert empty.error and note in empty.bykey and 'now' not in empty.bykey
  empty.render();empty.fit()
 assert empty.refresh() and 'now' in empty.bykey
 assert empty.bykey[note]['text']=='先种一棵树，再考虑采集。'
 with patch.object(b,'handoff',side_effect=SyntaxError('交接脚本不完整')):
  offline=b.Board(None,tmp)
  assert note in offline.bykey and offline.bykey['next']['tag']=='需复核'
  assert '交接脚本不完整' in offline.bykey['requests']['detail'][0]
 assert offline.refresh() and note in offline.bykey
 print('PASS image + note + link, movement, editing, deletion, undo/redo, refresh, relaunch, offline recovery')

with tempfile.TemporaryDirectory(dir=base) as tmp:
 tmp=Path(tmp)
 prior=tmp/'board-layout.json'
 prior.write_text(json.dumps({'positions':{'now':[6400,8100]},'camera':[.82,228,410]}))
 before=digest(prior)
 app=b.Board(None,tmp)
 app.resize(SimpleNamespace(width=1050,height=676))
 assert [app.z,app.ox,app.oy]==[.82,228,410]
 app.command('home');x,y=app.center(app.bykey['now']);assert 0<x<1050 and 0<y<676
 app.zoomat(.72,195,141)
 other=b.Board(None,tmp)
 other.resize(SimpleNamespace(width=1050,height=676))
 assert max(abs(a-b) for a,b in zip((app.z,app.ox,app.oy),(other.z,other.ox,other.oy)))<1e-5
 assert other.pos['now']==[6400,8100] and before==digest(prior)
 app.insert('note','保留外部更新',[20,30])
 other.insert('note','当前编辑',[90,200])
 assert other.dirty and '未保存' in other.error
 assert b.Board(None,tmp).state['objects'][0]['text']=='保留外部更新'
 print('PASS legacy migration, same viewport and stale writer')
import tkinter as tk
root=tk.Tk();root.withdraw()
try:
 with tempfile.TemporaryDirectory(dir=base) as tmp:
  view=b.Board(root,Path(tmp))
  view.resize(SimpleNamespace(width=1280,height=720))
  root.update_idletasks()
  assert view.img.width()==1280
  assert not root.winfo_ismapped()
  view.command('fit');root.update_idletasks()
  view.interrupt();view.cancel_detail();view.cancel_timer('pending')
 print('PASS hidden Tk canvas')
finally:root.destroy()
print('QUEUE unchanged during tests:',original==digest(queue))
