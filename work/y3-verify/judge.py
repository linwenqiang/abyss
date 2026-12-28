"""Independent contracts for the Native-9101 route. No knowledge of mutation labels."""
import argparse
import json
import math
from pathlib import Path
import re
import sys
import time

import cv2
import numpy as np

from evidence import BATTLE, Images, fields, gestures, isolation, require
from run import HERE, save

STEPS = """initial hoverX pickX equipX removeX slot2 equipG removeG home previewA rotateA placeA builtA
heroA previewB placeB builtB selectA hover3 edge3 refocusA center3 denied4 slot3 towerX inspect towerV
heroB rightMove pan panStop center1 center2 wave hoverEnemy chooseEnemy enemyV backHero clearHover
strike reset""".split()


def controls(states,log,check):
    def expect(name, **values):
        for key,want in values.items():
            got=states[name][key]
            ok=math.isclose(float(got),want,abs_tol=.001) if isinstance(want,(int,float)) else got==want
            check(name+'.'+key,ok,got,want)
    expect('initial',wood=8,count=0,selected='hero',speed=450,heroSlots='__####',bagX=1,bagG=1)
    expect('pickX',pick='X')
    expect('equipX',heroSlots='X_####',speed=630,bagX=0)
    expect('removeX',heroSlots='__####',speed=450,bagX=1)
    expect('equipG',heroSlots='_G####',bagG=0)
    expect('removeG',heroSlots='__####',bagG=1)
    expect('previewA',build='preview',wood=8)
    expect('placeA',build='work',wood=7,count=0)
    expect('builtA',build='false',wood=7,count=1,asset=1,hp=144)
    expect('previewB',build='preview',wood=7)
    expect('placeB',build='work',wood=6,count=1)
    expect('builtB',build='false',wood=6,count=2,asset=2)
    expect('selectA',selected='base',asset=1)
    before=states['hover3']
    require((before['selected'],before['asset'],before['a'],before['b'],before['woodOps'],before['wood'])==
            ('base','1','__####','__####','4','6'),'first edge probe lacks a locked slot on asset 1')
    expect('hover3',socket=3,wood=6,tip='点击解锁第_3_槽')
    expect('refocusA',selected='base',asset=1)
    expect('center3',wood=0,woodOps=5,a='___###',b='__####')
    expect('denied4',wood=0,woodOps=5,a='___###',b='__####',socket=4)
    expect('towerX',bagX=0,a='__X###',b='__####')
    expect('towerV',bagX=1,a='___###',b='__####')
    expect('heroB',selected='hero')
    expect('wave',stage='fight',count=2,wood=0)
    expect('strike',hits=1,hp=133)
    expect('reset',round=2,stage='prep',wood=8,count=0,woodOps=0,hits=0,bagX=1,bagG=1,
           heroSlots='__####',target='-',hover='-',a='-',b='-',selected='hero')
    check('reset.newActor',states['reset']['hero']!=states['initial']['hero'])
    for name in ('A','B'):
        duration=float(states['built'+name]['t'])-float(states['place'+name]['t'])
        check('work.seconds'+name,1.7<=duration<=2.6,round(duration,3),'1.7..2.6 including probes')
    for name,r in states.items():
        # Only the hero and two friendly carriers are in the starting inventory.
        items=r['heroSlots']+r['a']+r['b']
        for key in 'XG':
            check('conservation.'+name+'.'+key,items.count(key)+int(r['bag'+key])==1)
        check('distance.'+name,r['distance']=='42')
    ledger=[(x['reason'],x['id'],int(x['delta']),int(x['balance'])) for x in fields(log,'RD_WOOD')]
    expected=[('预扣','1',-1,7),('提交','1',0,7),('预扣','2',-1,6),('提交','2',0,6),('扩槽_3','-',-6,0)]
    check('economy.ledger',ledger==expected,ledger,expected)
    placed=re.findall(r'\[AbyssWall\] PLACE order=(\d+) kind=base x=(-?\d+) y=(-?\d+) yaw=(\d+) model=\w+ paid=(\d+)',log)
    check('construction.snapRotate',placed==[('1','225','125','0','1'),('2','225','-175','90','1')],placed)
    movement=states['rightMove']
    check('rightMove.measured',abs(float(movement['hx'])+425)<4 and abs(float(movement['hy'])-105)<4)
    drift=float(states['panStop']['camX'])-float(movement['camX'])
    check('camera.pan',drift>250,round(drift,1),'>250 cm')
    center=states['center2']
    error=math.hypot(float(center['camX'])-float(center['hx']),float(center['camY'])-float(center['hy']))
    first=states['center1']
    first_error=math.hypot(float(first['camX'])-float(first['hx']),float(first['camY'])-float(first['hy']))
    recenter=log.find('CENTER round=1')
    check('camera.doubleF1',first_error>250 and error<2 and log.count('CENTER round=1')==1 and
          log.find('LAB_INPUT 30 key 112 ')<recenter<log.find('RD_STATE name=center2 '),
          [round(first_error,2),round(error,2)],'first still away, second within 2 cm')
    check('camera.reset',abs(float(states['reset']['camX'])+260)<2)
    actor=states['hoverEnemy']['hover']
    check('enemy.hoverSelect',actor!='-' and states['chooseEnemy']['target']==actor)
    expect('chooseEnemy',selected='enemy')
    expect('enemyV',selected='enemy',target=actor,bagG=1,bagX=1)
    expect('backHero',selected='hero',target='-')
    expect('clearHover',hover='-')
    widgets=fields(log,'RD_WIDGET')
    callbacks=[r['key'] for r in fields(log,'RD_COMMAND')]
    check('widget.engineDispatch',callbacks==[r['key'] for r in widgets]==['PICK_X','Q'],callbacks)
    for r in widgets:
        # Independent artwork table, not the instrumented runtime layout code.
        rect={'PICK_X':(1666.4,1248.7,154.6,55.1),'Q':(938,1245.7,101,97.9)}[r['key']]
        error=max(abs(float(r[k])-v) for k,v in zip('xywh',rect))
        check('widget.rect.'+r['key'],error<=2,error,'<=2 px')
    layout=json.loads((HERE.parent/'v04/ui_v4_slices/layout_hotzones.json').read_bytes())
    polygon=next(s['polygon'] for s in layout['sockets'] if s['v4_index']==3)
    scale=min(2560/1672,1440/941)
    edge=states['edge3']
    x,y=map(int,edge['cursor'].split(','))
    margin=cv2.pointPolygonTest(np.float32(polygon),((x-2560)/scale+1671,941-(1440-y)/scale),True)*scale
    require(margin>2 and (x,y)==(2260,1085),'edge probe outside approved third petal')
    success=(edge['wood'],edge['selected'],edge['asset'],edge['a'],edge['woodOps'],edge['socket'])==(
        '0','base','1','___###','5','3')
    check('hitbox',success,{k:edge[k] for k in ('wood','selected','asset','a','socket')},
          'edge opens slot 3 on asset 1 at a cost of 6')
    return dict(point=[x,y],margin_px=round(margin,2),edge_balance=int(edge['wood']),
                after_retry=int(states['center3']['wood']),edge_selected=edge['selected'],
                drift_cm=round(drift,1),hero_speed=[float(states[k]['speed']) for k in ('initial','equipX','removeX')],
                ledger=ledger)


def bounds(r):
    x,y,w,h=(float(r[k]) for k in 'xywh')
    if r['kind']=='text':
        x-=w/2  # structure_health.lua text anchor is (0.5, 0)
    return x,y,w,h


def overlap(a,b):
    x,y,w,h=bounds(a)
    i,j,k,l=bounds(b)
    return max(0,min(x+w,i+k)-max(x,i)),max(0,min(y+h,j+l)-max(y,j))


def hud(images,states,log,check):
    rows=fields(log,'RD_BOX')
    def group(shot,kind):
        return [r for r in rows if int(r['shot'])==shot and r['kind']==kind]
    tips=[]
    for shot in [2,3]:
        tip,=group(shot,'tip')
        r,g,b=images.crop(shot,*bounds(tip)).transpose(2,0,1)
        ink=int(((r>175)&(g>195)&(b>180)).sum())
        dark=float(((r<36)&(g<55)&(b<75)).mean())
        accent=int(((r<150)&(g>185)&(b>170)).sum())
        tips.append([shot,ink,round(dark,3),accent])
        check('tooltip.pixels.'+str(shot),ink>420 and dark>.60 and accent>160,tips[-1])
    check('tooltip.inventory',states['hoverX']['tip'].startswith('疾锋_[_X_]'))
    check('tooltip.dismissed',not group(4,'tip') and states['inspect']['tip']=='-')
    bars=[r for r in group(4,'sprite') if r['value']=='hp_track']
    labels=group(4,'text')
    require(len(bars)==3 and len(labels)==2, 'missing full-health objects')
    readings=[]
    associated=set()
    for label in labels:
        x,y,w,h=bounds(label)
        bar=min(bars,key=lambda r:math.dist((x+w/2,y+h),(float(r['x'])+float(r['w'])/2,float(r['y']))))
        bx,by,bw,_=bounds(bar)
        if abs(x+w/2-bx-bw/2)<=2 and abs(y-by)<=30:
            associated.add(round(by,2))
        dx,dy=overlap(label,bar)
        def ink(row):
            a,b,c=images.crop(4,*bounds(row)).transpose(2,0,1)
            return int(((a>205)&(b>200)&(c>130)).sum()),int(((b>130)&(b>a+30)&(c<120)).sum())
        text,_=ink(label)
        white,green=ink(bar)
        require(text>40 and green>300 and label['value']=='144/144','bar or glyph evidence missing')
        # Confirm geometry with light glyphs *inside* the actual rendered bar.
        require((dx>2 and dy>2)==(white>35),'bar geometry and rendered glyphs disagree')
        readings.append(dict(text_x=round(x,2),text_y=round(y,2),bar_y=round(float(bar['y']),2),
                             overlap_y=round(dy,2),ink_inside=white,ink=text,green=green))
    check('label',all(s['overlap_y']<=2 for s in readings),readings,'no text inside HP track')
    check('health.labelPlacement',len(associated)==2 and
          all(abs(u-v)<2 for u,v in zip(sorted(associated),(506.79,639.14))),
          sorted(associated),'one anchored label on each building')
    # Independent of the injected text case: investigate contact geometry on the real build.
    sprites=group(6,'sprite')
    tracks=[r for r in sprites if r['value']=='hp_track']
    require(len(tracks)==4,'missing actor at contact')
    # Camera motion between shots 4 and 6 is horizontal. Match each site's
    # track by screen y, then its own label and colored fill by their anchors.
    # Sorting the displayed numbers or widths would miss a swap of the two sites.
    def fill(shot,track):
        x,y,_,_=bounds(track)
        matches=[r for r in group(shot,'sprite') if r['value']=='hp_fill_green'
                 and abs(float(r['x'])-x-3.06)<1 and abs(float(r['y'])-y-3.06)<1]
        require(len(matches)==1,'ambiguous or missing friendly fill')
        return float(matches[0]['w'])
    numerical=[]
    fractions=[]
    for y in (639.14,506.79):
        before,=[b for b in bars if abs(float(b['y'])-y)<=2]
        after,=[b for b in tracks if abs(float(b['y'])-y)<=2]
        x,_,w,_=bounds(after)
        matches=[r for r in group(6,'text') if abs(float(r['x'])-(x+w/2))<=2
                 and abs(float(r['y'])-y)<=30]
        require(len(matches)==1,'cannot associate label with impacted site')
        numerical.append(matches[0]['value'])
        full=fill(4,before)
        require(full>0,'no full health reference')
        fractions.append(round(fill(6,after)/full,4))
    check('health.afterImpact',numerical==['133/144','144/144'],numerical)
    check('health.fill',abs(fractions[0]-133/144)<.005 and abs(fractions[1]-1)<.005,
          fractions,'lower 133/144, upper 144/144')
    collisions=[]
    for i,a in enumerate(tracks):
        for b in tracks[i+1:]+[r for r in sprites if r['value'].startswith('icon_')]:
            dx,dy=overlap(a,b)
            if min(dx,dy)>2:
                collisions.append(dict(first=a['i'],second=b['i'],kind=b['value'],width=round(dx,2),height=round(dy,2)))
    return dict(tips=tips,labels=readings,contact_boxes=collisions,after_hp=numerical,
                fill_ratios=fractions)


def combat(images,states,log,check):
    ticks=fields(log,'RD_TICK')
    swing,=fields(log,'RD_SWING')
    raw=re.findall(r'\[AbyssWall\] HIT ([^\n]+)',log)
    require(len(raw)==1,'expected first physical strike only')
    hit=dict(re.findall(r'(\w+)=(\S+)',raw[0]))
    actor=states['chooseEnemy']['target']
    require([int(v['i']) for v in ticks]==list(range(1,len(ticks)+1)),'sparse or reordered logic samples')
    require(len(ticks)>45 and all(t['actor']==actor for t in ticks) and swing['actor']==hit['source']==actor,
            'swapped actor identities')
    check('combat.model',all(t['model']=='134255819' for t in ticks))
    check('combat.target',swing['target']==hit['target']=='1' and swing['seq']==hit['seq']=='1')
    start=float(swing['t'])
    impact=float(hit['t'])
    delay=impact-start
    # The approved fin hits at frame 11 of a 24 fps clip. 30 Hz logic / .05 s
    # combat callbacks may quantize the hit up to two simulation frames later.
    check('combat.hitTime',11/24-.002<=delay<=11/24+.068,round(delay,3),'11/24 + quantization')
    check('combat.hp',[float(hit[k]) for k in ('before','actual','after')]==[144,11,133])
    check('combat.phases',any(t['moving']=='true' and t['pose']=='walk' for t in ticks) and
          any(t['pose']=='idle1' and t['hits']=='1' for t in ticks))
    times=[float(t['t']) for t in ticks]
    intervals=[b-a for a,b in zip(times,times[1:])]
    # A .033 timer is slightly shorter than 1/30. It may fire twice in
    # the same logic frame. Preserve stamp indices without counting a
    # repeated observation as two independent frames.
    duplicates=[]
    for j,dt in enumerate(intervals):
        if dt==0:
            def sample(row):
                return {k:v for k,v in row.items() if k!='i'}
            require(sample(ticks[j])==sample(ticks[j+1]),'conflicting samples at one timestamp')
            duplicates.append(j+2)
        else:
            require(.02<dt<.05,'gap in 30 Hz telemetry')
    require(len(duplicates)<=math.ceil(len(ticks)/90),'stale logic clock')
    positions=[(float(r['x']),float(r['y'])) for r in ticks]
    max_step=max(math.dist(a,b) for a,b in zip(positions,positions[1:]))
    check('combat.continuity',max_step<=15,max_step,'<=15 cm per sample')
    locked=[]
    for row in ticks:
        if row['target']=='-':
            continue
        x,y=float(row['x']),float(row['y'])
        tx,ty=float(row['tx']),float(row['ty'])
        require((tx,ty)==(225,125) and row['target']=='1','windup target mismatch')
        expected=math.degrees(math.atan2(tx-x,ty-y))
        diff=abs((float(row['yaw'])-expected+180)%360-180)
        locked.append((int(row['i']),diff))
    require(len({times[i-1] for i,_ in locked})>=15,'windup not observed')
    check('combat.stationary',max(math.dist(positions[i-1],positions[locked[0][0]-1]) for i,_ in locked)<2)
    peak=max(v for _,v in locked)
    bad=[i for i,v in locked if v>15]
    views=[]
    walk=[]
    changed=[]
    last_pose=None
    previous_time=None
    for idx,key,rgb in images.burst:
        require(1<=idx<=len(ticks),'burst has no matching game sample')
        t=ticks[idx-1]
        x=round(float(t['px']))-BATTLE[0]
        y=round(float(t['py']))-BATTLE[1]
        roi=rgb[y-35:y+14,x-80:x+80,:].astype(np.int16)
        require(roi.shape==(49,160,3),'actor cropped')
        r,g,b=roi.transpose(2,0,1)
        # Model 134255819 only. Warm head tips relative to the blue body. Avoid
        # the reddish HP stripe and the text by testing below that HUD band.
        warm=(r>150)&(g<r*.76)&(b<r*.87)&(g>b*.63)
        cyan=(b>140)&(g>125)&(b>r+75)&(g>r+40)
        if t['target']=='-':
            if t['moving']=='true' and t['pose']=='walk':
                require(int(cyan.sum())>=95,'walking model not visible')
                offset=float(np.median(np.where(cyan)[1]))-80
                walk.append((idx,x,offset))
            continue
        # Post-impact motion cannot repair a frozen windup. Count only
        # different simulation instants strictly before first damage.
        if t['hits']=='0' and float(t['t'])<impact and t['t']!=previous_time:
            if last_pose is not None:
                changed.append(round(float(np.abs(roi-last_pose).mean()),2))
            last_pose=roi
            previous_time=t['t']
        if int(warm.sum())<24 or int(cyan.sum())<95:
            continue
        head=round(float(np.median(np.where(warm)[1]))-80,1)
        views.append(dict(id=key,sample=idx,head_x=head,t=float(t['t']),yaw=float(t['yaw'])))
    if images.mode=='legacy':
        require(not images.burst,'unexpected dense capture')
    else:
        ids=[idx for idx,_,_ in images.burst]
        require(len(set(ids))>=14 and len(views)>=3,'insufficient real window frames')
        require(max(b-a for a,b in zip(ids,ids[1:]))<=10,'burst interrupted')
        require(len(set(s for s,_,_ in walk))>=6,'walk not observed')
        # A blue body can shift slightly within its animation. Check screen
        # travel as well as game coordinates. A frozen mesh is not a valid walk.
        check('motion.walk',walk[0][1]-walk[-1][1]>120 and
              all(abs(d)<25 for _,_,d in walk) and
              all(x1+d1<=x0+d0+8 for (_,x0,d0),(_,x1,d1) in zip(walk,walk[1:])),walk)
        require(len(changed)>=2,'fewer than three unique pre-impact window frames')
        check('motion.attackChanged',sum(d>5 for d in changed)>=2,changed)
        near=[v for v in views if start-.04<=v['t']<=impact+.04]
        require(len(near)>=3 and len({v['sample'] for v in near})>=3,'windup missing from window samples')
        reversed_samples=[v for v in views if v['head_x']>12]
        # The diagnostic UI and mesh need not update in lockstep. Demand at
        # least one visual corroboration, not exact frame equality.
        require(bool(bad)==bool(reversed_samples),'camera and actual facing disagree: review')
        if bad:
            require(any(min(abs(v['sample']-i) for i in bad)<=2 for v in reversed_samples),
                    'wrong timing for direction change')
        check('turn',peak<=15,round(peak,2),'<=15 degrees during target lock')
    return dict(actor=actor,model=int(swing['model']),start=start,hit=impact,delay_s=round(delay,3),
                hp=[float(hit[k]) for k in ('before','after')],
                logic_samples=len(set(times)),repeat_ids=duplicates,
                max_step_cm=round(max_step,3),max_error_deg=round(peak,3),
                walk_frames=len(walk),walk_max_offset_px=max((abs(d) for _,_,d in walk),default=None),
                attack_frame_mad=changed,wrong_direction_samples=bad,window_views=views)


def evaluate(folder):
    folder=Path(folder).resolve()
    start=time.perf_counter()
    meta=json.loads((folder/'manifest.json').read_bytes())
    log=(folder/'engine.log').read_text('utf8')
    guard=isolation(folder,meta,log)
    stream=fields(log,'RD_STATE')
    require([s['name'] for s in stream]==STEPS,'route missing or reordered')
    states={s['name']:s for s in stream}
    wire=gestures(folder,guard['pid'],log,states)
    images=Images(folder,meta,log)
    checks={}
    def check(name,ok,observed=None,expected=None):
        require(name not in checks,'duplicate contract '+name)
        checks[name]=True if ok else dict(observed=observed,expected=expected)
    ops=controls(states,log,check)
    ui=hud(images,states,log,check)
    fight=combat(images,states,log,check)
    gaps=[]
    if 'MODEL_UNAVAILABLE' in log:
        gaps.append('preview_model_unavailable')
    if ui['contact_boxes']:
        gaps.append('contact_overlay')
    failures={k:v for k,v in checks.items() if v is not True}
    mode=meta['capture']
    # Old capture timing control lacks a dense burst and cannot be a full acceptance.
    status='failed' if failures else 'timing_only' if mode=='legacy' else 'review' if gaps else 'passed'
    return dict(schema=1,tag=folder.name,status=status,mode=mode,reference=meta['reference'],build=meta['build'],
                checks=len(checks),failures=failures,review=gaps,
                guard=guard,inputs=wire,controls=ops,hud=ui,combat=fight,images=images.metrics(),
                timing=dict(prepare_s=meta['prepare_s'],client_s=meta['client_s'],
                            scene_s=float(fields(log,'RD_END')[0]['t'])-float(states['initial']['t']),
                            judge_s=round(time.perf_counter()-start,3)))


def assess(folder):
    try:
        return evaluate(folder)
    except (OSError,ValueError,KeyError,IndexError,TypeError,cv2.error) as exc:
        return dict(status='incomplete',reason=str(exc))


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder',type=Path)
    parser.add_argument('--save',action='store_true',help='also save result.json')
    parser.add_argument('--strict',action='store_true',help='review observations return 1 as well')
    args=parser.parse_args()
    result=assess(args.folder)
    if args.save and args.folder.is_dir():
        save(args.folder/'result.json',result)
        from dashboard import single
        single(args.folder,result)
    print(json.dumps(result,ensure_ascii=False,indent=2))
    if result['status'] in ('incomplete','timing_only'):
        return 2
    return int(bool(result['failures']) or args.strict and bool(result['review']))


if __name__=='__main__':
    sys.exit(main())
