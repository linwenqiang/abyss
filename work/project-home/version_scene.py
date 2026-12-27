"""One camera, one coordinate system. Preserve object identities across F5."""
from pathlib import Path
from PIL import Image, ImageDraw
import re
import studio_view as v

HOME=(-20,-12,2310,710)
STUDIO=2560
GAP=338
COLS=7
BLUE='#245ecc'
GREEN='#117662'
AMBER='#a45c1d'
SLATE='#526c87'
INK='#203550'


def project(out,s,data,assets,ref,resolve,available):
    idx={c['key']:c for c in out}
    docs=s['docs']
    release=s['release']
    version=release['v']
    plan=data['plan']
    evidence=data['evidence']
    cover=evidence.get('target')
    def place(key,x,y,w,h,style='text',**attrs):
        c=idx[key]
        c.update(x=x,y=y,w=w,h=h,style=style,**attrs)
        return c
    def make(key,title,tag,lines,link='',**attrs):
        assert key not in idx,key
        c=dict(key=key,title=title,tag=tag,lines=lines,detail=lines,
               link=link,path=None,img='')
        c.update(attrs)
        idx[key]=c
        out.append(c)
        return key
    def image(key,rel):
        p=available(resolve('../'+rel))
        idx[key].update(path=p,img=ref(p) if p else '')
    def attach(key,a):
        # Version-specific artwork is opened through the verified preview path.
        idx[key].update(path=Path(a['path']),previews=[a],img='')
    def fill_slot(key,slot):
        a=evidence.get(slot)
        if a:attach(key,a)

    # Older releases grow upwards in rows of seven, never reflowing the studio.
    old=sorted((t for t in s['history'] if t['v']!=version),
               key=lambda t:tuple(map(int,t['v'].split('.'))))
    place('history',0,-387,390,68,'heading',headline='历史版本',
          sub=f'{len(old)} 个版本' if old else '暂无历史交付',tone=SLATE)
    for i,t in enumerate(old):
        num=t['v']
        key=make('release-'+num,'Demo '+num+'   '+t['title'],'历史版本',
                 [t.get('status','发布记录'),t['change'],t.get('test','')],t.get('file') or docs['checks'])
        row,col=divmod(i,COLS)
        c=place(key,col*GAP,-311-row*330,284,244,'archive',number=num,
                caption=t['title'],foot=t.get('status','发布记录'),blank='暂无实机图')
        if num in data['screens']:
            attach(key,data['screens'][num])
        elif num=='02':
            image(key,'Demo02-实机.png')
            if c['path']:
                c['detail'].append('历史画面为修正前的实机记录。')
                c['foot']='修正前实机  ·  '+t.get('status','').split('，')[-1]
    # Current release. A UI mockup or an isolated calibration capture is not a gameplay shot.
    build=[t for t in s['receipts'] if t.get('v')==version and t['state'] in ('已接入','已验收')]
    active={t['id']:t for t in build}
    current=place('now',0,0,1100,78,'heading',headline=release['name'],
                  code='Demo '+version,sub='当前可玩' if idx['now']['ready'] else '已发布',
                  tone=BLUE,integrated=data['integrated'])
    current.update(path=None,img='')
    main_key=make('game-'+version,'Demo '+version+' 战斗实拍','当前实机',
                  [release['change'],'仅使用同版本的正式战斗截图。'],release['doc'])
    place(main_key,570,105,530,346,'picture',caption='战斗实机',foot='缺少同版实拍',
          blank='暂无正常战斗实拍',tone=SLATE)
    for key,tid,cap,box in [('art1','ui-hud-03','战斗界面 03',(0,105,530,346)),
                            ('art0','ui-console','试玩控制台 04',(0,486,317,216))]:
        t=active.get(tid)
        c=place(key,*box,'picture',caption=cap,foot=(t['state'] if t else '设计稿'),
                tone=GREEN if t else SLATE,blank='暂无界面稿')
        if version!='03.2.2':
            c.update(path=None,img='',link=release['doc'],title='本版界面',detail=[release['change']],
                     caption='本版设计稿' if key=='art1' else '操作界面',foot='暂无图')
        elif key=='art1':
            c['caption']='战斗界面 03 · 设计稿'
            c['foot']='底栏'+t['state'] if t else '界面参考'
        else:c['caption']='控制台 04 · 稿'
    proof=make('isolated-'+version,'隔离实机 · 控制台','界面核对',
               ['镜头已移至场地边缘，这张图仅用于核对界面。'],release['doc'])
    if version=='03.2.2':
        folder='美术/专项调研/01-战场与据点/03.2.2-实机原件/'
        image(proof,folder+'01_console.png')
        note=available(resolve('../'+folder+'采图说明.md'))
        if note:idx[proof]['link']=ref(note)
    place(proof,344,486,317,216,'picture',caption='隔离实机',foot='仅核界面',blank='暂无界面实拍')
    place('checks',695,483,405,220,'checks',caption='F7  试玩反馈',tone=GREEN)
    if version in data['screens']:
        attach(main_key,data['screens'][version])
        idx[main_key].update(foot='同版实拍',tone=GREEN)

    # Each delivery has one physical location, keyed by ticket + content hash.
    by_ticket={}
    for a in assets:
        by_ticket.setdefault(a['ticket'],[]).append(a)
    def ticket(t,main=True):
        key=t['id']
        links=by_ticket.get(key,[])
        pics=[a for a in links if Path(a['path']).suffix.lower() in ('.png','.jpg','.jpeg','.webp')
              and not any(x in Path(a['path']).parts for x in ('原始参考','参考图'))]
        a=next((a for a in pics if cover and a['hash']==cover['hash']),None)
        if not a:a=next((a for a in pics if '对照' not in Path(a['path']).stem),None)
        if not a and len(pics)==1 and '整屏' not in t['title']:a=pics[0]
        title=t['title'].split(' · ',1)[-1] if main else t['title']
        name=Path(a['path']).stem if a else ''
        # These tickets keep their initial names when the submitted revision changes.
        if key=='ui-v01-outpost' and (m:=re.fullmatch(r'据点-(\d+)-整屏',name)):
            title='据点整屏 '+m[1]
        if key=='art-world-return' and name:
            title='世界观 · '+name.replace('-', ' / ')
        cid='review-'+key+'-'+a['hash'] if a else 'ticket-'+key
        make(cid,title,t['state'],[(a['label'] if a else t['owner']),t['note']],docs['handoff'],
             detail=[t['owner']+' · '+t['title'],t['note']]+(['当前附件 · '+Path(a['path']).name] if a else []),
             owner=t['owner'],review=t['state']=='待确认',ticket=key,links=links,
             group='review' if main and t['state']=='待确认' else ('plan' if main else 'other'),
             path=Path(a['path']) if a else None,img=ref(Path(a['path'])) if a else '',
             caption=title,foot=t['state'],blank='暂无对应图片',tone=AMBER if t['state']=='待确认' else SLATE)
        return cid

    # Keep the two frequently compared deliverables anchored, even if another arrives first.
    reviews=data['reviews']
    planned=[t for t in data.get('eligible',[]) if t['state'] in
             ('待确认','已确认','已接入','已验收','待接入','开发已领取')
             and t['id']!=data.get('revision',('',))[0]]
    main={t['id']:ticket(t) for t in planned}
    lead=place('next',1220,0,1050,78,'heading',code=plan,
               headline=data['title'] or idx['next']['title'],tone=GREEN,
               sub=data['scope'] or data['stage'],version=data,cover=cover)
    lead['detail']=[a for a in [data['summary'],data['stage'],data['alert']] if a]+lead['detail']
    if cover:
        lead['previews']=[cover]
    target=main.pop(cover['ticket'],None) if cover else None
    if not target:
        target=next((main.pop(t['id']) for t in planned if '整屏' in t['title']
                     and t['owner']=='Y3-美术' and not idx[main[t['id']]]['path']),None)
    if not target:
        target=make('target-'+(plan or 'empty'),'目标效果','版本目标',
                    [data['alert'] or data['summary'] or data['stage']],docs['handoff'],
                    caption='目标效果',foot='暂无图',blank='暂无本版目标稿')
    place(target,1220,105,670,420,'picture',feature=True)
    if cover:
        idx[target]['caption']='目标稿  ·  '+idx[target]['title']
        idx[target]['foot']=cover['state']
    place('pending',1220,540,670,59,'line',caption=(f'{len(reviews)} 份稿件待你确认' if reviews else
          ('本版暂无待审稿' if plan else '版本归属待核对')),tone=AMBER if reviews else SLATE)
    rest=[]
    for n,tid in enumerate(('ui-v01-tower-preview','ui-v01-build-prototype')):
        if tid in main:
            place(main.pop(tid),1922,105+n*221,390,205,'picture')
    free=[y for y in (105,326) if not any(c.get('x')==1922 and c.get('y')==y for c in out)]
    for key in sorted(main.values(),key=lambda k:idx[k]['ticket']):
        if free:place(key,1922,free.pop(0),390,205,'picture')
        else:rest.append(key)
    if not reviews:
        key=make('reviews-empty','暂无本版待审稿','版本审阅',[data['alert'] or data['stage']])
        place(key,1922,540,390,59,'line',caption=data['scope'] or '等待确认范围')
    else:
        place(make('scope','版本范围','策划',[data['summary'] or data['stage']],docs['handoff']),
              1922,540,390,59,'line',caption='尚未授权开发' if data['scope']=='仅确认范围' else data['stage'])
    stage=make('stages','目标与实机','版本对照',
               [data['scope'],data['stage'],'仅使用同一版本的画面。'],docs['handoff'],
               version=data,previews=list(evidence.values()))
    slot='final' if 'final' in evidence else 'wip'
    fill_slot(stage,slot)
    place(stage,1922,610,390,92,'stage',caption=('实机截图' if slot=='final' else '过程图')
          if idx[stage]['path'] else '暂无本版实机图',tone=SLATE)
    role=make('progress','岗位进度','本版交付',[r['name']+' · '+r['detail'] for r in data['roles']],docs['handoff'])
    place(role,1220,610,670,92,'roles',version=data)

    # Unassigned work is deliberately outside both release groups. Extra material
    # extends downwards, so adding an item cannot displace the version pairs.
    place('concept',0,846,261,230,'picture',caption='建筑者',foot='三视图',blank='暂无三视图')
    model=make('builder-front','建筑者 03 · 正面渲染','样模',
               ['仅供核对模型轮廓。未替换正式角色。'],docs['mesh'])
    image(model,'美术/角色/建筑者/03/正面渲染.png')
    place(model,279,846,156,230,'picture',caption='正面',foot='样模',blank='暂无图')
    place('art2',453,846,236,230,'picture',caption='建筑者 04',foot='独立样品',blank='暂无对应图')
    # Preserve the two original discussion slots, including a text-only
    # discussion. New work has its own lane, away from the model samples.
    reserved={'art-world-return':(716,382),'plan-building-01':(1130,330)}
    other=sorted(data['other'],key=lambda t:(t['id'] not in reserved,t.get('at',''),t['id']))
    overflow=0
    for t in other:
        key=ticket(t,False)
        if t['id'] in reserved:
            x,w=reserved[t['id']]
            place(key,x,846,w,230,'picture')
        elif overflow==0:
            place(key,1492,846,356,230,'picture')
            overflow+=1
        else:
            k=overflow-1
            place(key,716+380*(k%2),1150+276*(k//2),350,232,'picture')
            overflow+=1
    for i,key in enumerate(rest):
        x=1510+403*(i%2)
        place(key,x,1150+276*(i//2),380,232,'picture')
        idx[key]['section']='本版补充交付'
    for i,key in enumerate(('handoff','requests','route','core','plan0','plan1','plan2','plan3')):
        c=idx[key]
        title=['交付与接入','岗位收件','最小 1.0 路线','玩法方向','已定方向','讨论中','灵感备选','暂缓事项'][i]
        place(key,1900+216*(i//4),838+64*(i%4),196,59,'index',caption=title,
              foot=('双击查看' if i<4 else str(len(c['lines']))+' 项' if c['lines']!=['暂无记录'] else '暂无'))
    for item in out:
        if item.get('links') or item.get('previews'):item['revision']=data.get('revision')
        if 'style' not in item:raise ValueError('画板对象缺少位置 '+item['key'])
    return out


def captions(board,d):
    z=board.z
    supplemental=next((c for c in board.project if c.get('section')),None)
    if supplemental:
        x,y,_,_=board.bounds(supplemental)
        v.label(d,x,y-34*z,supplemental['section'],max(9,round(22*z)),SLATE,True)
    for key,title in [('concept','角色与模型  ·  独立样品'),('handoff','资料与策划快照')]:
        if key not in board.bykey:continue
        x,y,_,_=board.bounds(board.bykey[key])
        v.label(d,x,y-45*z,title,max(9,int(24*z)),SLATE,True)
    group=min((c for c in board.project if c.get('group')=='other'),key=lambda c:c['x'],default=None)
    if group:
        x,y,_,_=board.bounds(group)
        v.label(d,x,y-45*z,'独立讨论  ·  未分入本版',max(9,int(24*z)),SLATE,True)


def image_area(c):
    w,h=c['w'],c['h']
    if c['style']=='archive':return (4,53,w-8,151)
    if c['style']=='stage':return (0,0,145,h)
    return (4,4,w-8,h-46)


def draw(c,level):
    w,h=c['w'],c['h']
    tiny=level<0
    far=level<=0
    base=Image.new('RGBA',(w+2*v.PAD,h+2*v.PAD))
    card=Image.new('RGBA',(w,h))
    d=ImageDraw.Draw(card)
    def text(x,y,s,n=20,col=INK,b=False,limit=None):
        v.label(d,x,y,v.clip(s,n,limit or w-x-4,b),n,col,b)
    def right(y,s,n=18,col=SLATE):
        v.label(d,w-3,y,s,n,col,True,'rm')
    def block(x,y,ww,hh,blank):
        if c.get('path'):
            v.frame(card,c['path'],x,y,ww,hh)
        else:
            d.rounded_rectangle((x,y,x+ww-1,y+hh-1),10,fill='#e2ebf5',outline='#c6d6e7')
            v.label(d,x+ww/2,y+hh/2,v.clip(blank,23,ww-20),23,SLATE,False,'mm')
    k=c['style']
    tone=c.get('tone',SLATE)
    if k=='rule':
        base=v.panel(w,h,r=16).copy()
        card=base.crop((v.PAD,v.PAD,v.PAD+w,v.PAD+h));d=ImageDraw.Draw(card)
        d.rounded_rectangle((0,18,7,h-18),3,fill=tone)
        if tiny:
            text(30,78,c['caption'],48,INK,True,w-53)
            text(30,172,c.get('summary',c['foot']),38,tone,True)
        else:
            text(26,38,c['caption'],32,INK,True,w-236)
            v.label(d,w-26,38,c['foot'],24,tone,True,'rm')
            for i,line in enumerate(c['lines'][1:4]):
                text(26,91+40*i,line,25,INK,False,w-50)
            text(26,223,'依据  /  '+c['source_name'],19,SLATE)
            v.label(d,w-25,223,'双击看细则',19,SLATE,False,'rm')
    elif k=='scale':
        base=v.panel(w,h,r=14).copy()
        card=base.crop((v.PAD,v.PAD,v.PAD+w,v.PAD+h));d=ImageDraw.Draw(card)
        text(18,32,c['caption'],31,INK,True)
        v.label(d,w-18,32,c['foot'],22,tone,True,'rm')
        lo,hi=map(float,c['lines'][1].split('–'))
        d.rounded_rectangle((38,217-round(92*hi),100,217),6,fill='#d5e6f5')
        d.rounded_rectangle((38,217-round(92*lo),100,217),6,fill=tone)
        d.line((19,125,w-18,125),fill='#7991aa',width=2)
        text(118,102,'建筑者  1.0',21,SLATE)
        text(118,180,c['lines'][1],32,INK,True)
        text(18,260,c['lines'][2],23,SLATE)
    elif k=='heading':
        code=c.get('code','')
        start=0
        if code:
            n=48 if tiny else 36 if far else 31
            span=round(v.font(n,True).getlength(code))+37
            if c['key']=='now':
                d.rounded_rectangle((0,6,span,70),15,fill=BLUE)
                text(18,37,code,n,'white',True)
            else:text(0,37,code,n,tone,True)
            start=span+14 if c['key']=='now' else span-10
        size=35 if tiny else 29 if far else 24
        end=w-int(v.font(size,True).getlength(c['sub']))-34
        text(start,37,c['headline'],54 if tiny else 40 if far else 35,INK,True,max(12,end-start-19))
        d.ellipse((end,31,end+12,43),fill=tone)
        right(37,c['sub'],size,tone)
    elif k=='archive':
        text(0,22,c['number'],31 if tiny else 26,SLATE,True)
        start=round(v.font(31 if tiny else 26,True).getlength(c['number']))+14
        text(start,22,c['caption'],27 if tiny else 23,INK,True)
        block(*image_area(c),c['blank'])
        if not tiny or c.get('path'):text(3,225,c['foot'],20 if far else 17,SLATE)
    elif k=='picture':
        base=v.panel(w,h,r=12).copy()
        card=base.crop((v.PAD,v.PAD,v.PAD+w,v.PAD+h));d=ImageDraw.Draw(card)
        block(*image_area(c),c.get('blank','暂无图片'))
        n=25 if tiny and w>=300 else 21 if far else 18
        tag=c.get('foot','')
        text(13,h-23,c['caption'],n+1,INK,True,w-37-v.font(n,True).getlength(tag))
        v.label(d,w-13,h-23,tag,n,tone,True,'rm')
    elif k=='status':
        base=v.panel(w,h,r=14).copy()
        card=base.crop((v.PAD,v.PAD,v.PAD+w,v.PAD+h));d=ImageDraw.Draw(card)
        d.rounded_rectangle((0,17,6,h-17),3,fill=tone)
        if tiny:
            text(24,h*.30,c['caption'],38,INK,True,w-44)
            text(24,h*.72,c['foot'],34,tone,True,w-44)
        else:
            text(26,37,c['caption'],28,INK,True,w-195)
            v.label(d,w-24,37,c['foot'],22,tone,True,'rm')
            for i,line in enumerate(c['lines'][1:]):
                text(26,87+39*i,line,22,SLATE,False,w-48)
    elif k=='checks':
        text(0,23,c['caption'],28,INK,True)
        flags=c['flags']
        if flags:
            step=w/len(flags)
            for i,f in enumerate(flags):
                a=i*step
                d.rounded_rectangle((a,60,a+max(1,step-7),72),5,fill={'1':'#239778','2':'#d87541'}.get(f,'#c9d7e7'))
        text(0,111,c['lines'][0],24 if far else 21,INK,True)
        if not far:v.wrapped(d,0,156,c['lines'][2],w,18,29,2,SLATE)
    elif k=='index':
        text(0,28,c['caption'],23 if far else 21,SLATE,True)
        d.line((0,57,w-10,57),fill='#d9e1ec')
    elif k=='line':
        foot=c.get('foot','')
        text(0,28,c['caption'],25 if far else 22,tone,True,w-103 if foot else w-4)
        if foot and not far:right(28,foot,17,SLATE)
        d.line((0,57,w,57),fill='#d9e1ec')
    elif k=='roles':
        data=c['version']
        if data['alert'] or not data['plan']:
            text(0,38,data['alert'] or data['stage'],23,AMBER,True)
        else:
            for j,r in enumerate(data['roles'][2:4]):
                model=j==0
                brief=r['brief']
                if model and '核对活木' in brief:brief='核对活木、采集站与射击塔轮廓'
                if not model and '只核对' in brief:brief='只核对规则与接手顺序'
                a=0 if model else 365
                text(a,21,('模型' if model else '开发')+'  ·  '+r['status'],23,INK,True,299)
                if not tiny:text(a,63,brief,19,SLATE,False,350 if model else 300)
    elif k=='stage':
        if c.get('path'):block(*image_area(c),'')
        else:
            for a in range(4,w-4,20):
                for b in (2,h-3):d.line((a,b,min(a+10,w-4),b),fill='#b2c4da',width=2)
            for a in (2,w-3):
                for b in range(5,h-3,20):d.line((a,b,a,min(b+10,h-3)),fill='#b2c4da',width=2)
        v.label(d,265 if c.get('path') else w/2,h/2,c['caption'],23,tone,True,'mm')
    base.paste(card,(v.PAD,v.PAD))
    return base

