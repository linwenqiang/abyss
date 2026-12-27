import sys, json, math, os
sys.dont_write_bytecode=True
from pathlib import Path
from urllib.parse import unquote
BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE))
import home
import current_scene
from PIL import Image,ImageTk,ImageDraw
import importlib.util
import hashlib
from functools import lru_cache

HANDOFF_ERRORS=(OSError,ValueError,TypeError,AttributeError,ImportError,LookupError,SyntaxError)

@lru_cache(maxsize=1)
def load_handoff(path,mtime):
 # 每次刷新检查文件时间。交接脚本不完整时仍允许打开个人画布。
 try:
  spec=importlib.util.spec_from_file_location('project_handoff',path)
  module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
  return module
 except Exception as exc:
  raise ImportError(str(exc)) from exc

def handoff():
 path=home.ROOT/'work/handoff.py'
 return load_handoff(path,path.stat().st_mtime_ns)

SAFE_EXT={'.md','.txt','.png','.jpg','.jpeg','.webp','.bmp','.gif','.pdf','.mp4'}
def safe_asset(path,expected=None):
 try:
  p=Path(path).resolve()
  if not p.is_relative_to(home.OUT.resolve()) or p.suffix.lower() not in SAFE_EXT or not p.is_file():return None
  if expected and hashlib.sha256(p.read_bytes()).hexdigest()!=expected:return None
  return p
 except (OSError,ValueError,TypeError):return None
def request_assets(rows):
 result=[]
 for r in rows:
  if r.get('warning') or r.get('state') in ('已撤回','已换稿','待复查'):continue
  for name,digest in r.get('files',{}).items():
   if not isinstance(digest,str) or len(digest)!=64 or any(ch not in '0123456789abcdef' for ch in digest):continue
   p=safe_asset(home.ROOT/name,digest)
   if p:
    result.append(dict(path=str(p),hash=digest,label=str(r.get('plan_version',''))+' · '+str(r.get('to',''))+' · '+p.name+' · '+str(p.parent.relative_to(home.OUT.resolve()))))
 return result
def upstream():
 try:
  module=handoff()
  db=json.loads((home.ROOT/'work/handoffs/queue.json').read_text(encoding='utf-8-sig'))
  return module.inbox(db,module.LEAD),None
 except HANDOFF_ERRORS as exc:
  return [],str(exc)
def pathref(s): return (home.OUT / '项目协作' / unquote(s)).resolve() if s else None
def human_record(value):
 if not value:return '暂无'
 if isinstance(value,dict):
  labels={'note':'说明','result':'处理结果','at':'时间','version':'版本','output':'交回编号'}
  return '，'.join(labels[k]+' '+str(value[k]) for k in labels if value.get(k)) or '已有记录'
 return str(value)
def current_routes(rows):
 invalid={(r.get('id'),r.get('rev')) for r in rows if r.get('warning') or r.get('state') in ('已撤回','已换稿','待复查')}
 def rank(r):
  try:return tuple(map(int,r['plan_version'].split('.'))),int(r.get('rev',0))
  except (ValueError,TypeError):return (),0
 candidates=[r for r in rows if r.get('plan_version')]
 if not candidates:return []
 best=max(candidates,key=rank)
 if any(i==best.get('id') and (v or 0)>=(best.get('rev') or 0) for i,v in invalid):return []
 return [r for r in candidates if (r.get('id'),r.get('rev'))==(best.get('id'),best.get('rev'))]

from copy import deepcopy
from uuid import uuid4
import tkinter as tk
from tkinter import filedialog, messagebox
import studio_view as v
import version_scene as scene
import version_data
from studio_store import Store, StoreConflict
from collections import OrderedDict, Counter

def evidence(tickets,plan,verified=False):
    """Only version-bound, hash-checked images. Never use a draft as a final screenshot."""
    if not plan:return {}
    result={}
    for t in sorted(tickets,key=lambda row:row.get('at',''),reverse=True):
        files=t.get('artifacts') or t.get('draft') or {}
        if not isinstance(files,dict) or not files or t.get('scope')=='隔离验证':continue
        if not verified and not version_data._belongs(dict(t,draft=files),plan[1:],set()):continue
        title=t.get('title','')
        state=t.get('state')
        if state not in ('待确认','已确认','待接入','开发已领取','已接入','已验收'):continue
        for asset in request_assets([dict(files=files,to=t['owner'],plan_version=plan)]):
            path=Path(asset['path'])
            if path.suffix.lower() not in ('.jpg','.jpeg','.png','.webp'):continue
            name=path.stem
            relative=path.relative_to(home.OUT.resolve()).as_posix()
            if any(x in title+relative for x in ('隔离','样品','独立副本','验证副本','验证包','验证样本','样模')):continue
            if '原始参考' in path.parts or '参考图' in path.parts:continue
            if '整屏' in title and '整屏' in name and t['owner']=='Y3-美术':
                slot='target'
            elif t['owner']=='Y3-开发' and state!='待确认' and '过程图' in name:
                slot='wip'
            elif (t['owner']=='Y3-开发' and state in ('已接入','已验收') and '实机截图' in name
                  and not any(x in title+relative for x in ('候选','预览','测试','示意','概念','模拟','草图','合成','草稿'))):
                slot='final'
            else:continue
            result.setdefault(slot,dict(asset,ticket=t['id'],slot=slot,state=state,plan=plan))
    return result

def cards(s):
    r=s['release']; d=s['docs']; p=s['plan']; tickets=s['receipts']
    requests,error=upstream()
    # 只转换画板副本中的岗位字段，保留队列键、原话和附件路径。
    try:
        module=handoff()
        requests=module.display_result(requests)
        tickets=module.display_result(tickets)
        recipients=[module.display_role(role) for role in module.RECIPIENTS]
    except HANDOFF_ERRORS as exc:
        recipients=[]
        error=error or str(exc)
    current=current_routes(requests) if not error else []
    out=[]
    def add(key,tag,title,lines,link='',img='',detail=None,**kw):
        x,y,w,h=v.LAYOUT[key]
        data=dict(key=key,tag=tag,title=title,lines=lines,detail=detail or lines,
                  link=link,img=img,path=safe_asset(pathref(img)) if img else None,
                  x=x,y=y,w=w,h=h,**kw)
        out.append(data)
        return data

    old=[x for x in s['history'] if x['v']!=r['v']]
    add('history','版本脉络','历史版本',[t['v']+' · '+t['title'] for t in old],d['checks'],
        detail=[t['v']+'   '+t['title']+'\n'+t['change'] for t in old] or ['暂无历史记录'])
    hero=d['hud'] if r['v']=='03.2.2' else r['chart']
    summary=r['name']+('    ·    F7 试玩清单    /    F8 镜头调试' if r['v']=='03.2.2' else '')
    add('now','当前试玩','Demo '+r['v'],[summary],r['doc'],hero,
        [r['name'],r['change'],r['brief'],r['run'],r['feedback'],'试玩入口在项目 outputs 目录\n'+(Path(r['shortcut']).name or '本机未找到')],
        ready=bool(r['shortcut']),picture_label='战斗界面稿  /  03' if hero==d['hud'] else '版本总览')
    def row(t):
        return ' · '.join(str(t.get(k,'')) for k in ('title','to','state','priority'))+'\n'+t.get('note','')+'\n回执　'+human_record(t.get('receipt'))+'\n答复　'+human_record(t.get('answer'))+('\n'+t['warning'] if t.get('warning') else '')
    if current:
        t=current[0];ver='V'+t['plan_version']
        title=t['title'] if t['title'].startswith(ver) else ver+' · '+t['title']
        tag='仅确认版本范围' if t.get('scope')=='版本范围' else '已分发 · '+t.get('scope','')
        title=title.replace(' · ','  ')
        add('next',tag,title,[a['to'].removeprefix('Y3-')+' · '+a['state'] for a in current],d['handoff'],
            detail=[t.get('approval',{}).get('note','')]+[row(a) for a in current],links=request_assets(current))
    elif requests or error:
        add('next','需复核','当前分发暂不可用',['请查看策划需求卡'],d['handoff'],detail=[error] if error else [row(a) for a in requests])
    else:
        focus=next((t for t in p['decisions'] if t['id']==p['focus']),None)
        add('next','策划快照 · 未分发',focus['title'] if focus else '暂无提案',['方案尚未分发','详见策划快照'],d['handoff'],
            detail=[p['asof'],focus['detail'] if focus else '暂无记录'])
    pending=sorted((t for t in tickets if t['state']=='待确认'),key=lambda t:t['at'],reverse=True)
    pending_assets=[]
    for ticket in tickets:
        if ticket.get('state') not in ('待确认','已确认','待接入','已接入','已验收','开发已领取'):continue
        files=ticket.get('draft') or ticket.get('artifacts') or {}
        for item in request_assets([dict(files=files,to=ticket['owner'],plan_version=ticket['title'])]):
            pending_assets.append(dict(item,ticket=ticket['id']))
    data=version_data.build(dict(s,receipts=tickets),current,requests,error)
    if 'Y3-模型哥' in recipients:
        for item in data['roles']:
            if item['name']=='角色与模型':item['name']='模型哥'
        data['missing']=[m.replace('角色与模型','模型哥') for m in data['missing']]
    if data['plan']:
        pending=data['reviews']
    pending_ids={t['id'] for t in pending}
    if pending:
        titles=[t['owner'].removeprefix('Y3-')+'   '+t['title'] for t in pending]
        add('pending',f'待你确认   /   {len(titles)} 项',titles[0],titles[1:3] or [pending[0]['note']],d['handoff'],
            detail=[x['owner']+'   '+x['title']+'\n'+x['note'] for x in pending],links=[a for a in pending_assets if a['ticket'] in pending_ids])
    else:
        add('pending','待你确认','暂无待确认稿件' if tickets else '请核对交付队列',['新稿件在原窗口确认后更新。'],d['handoff'])
    flags=r['flags'];n=len(r['rows'])
    tests=[a[0]+'   '+a[1]+'\n'+a[2]+'   ·   '+{'1':'通过','2':'有问题'}.get(f,'未确认') for a,f in zip(r['rows'],flags)]
    add('checks','本机反馈  /  F7','试玩清单',[f'通过 {flags.count("1")}    有问题 {flags.count("2")}    未确认 {sum(f in "0?" for f in flags)}' if n else '本版题表暂不可用',
        '建议先看第 3 至 6 项' if r['v']=='03.2.2' and n==6 else '',r['feedback']],r['doc'],detail=[r['feedback']]+tests,flags=flags)
    add('handoff','交付记录','交付与接入',[t['title']+'   ·   '+t['state'] for t in tickets] or ['暂无可读取记录'],d['handoff'],
        detail=[t['title']+'   ·   '+t['state']+'\n'+t['note'] for t in tickets])
    summary=[]
    for owner in recipients:
        counts=Counter(t['state'] for t in requests if t['to']==owner)
        if counts:summary.append(owner+'     '+'  /  '.join(f'{k} {n}' for k,n in counts.items()))
    add('requests','上游需求','策划需求',['读取需求失败'] if error else summary or ['暂无已分发需求'],
        d['handoff'],detail=['需求读取失败　'+error] if error else [row(t) for t in requests],links=request_assets(requests))
    add('core','玩法方向',p['core'],['生存压力 → 自由构筑 → 实战反馈','双人合作是目标，仍待验证。','中层混合生态起步，跨层后置。'],d['plan'])
    add('route','最小 1.0 路线','先验证一局的循环',['采集与建造 → 防守与反馈 → 调整重玩'],d['checks'])
    for i,(status,title) in enumerate([('已定','已讨论的方向'),('待定','讨论中的选择'),('备选','灵感与备选'),('暂缓','暂缓事项')]):
        rows=[t for t in p['decisions'] if t['status']==status and not (requests and t['id']==p['focus'])]
        add('plan'+str(i),'策划快照   '+p['asof'][:10],title,[t['title'] for t in rows] or ['暂无记录'],
            detail=[t['title']+'\n'+t['detail']+'\n'+t['who']+' · '+t['time'] for t in rows])
    add('art0','界面稿 04','试玩控制台',['F7 试玩清单和 F8 镜头调试共用面板。'],d['consoleSpec'],d['console'])
    add('art1','界面稿 03','战斗界面',['血条、头像与命令入口。实机操作以试玩结果为准。'],d['hudSpec'],d['hud'])
    sheet=home.ref(home.OUT/'美术/角色/建筑者/建筑者-02-三视图.png')
    add('concept','概念稿 02','建筑者 · 三视图',['外观参考。正式替换请核对交付记录。'],d['mesh'],sheet)
    add('art2','独立副本','建筑者 04',['验证样品，正式接入状态请查交付记录。'],d['model'],d['builder'])
    data['evidence']=evidence(data.get('eligible',[]),data['plan'],verified=True)
    # Only explicit release associations can fill a Demo screenshot. A plan
    # number, screenshot of an isolated copy, or a mockup is not sufficient.
    data['screens']={}
    for entry in s['history']:
        number=entry['v']
        rows=[t for t in tickets if t.get('v')==number and t.get('owner')=='Y3-开发'
              and t.get('state') in ('已接入','已验收')]
        shot=evidence(rows,'Demo '+number,verified=True).get('final')
        if shot:
            shot['revision']=number
            data['screens'][number]=shot
    for image in data['evidence'].values():image['revision']=data.get('revision')
    return scene.project(out,s,data,pending_assets,home.ref,pathref,safe_asset)

def personal(obj,store):
    c=dict(obj)
    c.update(x=0,y=0,w=276,h=192,tag='个人便签',title=obj['text'].split('\n')[0][:30],lines=[obj['text']],path=None)
    if obj['kind']=='image':
        try:
            path=store.image_path(obj['asset'])
            with Image.open(path) as im:ratio=im.width/im.height
            width=min(350,max(200,round(325*ratio)))
            c.update(path=path,w=width+14,h=min(390,max(112,round(width/ratio)))+56)
        except (OSError,ValueError):c['title']='图片暂不可用'
        c['tag']='个人图片'
    return c

def distance(x,y,p,q):
    a,b=p;u,v=q[0]-a,q[1]-b
    t=min(1,max(0,((x-a)*u+(y-b)*v)/(u*u+v*v or 1)))
    return math.hypot(x-a-u*t,y-b-v*t)

def camera_for(bounds,w,h,limit):
    x,y,r,b=bounds
    z=max(.001,min(limit,(w-80)/max(1,r-x),(h-168)/max(1,b-y)))
    return z,(w-(x+r)*z)/2,(h-(y+b)*z)/2+4

from motion import Motion, background
from tuning import Tuning

class Board(Motion):
    reader=None
    surface=None
    use_native=None

    def __init__(self,root=None,base=None,size=(1440,900),state=None):
        self.root=root
        self.store=Store(base or BASE)
        self.tune=Tuning(self.store.base)
        self.state=self.store.load() if state is None else deepcopy(state)
        self.width,self.height=size
        self.undo_stack=[];self.redo_stack=[]
        self.mode='pick';self.selected=self.edge=self.start=self.hover=self.drag=None
        self.error=self.store.warning
        self.cache=OrderedDict();self.scaled=OrderedDict()
        self.cursor=None;self.pending=None;self.actions={};self.paths=[]
        self.viewport=self.state.get('viewport')
        self.old_camera=self.state.get('prior_camera')
        if self.state.get('board_version') not in ('0.4','0.5','0.6','0.7') and self.state.get('camera'):
            if self.old_camera and self.state.get('board_version')=='0.3':
                self.state.setdefault('camera_before_03',self.old_camera)
                self.state.setdefault('viewport_before_03',self.state.get('prior_viewport'))
            self.old_camera=list(self.state['camera'])
            self.state['prior_camera']=self.old_camera
            self.state['prior_viewport']=self.viewport
        if not (isinstance(self.old_camera,list) and len(self.old_camera)==3 and
                all(type(a) in (float,int) and abs(a)<1e8 for a in self.old_camera)
                and .001<=self.old_camera[0]<=16):
            self.old_camera=None
        try:self.project=current_scene.collect()
        except (ValueError,KeyError,TypeError,IndexError,AttributeError,AssertionError,OSError) as exc:
            self.project=[]
            self.error='项目资料不可用，个人画布已保留。请刷新  ·  '+str(exc)
        self.sync()
        self.default_camera=True
        self.initial()
        if root:self.mount()

    def sync(self):
        self.interrupt()
        self.cancel_detail();self.quick=False;self.samples=OrderedDict();self.recent=OrderedDict()
        self.pos=self.state['positions']
        self.cs=self.project+[personal(o,self.store) for o in self.state['objects']]
        self.bykey={c['key']:c for c in self.cs}
        if self.selected not in self.bykey:self.selected=None
        self.start=self.edge=None
        self.cache.clear();self.scaled.clear()

    def mount(self):
        root=self.root
        root.title('来自深渊  ·  游戏设计全貌 0.8')
        root.geometry('%dx%d'%(min(1540,root.winfo_screenwidth()-60),min(970,root.winfo_screenheight()-108)))
        root.minsize(760,520)
        self.cv=tk.Canvas(root,bg=v.BG,highlightthickness=0)
        self.cv.pack(fill='both',expand=True)
        self.sprite=self.cv.create_image(0,0,anchor='nw')
        for seq,action in [('<Configure>',self.resize),('<Button-1>',self.down),('<B1-Motion>',self.move),
                ('<ButtonRelease-1>',self.up),('<Motion>',self.motion),('<Button-3>',self.menu),
                ('<MouseWheel>',self.wheel)]:
            self.cv.bind(seq,action)
        self.cv.bind('<Double-Button-1>',self.double)
        for key,action in {'n':'note','i':'image','l':'link','v':'pick','f':'fit','Home':'home','Escape':'pick',
                           'Delete':'delete','Control-z':'undo','Control-y':'redo','Control-f':'search','F5':'refresh','F8':'tuning','Return':'open'}.items():
            root.bind('<'+key+'>',lambda e,a=action:self.shortcut(e,a))
        root.protocol('WM_DELETE_WINDOW',self.close)

    def initial(self):
        camera=self.state.get('camera')
        migrate=self.state.get('board_version')!='0.7' and not (self.state['objects'] or self.state['edges'])
        if self.project and (migrate or not camera):
            self.overview()
            return
        if camera and not migrate:
            self.z,self.ox,self.oy=camera
            if isinstance(self.viewport,list) and len(self.viewport)==2 and all(type(n)==int and 0<n<100000 for n in self.viewport):
                self.ox+=(self.width-self.viewport[0])/2;self.oy+=(self.height-self.viewport[1])/2
            else:self.viewport=None
            self.default_camera=False
        else:self.overview()
    def overview(self):
        if not self.cs:
            self.z,self.ox,self.oy=1,30,80
            return
        coords=[(*self.xy(c),c['w'],c['h']) for c in self.cs]
        bounds=(min(x for x,y,w,h in coords),min(y for x,y,w,h in coords),
                max(x+w for x,y,w,h in coords),max(y+h for x,y,w,h in coords))
        self.z,self.ox,self.oy=camera_for(bounds,self.width,self.height,1.45)
    def focus_main(self):
        if 'now' not in self.bykey:
            self.overview()
            return
        c=self.bykey['now'];x,y=self.xy(c)
        if abs(x)>80 or abs(y)>80:
            self.z,self.ox,self.oy=camera_for((x-30,y-60,x+c['w']+30,y+c['h']+30),self.width,self.height,1.2)
        else:
            self.z,self.ox,self.oy=camera_for(current_scene.HOME,self.width,self.height,1.62)
        self.default_camera=False
    def resize(self,e):
        if min(e.width,e.height)<10:return
        if self.reader and self.reader.key:
            self.reader.frame.place_configure(width=min(530,round(e.width*.46)))
        if (e.width,e.height)==(self.width,self.height) and getattr(self,'img',None):return
        self.interrupt();self.cancel_detail();self.quick=False
        if self.default_camera:
            self.width,self.height=e.width,e.height
            self.overview()
        else:
            if self.viewport:
                self.ox+=(e.width-self.width)/2;self.oy+=(e.height-self.height)/2
            self.width,self.height=e.width,e.height
        self.viewport=[self.width,self.height]
        self.draw()
    def xy(self,c):return self.pos.get(c['key'],[c['x'],c['y']])
    def bounds(self,c):
        x,y=self.xy(c)
        return (x*self.z+self.ox,y*self.z+self.oy,c['w']*self.z,c['h']*self.z)
    def world(self,x,y):return [(x-self.ox)/self.z,(y-self.oy)/self.z]
    def center(self,c):
        x,y,w,h=self.bounds(c)
        return (x+w/2,y+h/2)
    def fit(self):
        if not self.cs:return
        start=self.camera()
        self.overview()
        self.default_camera=False
        self.travel_from(start)
    def locate(self,c):
        start=self.camera()
        x,y=self.xy(c)
        self.z,self.ox,self.oy=camera_for((x,y,x+c['w'],y+c['h']),self.width,self.height,1.18)
        self.default_camera=False;self.selected=c['key'];self.travel_from(start)
    def hit(self,x,y):
        return next((c for c in reversed(self.ordered()) if v.inside(self.bounds(c),x,y)),None)
    def ordered(self):
        return sorted(self.cs,key=lambda c:c['key']==self.selected)
    def tool(self,x,y):return next((k for k,box in self.actions.items() if v.inside(box,x,y)),None)
    def edge_hit(self,x,y):
        for edge,pts in self.paths:
            if min(distance(x,y,p,q) for p,q in zip(pts,pts[1:]))<8:return edge
    def bitmap(self,c):
        z=self.z
        level=-1 if z<.33 and c.get('style') in ('rule','heading','status') else 1
        k=(c['key'],level)
        # A cold detail level is typeset by Motion.refine after the gesture.
        # Use the same card geometry from the warm level while moving.
        if self.quick and k not in self.cache and (k[0],-level) in self.cache:
            k=(k[0],-level)
        if k not in self.cache:
            self.cache[k]=v.card_image(c,level)
        # Only two levels per card, both invalidated by sync(). Evicting
        # anything in the visible set makes the next traversal miss every tile.
        original=self.cache[k];w,h=original.size
        size=(max(1,round(w*z)),max(1,round(h*z)))
        idx=(k,size)
        if self.quick:
            if idx in self.scaled:return self.scaled[idx]
            if self.animation:return self.preview_tile(original,k,size)
            if idx not in self.recent:
                self.recent[idx]=self.preview_tile(original,k,size)
                while len(self.recent)>1 and sum(t.width*t.height for t in self.recent.values())>max(6_000_000,2*self.width*self.height):
                    self.recent.popitem(last=False)
            self.recent.move_to_end(idx)
            return self.recent[idx]
        if idx not in self.scaled:
            tile=original.resize(size,Image.Resampling.LANCZOS)
            if z>=1.14 and c.get('path') and c.get('style') in ('picture','archive','stage'):
                x,y,ww,hh=scene.image_area(c)
                v.frame(tile,c['path'],round((v.PAD+x)*z),round((v.PAD+y)*z),round(ww*z),round(hh*z))
            self.scaled[idx]=tile
            while len(self.scaled)>1 and sum(x.width*x.height for x in self.scaled.values())>max(16_000_000,2*self.width*self.height):
                self.scaled.popitem(last=False)
        self.scaled.move_to_end(idx)
        return self.scaled[idx]

    @staticmethod
    def paste_picture(img,tile,x,y,margin):
        # Picture panels have an opaque paper interior. Copy that region
        # directly; alpha blend only the rounded corners and shadow strips.
        w,h=tile.size
        m=margin
        if min(w,h)<=2*m or w*h<90000:
            img.paste(tile,(x,y),tile)
            return
        img.paste(tile.crop((m,m,w-m,h-m)),(x+m,y+m))
        for box in ((0,0,w,m),(0,h-m,w,h),(0,m,m,h-m),(w-m,m,w,h-m)):
            strip=tile.crop(box)
            img.paste(strip,(x+box[0],y+box[1]),strip)

    def render(self):
        w,h,z=self.width,self.height,self.z
        img=background(w,h,z,self.ox,self.oy)
        d=ImageDraw.Draw(img)
        def wire(pts,color,weight):
            d.line(pts,fill=color,width=weight,joint='curve')
            for x,y in (pts[0],pts[-1]):d.ellipse((x-4,y-4,x+4,y+4),fill=color)
        self.paths=[]
        for edge in self.state['edges']:
            if all(k in self.bykey for k in edge):
                pts=v.connector(*(self.bounds(self.bykey[k]) for k in edge))
                wire(pts,'#dd7047' if edge==self.edge else '#527ff1',3)
                self.paths.append((edge,pts))
        if self.start and self.cursor:
            a,b=self.center(self.bykey[self.start])
            d.line((a,b,*self.cursor),fill=v.BLUE,width=2)
        if not self.project or self.ox+scene.STUDIO*z < w:
            x,y=(self.ox+scene.STUDIO*z,self.oy+32*z) if self.project else (self.ox+200*z,self.oy+220*z)
            if z>.45 and x+150<w:
                v.label(d,x,y,'个人创作区',max(15,round(24*z)),v.BLUE,True)
                if x+435<w:v.label(d,x,y+42,'双击空白写便签，或用上方工具放图和连线。内容仅保存在本机。',14,v.MUTED)
        scene.captions(self,d)
        for c in self.ordered():
            x,y,cw,ch=self.bounds(c)
            if x>w+30 or y>h+30 or x+cw< -30 or y+ch< -30:continue
            if getattr(self,'stop_render',None) and self.stop_render.is_set():return
            tile=self.bitmap(c)
            left,top=round(x-v.PAD*z),round(y-v.PAD*z)
            if self.quick and c.get('style')=='picture':
                self.paste_picture(img,tile,left,top,math.ceil((v.PAD+13)*z)+1)
            else:img.paste(tile,(left,top),tile)
            if c['key'] in (self.selected,self.start):
                d.rounded_rectangle((x-3,y-3,x+cw+3,y+ch+3),max(3,round(15*z)),outline=v.BLUE,width=2)
        self.actions=v.controls(img,self.mode,self.z,self.hint(),bool(self.undo_stack),bool(self.redo_stack),self.hover)
        return img
    def hint(self):
        if self.error:return self.error
        if self.mode=='link':return '点选另一个对象完成连线  ·  Esc 取消' if self.start else '依次点选两个对象  ·  Esc 取消'
        if self.mode in ('note','image'):return '单击画布选择放置位置   ·   Esc 取消'
        tips={'world':'世界观与核心玩法循环','systems':'采集、建造、波次与战斗','art':'模型、剪影和尺寸比例','input':'界面、镜头、输入与调试台','archive':'定位当前工单与依赖','future':'定位四人分镜和最新生态','gallery':'查看本版界面基线','review':'查看射击塔与战场反馈','studio':'定位个人创作，便签与连线不会派发任务','note':'新建便签  N','image':'导入本地图片  I','link':'连接对象  L','home':'回到当前版本  Home','fit':'缩放至全貌  F',
              'library':'打开成果库 · 查看原件和采用范围','search':'查找卡片  Ctrl + F','undo':'撤销  Ctrl + Z','redo':'重做  Ctrl + Y','percent':'恢复 100%','refresh':'刷新项目资料  F5'}
        if self.hover in tips:return tips[self.hover]
        if self.edge:return '已选中连线   ·   Delete 删除   ·   Ctrl + Z 撤销'
        if self.selected:return '双击查看或编辑   ·   拖动调整位置   ·   右键更多操作'
        return '拖空白平移   ·   滚轮缩放   ·   双击查看   ·   F8 手感'
    def draw(self):
        if self.root and not getattr(self,'scheduled',None):
            self.scheduled=self.root.after_idle(self.paint)
    def paint(self):
        self.scheduled=None
        frame=self.render()
        self.present(frame)
    def present(self,frame):
        # A mapped Windows canvas keeps one DIB for motion and idle redraws.
        # Headless tests and systems without this backend retain the Tk path.
        if self.use_native is None and self.cv.winfo_ismapped():
            import sys
            self.use_native=sys.platform=='win32'
        if self.use_native:
            try:
                if not self.surface:
                    from surface import Surface
                    self.surface=Surface(self.cv)
                self.surface.show(frame)
                return
            except (ImportError,OSError,AttributeError,ValueError,MemoryError):
                if self.surface:self.surface.close()
                self.surface=None
                self.use_native=False
        if getattr(self,'img',None) and (self.img.width(),self.img.height())==frame.size:
            self.img.paste(frame)
        else:
            self.img=ImageTk.PhotoImage(frame,master=self.root)
            self.cv.itemconfigure(self.sprite,image=self.img)

    def save(self,later=False):
        if self.pending and self.root:self.root.after_cancel(self.pending);self.pending=None
        self.state['camera']=[self.z,self.ox,self.oy]
        self.state['board_version']='0.7'
        self.state['viewport']=[self.width,self.height]
        if later and self.root:
            self.pending=self.root.after(220,self.save)
            return
        try:
            self.store.save(self.state)
            self.error=self.store.warning if self.project else '项目资料不可用，个人创作已保存。请刷新'
            self.dirty=False
            return True
        except OSError as exc:
            self.error='未保存  ·  '+str(exc)
            self.dirty=True;self.draw()
            return False
    def close(self):
        if self.reader:self.reader.close()
        if self.animation:
            self.z,self.ox,self.oy=self.animation[1]
            self.interrupt()
        self.cancel_detail()
        self.tune.close()
        if self.pending or getattr(self,'dirty',False):
            if not self.save():
                if not messagebox.askyesno('仍有未保存的修改',self.error+'\n\n放弃本窗口未保存的内容并退出吗？',default='no',parent=self.root):return
        if getattr(self,'scheduled',None):
            self.root.after_cancel(self.scheduled)
            self.scheduled=None
        if self.surface:self.surface.close()
        self.root.destroy()
    def record(self):
        self.undo_stack.append(deepcopy(self.state))
        self.undo_stack=self.undo_stack[-60:]
        self.redo_stack.clear()
    def commit(self):
        self.sync();self.save();self.draw()
    def step(self,back):
        src,dst=(self.undo_stack,self.redo_stack) if back else (self.redo_stack,self.undo_stack)
        if src:
            dst.append(deepcopy(self.state));self.state=src.pop();self.commit()
    def refresh(self):
        try:
            fresh=current_scene.collect()
        except (ValueError,KeyError,TypeError,IndexError,AttributeError,AssertionError,OSError) as exc:
            self.error='资料未更新，已保留当前内容  ·  '+str(exc);self.draw();return False
        self.project=fresh
        if not getattr(self,'dirty',False):self.error=self.store.warning
        self.sync()
        if self.reader and self.reader.key:
            if self.reader.key in self.bykey:self.reader.show(self.bykey[self.reader.key])
            else:self.reader.close()
        self.draw();return True
    def insert(self,kind,source,xy,color='yellow'):
        key=kind[0]+'-'+uuid4().hex
        obj=dict(key=key,kind=kind)
        if kind=='note':
            if not source.strip():return
            obj.update(text=source.strip(),color=color)
        elif kind=='image':
            obj.update(asset=self.store.import_image(source),text=Path(source).name)
        else:raise ValueError('对象类型无效')
        self.record()
        self.state['objects'].append(obj)
        self.pos[key]=list(xy)
        self.selected=key;self.commit()
        return key
    def change(self,key,text,color):
        if not text.strip():return
        for obj in self.state['objects']:
            if obj['key']==key and obj['kind']=='note':
                self.record();obj.update(text=text.strip(),color=color);self.commit();return
    def connect(self,a,b):
        if a==b or a not in self.bykey or b not in self.bykey:return False
        if any(set(edge)=={a,b} for edge in self.state['edges']):return False
        self.record();self.state['edges'].append([a,b]);self.commit()
        return True
    def remove(self):
        if self.edge and self.edge in self.state['edges']:
            self.record();self.state['edges'].remove(self.edge);self.commit();return
        k=self.selected
        if k not in self.bykey or not self.bykey[k].get('kind'):return
        self.record()
        self.state['objects']=[o for o in self.state['objects'] if o['key']!=k]
        self.state['edges']=[e for e in self.state['edges'] if k not in e]
        self.pos.pop(k,None);self.commit()
    def motion(self,e):
        hover=self.tool(e.x,e.y)
        self.cv.config(cursor='hand2' if hover else 'crosshair' if self.mode!='pick' else 'fleur' if self.hit(e.x,e.y) else 'arrow')
        if self.start:self.cursor=(e.x,e.y)
        if hover!=self.hover or self.start:
            if self.quick and not self.animation and not self.drag:self.settle()
            self.hover=hover;self.draw()
    def down(self,e):
        self.interrupt()
        if self.quick:self.settle()
        if self.root:self.cv.focus_set()
        self.drag=None
        x,y=e.x,e.y
        tool=self.tool(x,y)
        if tool:self.command(tool);return
        c=self.hit(x,y)
        if self.mode in ('image','note'):
            act=self.mode;self.command('pick')
            self.create(act,self.world(x,y));return
        if self.mode=='link':
            if c:
                if self.start:
                    self.connect(self.start,c['key']);self.command('pick')
                else:self.start=c['key'];self.cursor=(x,y)
            else:self.command('pick')
            self.draw();return
        self.selected=c['key'] if c else None
        self.edge=None if c else self.edge_hit(x,y)
        if self.edge is None:self.drag=[x,y,self.xy(c)[:] if c else [self.ox,self.oy],self.selected,False]
        self.draw()
    def move(self,e):
        if not self.drag:return
        x,y,(a,b),k,moved=self.drag;dx=e.x-x;dy=e.y-y
        if not moved:
            if abs(dx)+abs(dy)<4:return
            self.drag[4]=True
            self.cancel_detail();self.quick=bool(self.root)
            if k:self.record()
        if k:self.pos[k]=[a+dx/self.z,b+dy/self.z]
        else:self.ox=a+dx;self.oy=b+dy;self.default_camera=False
        self.draw()
    def up(self,e):
        if self.drag and self.drag[4]:
            self.move(e);self.save(later=True);self.settle()
        self.drag=None
    def double(self,e):
        self.interrupt()
        if self.tool(e.x,e.y) or self.mode!='pick':self.down(e);return
        self.drag=None
        c=self.hit(e.x,e.y)
        if c:self.open_card(c)
        elif not self.edge_hit(e.x,e.y):self.create('note',self.world(e.x,e.y))
    def shortcut(self,event,name):
        if self.reader and self.reader.key:
            if event.keysym=='Escape':
                self.reader.escape()
                return 'break'
            if self.reader.zoom or (isinstance(event.widget,tk.Text) and name in ('delete','open','undo','redo')):
                return 'break'
        self.command(name)
    def command(self,name):
        if name not in ('plus','minus','percent'):self.interrupt()
        if name=='tuning':return self.tune.toggle(self.root)
        start=self.camera()
        if self.quick and self.drag:self.settle()
        self.drag=None;self.start=None;self.cursor=None
        self.mode='pick'
        if name in ('pick','note','link','image'):
            self.mode=name;self.selected=self.edge=None
        elif name=='undo':self.step(True)
        elif name=='redo':self.step(False)
        elif name=='home':self.focus_main();self.selected=self.edge=None;self.travel_from(start)
        elif name in ('archive','future','gallery','review','world','systems','art','input'):
            group={'archive':'主线','gallery':'界面','review':'射击塔','future':'探索','world':'世界','systems':'玩法','art':'美术','input':'交互'}[name]
            chosen=[c for c in self.project if c.get('group')==group]
            if chosen:
                xs=[];ys=[]
                for c in chosen:
                    x,y=self.xy(c);xs.extend([x,x+c['w']]);ys.extend([y,y+c['h']])
                self.z,self.ox,self.oy=camera_for((min(xs)-10,min(ys)-45,max(xs)+10,max(ys)+10),self.width,self.height,1.38)
                self.default_camera=False;self.selected=self.edge=None;self.travel_from(start)
        elif name=='studio':
            own=[self.bykey[obj['key']] for obj in self.state['objects']]
            if own:
                xs=[];ys=[]
                for c in own:
                    x,y=self.xy(c);xs.extend((x,x+c['w']));ys.extend((y,y+c['h']))
                self.z,self.ox,self.oy=camera_for((min(xs)-60,min(ys)-60,max(xs)+60,max(ys)+60),self.width,self.height,1.1)
            else:
                self.z=1.;self.ox=44-(scene.STUDIO if self.project else 200);self.oy=80 if self.project else -104
            self.default_camera=False;self.selected=self.edge=None;self.travel_from(start)
        elif name=='fit':self.fit()
        elif name=='search':self.search()
        elif name=='library':
            from tkinter import messagebox
            try:
                page=home.ROOT/'成果库.html'
                if not page.is_file() or page.resolve().parent!=home.ROOT:
                    raise FileNotFoundError(page)
                os.startfile(str(page))
            except OSError:
                messagebox.showwarning('成果库不可用','请在项目根目录运行 python -B 管理/看板.py 后重试。',parent=self.root)
        elif name=='refresh':self.refresh()
        elif name=='delete':self.remove()
        elif name=='open' and self.selected:self.open_card(self.bykey[self.selected])
        elif name=='percent':self.animate(start,(1.,self.width/2-(self.width/2-self.ox)/self.z,self.height/2-(self.height/2-self.oy)/self.z),self.tune.smooth,True);self.default_camera=False
        elif name in ('plus','minus'):self.zoomat((1+self.tune.step/100)**(1 if name=='plus' else -1))
        self.draw()
    def prior_view(self):
        if not self.old_camera:return
        start=self.camera()
        self.z,self.ox,self.oy=self.old_camera
        wh=self.state.get('prior_viewport')
        if isinstance(wh,list) and len(wh)==2 and all(type(v)==int and 0<v<100000 for v in wh):
            self.ox+=(self.width-wh[0])/2
            self.oy+=(self.height-wh[1])/2
        self.default_camera=False;self.travel_from(start)
    def menu(self,e):
        self.command('pick')
        c=self.hit(e.x,e.y);xy=self.world(e.x,e.y)
        menu=tk.Menu(self.root,tearoff=0,font=('Microsoft YaHei UI',10))
        if c:
            self.selected=c['key']
            menu.add_command(label='编辑便签' if c.get('kind')=='note' else '查看详情',command=lambda:self.open_card(c))
            def begin():
                self.command('link');self.start=c['key'];self.draw()
            menu.add_command(label='从这里连线',command=begin)
            if c.get('kind'):menu.add_command(label='删除个人对象',command=self.remove)
        else:
            self.edge=self.edge_hit(e.x,e.y)
            if self.edge:menu.add_command(label='删除这条连线',command=self.remove)
        menu.add_separator()
        menu.add_command(label='新建便签',command=lambda:self.create('note',xy))
        menu.add_command(label='导入图片',command=lambda:self.create('image',xy))
        menu.add_command(label='查看全貌',command=self.fit)
        menu.add_command(label='操作手感    F8',command=lambda:self.command('tuning'))
        if self.old_camera:
            menu.add_command(label='回到原版视角',command=self.prior_view)
        self.draw()
        try:menu.tk_popup(e.x_root,e.y_root)
        finally:menu.grab_release();menu.destroy()
    def dialog(self,title):
        q=tk.Toplevel(self.root);q.title(title);q.transient(self.root)
        q.configure(bg='white')
        q.geometry('+%d+%d'%(max(0,self.root.winfo_rootx()+self.width//2-240),max(0,self.root.winfo_rooty()+self.height//2-226)))
        q.bind('<Escape>',lambda e:q.destroy())
        return q
    def create(self,kind,xy,c=None):
        if kind=='image':
            p=filedialog.askopenfilename(title='选择图片',parent=self.root,filetypes=[('本地图片','*.png *.jpg *.jpeg *.webp *.gif *.bmp *.tiff *.tif')])
            if p:
                try:self.insert('image',p,xy)
                except OSError as exc:messagebox.showerror('图片未导入',str(exc),parent=self.root)
            return
        q=self.dialog('编辑个人便签' if c else '新建个人便签')
        q.grab_set()
        tk.Label(q,text='个人便签   ·   仅保存在这张画板上',bg='white',fg=v.MUTED,font=('Microsoft YaHei UI',10)).pack(anchor='w',padx=20,pady=13)
        area=tk.Text(q,width=35,height=9,wrap='char',undo=True,font=('Microsoft YaHei UI',12),relief='flat',padx=14,pady=12)
        area.pack(fill='both',expand=True,padx=18)
        color=tk.StringVar(q,value=c.get('color','yellow') if c else 'yellow')
        row=tk.Frame(q,bg='white');row.pack(fill='x',padx=16,pady=16)
        colors={'yellow':'#fff4c1','blue':'#e2eeff','mint':'#dff6e9','pink':'#ffe6e7'}
        def tint():area.config(bg=colors.get(color.get(),'#fff4c1'))
        for key,bg in colors.items():
            tk.Radiobutton(row,variable=color,value=key,command=tint,bg=bg,activebackground=bg,selectcolor=bg,highlightthickness=0).pack(side='left',padx=3)
        def submit(*_):
            t=area.get('1.0','end-1c')
            if not t.strip():area.focus_set();return
            if c:self.change(c['key'],t,color.get())
            else:self.insert('note',t,xy,color.get())
            q.destroy()
        tk.Button(row,text='保存   Ctrl + Enter',bg=v.BLUE,fg='white',relief='flat',padx=14,pady=5,command=submit).pack(side='right')
        if c:area.insert('1.0',c['text'])
        tint();q.bind('<Control-Return>',submit);area.focus_set()
    def open_card(self,c):
        if c.get('kind')=='note':return self.create('note',self.xy(c),c)
        if c.get('kind')=='image':
            try:
                obj=next(o for o in self.state['objects'] if o['key']==c['key'])
                os.startfile(str(self.store.image_path(obj['asset'])))
            except OSError as exc:messagebox.showwarning('图片暂不可用',str(exc),parent=self.root)
            return
        if c.get('style') in ('heading','rule','scale','picture','status') and not c.get('ticket'):
            if self.reader is None:
                from reader import Reader
                self.reader=Reader(self,lambda link:safe_asset(pathref(link)))
            self.reader.show(c)
        else:self.detail(c)
    def search(self):
        q=self.dialog('定位画板内容')
        ent=tk.Entry(q,width=42,font=('Microsoft YaHei UI',12),bg=v.BG,relief='flat')
        ent.pack(padx=16,pady=14,fill='x',ipady=8)
        lst=tk.Listbox(q,width=48,height=14,relief='flat',font=('Microsoft YaHei UI',11),selectbackground='#e7efff',selectforeground=v.BLUE,exportselection=False)
        lst.pack(fill='both',expand=True,padx=16,pady=(0,12));matches=[]
        def update(*_):
            matches[:]=[c for c in self.cs if ent.get().casefold() in (c['title']+c['tag']+''.join(c.get('detail',c['lines']))).casefold()]
            lst.delete(0,'end')
            for c in matches:lst.insert('end',c['tag']+'    '+c['title'])
            if matches:lst.selection_set(0)
        def go(*_):
            if lst.curselection():
                self.locate(matches[lst.curselection()[0]]);q.destroy()
        var=tk.StringVar(q);ent.config(textvariable=var)
        trace=var.trace_add('write',update)
        q.query=var
        def detach(event):
            if event.widget is q:
                var.trace_remove('write',trace)
                q.query=None
        q.bind('<Destroy>',detach,add='+')
        lst.bind('<Double-Button-1>',go);q.bind('<Return>',go);update();ent.focus_set()
    def detail(self,c):
        q=self.dialog(c['title'])
        tk.Label(q,text=c['title'],bg='white',fg=v.INK,font=('Microsoft YaHei UI',15,'bold'),wraplength=480).pack(anchor='w',padx=18,pady=12)
        body=tk.Text(q,width=58,height=min(13,max(6,len(c.get('detail',c['lines']))*4)),wrap='char',font=('Microsoft YaHei UI',11),bg='#f5f8fc',relief='flat',padx=12,pady=12)
        body.pack(fill='both',expand=True,padx=16,pady=8)
        body.insert('1.0','\n\n'.join(c.get('detail',c['lines'])));body.configure(state='disabled')
        def open_safe(path,digest=None):
            from tkinter import messagebox
            p=safe_asset(path,digest)
            if not p:
                messagebox.showwarning('资料不可用','资料已变化或类型不允许打开。请刷新画板。',parent=q);return
            os.startfile(str(p))
        for label,link in [('打开原资料',c['link']),('打开原图',c['img'])]:
            if link and safe_asset(pathref(link)) and not (c.get('ticket') and link==c['img']):tk.Button(q,text=label,command=lambda p=pathref(link):open_safe(p)).pack(pady=5)
        if c.get('source'):
            from design_atlas import SOURCES
            src=(home.ROOT/c['source']).resolve()
            if (c['source'] in SOURCES.values() and src.is_relative_to(home.ROOT.resolve())
                and src.suffix in ('.md','.json') and src.is_file()):
                tk.Button(q,text='查看依据 · '+src.name,command=lambda:os.startfile(str(src))).pack(pady=5)
        def live_card():
            try:
                return next((card for card in current_scene.collect() if card['key']==c['key']),{})
            except (OSError,ValueError,TypeError,KeyError,IndexError,AttributeError,AssertionError):
                return {}
        def show_preview(origin):
            current=next((a for a in live_card().get('previews',[]) if a['slot']==origin['slot']),None)
            if not current or any(origin[k]!=current[k] for k in ('hash','path','ticket','state','plan','revision')):
                messagebox.showwarning('画面已变化','请刷新后查看本版新稿。',parent=q);return
            open_safe(origin['path'],origin['hash'])
        for item in c.get('previews',[]):
            name={'target':'打开目标整屏稿','wip':'打开过程图','final':'打开实机截图'}[item['slot']]
            tk.Button(q,text=name,command=lambda a=item:show_preview(a)).pack(pady=4)
        assets=c.get('links',[])
        if assets:
            tk.Label(q,text='双击打开送审资料' if c.get('review') or c['key']=='pending' else '需求资料 · 选择版本、岗位与文件').pack(anchor='w',padx=16)
            frame=tk.Frame(q);frame.pack(fill='both',padx=16,pady=4)
            scroll=tk.Scrollbar(frame);scroll.pack(side='right',fill='y')
            lst=tk.Listbox(frame,width=58,height=min(8,len(assets)),yscrollcommand=scroll.set)
            lst.pack(side='left',fill='both',expand=True);scroll.config(command=lst.yview)
            for asset in assets:lst.insert('end',asset['label'])
            def open_selected(*_):
                if lst.curselection():
                    asset=assets[lst.curselection()[0]]
                    live=live_card()
                    valid=live.get('links',[]) if live.get('group')==c.get('group') and live.get('revision')==c.get('revision') else []
                    if not any(a['path']==asset['path'] and a['hash']==asset['hash'] and a.get('ticket')==asset.get('ticket') for a in valid):
                        from tkinter import messagebox
                        messagebox.showwarning('需求资料已失效','请刷新画板后核对当前需求。',parent=q);return
                    open_safe(asset['path'],asset['hash'])
            lst.bind('<Double-Button-1>',open_selected);lst.bind('<Return>',open_selected)
            tk.Button(q,text='打开所选资料',command=open_selected).pack(pady=6)

if __name__=='__main__':
 import tkinter as tk
 root=tk.Tk();root.withdraw()
 try:
  Board(root);root.deiconify();root.mainloop()
 except Exception as exc:
  from tkinter import messagebox
  messagebox.showerror('项目画板无法打开',str(exc),parent=root);root.destroy()








