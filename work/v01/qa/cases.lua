local wall=require 'wall'
local cam=require 'camera02'
local P=y3.point.create
local h,started,spawned
local function right(x,y) ground(x,y);advance(.12) end
local function place(x,y,ui)
    wx,wy=x,y
    left(x,y,ui);advance(.12)
end
local function pressKey(k) key(k);advance(.12) end
local function monsters()
    local out={}
    for _,u in ipairs(units) do
        if u.exist and u.key==520020 and u.hp>0 then out[#out+1]=u end
    end
    return out
end
local function die(u)
    u.hp=0
    emit('ET_UNIT_DIE',{__unit_id=u.id,__unit=u})
    advance(.12)
end
local function reset()
    if panel.open then page('off') end
    cursor(W/2,540)
    pressKey('R')
    h=units[#units]
    check('R left one healthy hero and no build or collisions',
        h.key==520010 and h.hp==160 and living()==1 and at(h.pos,-260,105) and
        wall.wood()==5 and wall.count()==0 and wall.count('core')==0 and next(ghosts)==nil
        and countCells()==0 and not view.build and (baseline or view.stage=='ready'))
end
local function start(n,prefix)
    if baseline then return end
    assert(not panel.open)
    pressKey((prefix or 'KEY_')..n)
    check('selected east group '..n,has(n..' 只巨蝎'))
    started=now
    pressKey('SPACE')
    assert(view.stage=='prep' and #monsters()==0,view.stage)
end
local function to(t)
    assert(now<t,'clock already at '..now..', target '..t)
    advance(t-now)
end
local function spawn(n)
    to(started+29.96)
    check('no early spawn',#monsters()==0 and view.stage=='prep')
    to(started+30.17)
    spawned=started+30
    local group=monsters()
    assert(#group==n and view.stage=='fight',('fight expected %d, got %d in %s'):format(n,#group,view.stage))
    local ys={[105]=true,[-115]=n==3,[325]=n==3}
    for _,u in ipairs(group) do
        local y=u.start:get_y()
        check('unique fixed east point '..y,u.start:get_x()==940 and ys[y] and u.owner:get_id()==31 and u.hp==162 and u.attrs['物理攻击']==18)
        ys[y]=false
    end
    to(spawned+.92)
    for _,u in ipairs(group) do check('no pursuit before 1s',u.cmd=='idle' or u.cmd=='stop') end
    to(spawned+1.25)
    return group
end
local function select(kind,x,y)
    wx,wy=x,y
    pressKey('B')
    assert(view.build=='menu','B not opening menu in '..tostring(view.stage))
    pressKey(kind=='wall' and 'Q' or 'E')
    assert(view.build=='preview' and wall.kind()==kind,nodeText())
end
local function grid(x,y,valid)
    local found={}
    for _,n in ipairs(children) do
        if visible(n) and n.text=='■' and not n.intercepts and (n.green>n.red)==valid then
            local a=(n.x*height/1080-width/2)*2+focus:get_x()
            local b=(n.y*height/1080-height/2)*2+focus:get_y()
            found[('%d,%d'):format(math.floor(a+.5),math.floor(b+.5))]=true
        end
    end
    for i=-1,1 do for j=-1,1 do if not found[(x+i*50)..','..(y+j*50)] then return false end end end
    return true
end
local function footprint(x,y)
    for i=-1,1 do for j=-1,1 do if not cells[(x+i*50)..','..(y+j*50)] then return false end end end
    return true
end
local function ghost(key,x,y,yaw)
    for obj in pairs(ghosts) do
        if obj.key==key and obj.point.x==x and obj.point.y==y and obj.angle==yaw then return true end
    end
end
local function dist(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
-- Integrate real issued waypoints with fixed test speed. Never jump directly over a wall.
local function drive(u,seconds,goal)
    for i=1,math.ceil(seconds/.04) do
        local d=u.cmd=='move' and u.dest or (goal and u.cmd==goal and goal.pos)
        if not d then return false end
        local old=u.pos
        local length=dist(old,d)
        if goal and u.cmd==goal and length<=115 then return true end
        if length>0 then
            local step=math.min(1,14/length)
            local q=P(old:get_x()+(d:get_x()-old:get_x())*step,old:get_y()+(d:get_y()-old:get_y())*step)
            assert(y3.ground.get_collision(q)==0,'path cuts through occupied cells')
            u.pos=step==1 and d or q
        end
        advance(.04)
    end
    return false
end
local function arrive()
    assert(h.cmd=='move' or tostring(wall.status()):find('施工'),'no approach '..nodeText())
    drive(h,6)
    assert(tostring(wall.status()):find('施工'),'did not reach work '..tostring(wall.status()))
end
local function build(kind,x,y,turn)
    local cost=kind=='wall' and 1 or 2
    local wood,count,collision=wall.wood(),wall.count(kind),countCells()
    select(kind,x,y)
    if turn then pressKey('T') end
    place(x,y)
    arrive()
    advance(1.72)
    check('no early charge or collision',wall.wood()==wood and wall.count(kind)==count and countCells()==collision)
    advance(.5)
    local ok=wall.count(kind)==count+1 and wall.wood()==wood-cost and not view.build
    if kind=='wall' then
        local amount,u=living(520002)
        ok=ok and amount==count+1 and at(u.pos,x,y) and footprint(x,y) and countCells()==collision+9
    else
        ok=ok and ghost(134270153,x,y,0) and countCells()==collision
    end
    check('committed once '..kind..' '..x..','..y,ok)
    assert(ok,nodeText())
end
local cases={}
function cases.fallback()
    for _,condition in ipairs({'normal','nil','error','missing'}) do
        reset()
        start(1)
        modelFault=condition
        GameAPI.create_model_on_point=condition~='missing' and preview or nil
        select('wall',175,125)
        check('projected green 3x3 with preview '..condition,grid(175,125,true))
        place(175,125)
        print('TRACE',condition,'after click',view.build,h.cmd,wall.status(),nodeText())
        check(condition..' preview allows walk',h.cmd=='move')
        if h.cmd=='move' then arrive();advance(2.24) end
        check(condition..' preview allows actual wall',wall.count()==1 and living(520002)==1 and wall.wood()==4 and footprint(175,125))
        modelFault=nil
        GameAPI.create_model_on_point=createModel
    end
end
function cases.menu()
    if not panel.open then page('list') end
    pressKey('SPACE')
    check('F7 blocks starting',view.stage=='ready')
    page('camera');pressKey('SPACE')
    check('F8 blocks starting',view.stage=='ready')
    pressKey('ESCAPE')
    check('ESC dismisses panel',not panel.open)
    pressKey('B');pressKey('Q');right(540,105)
    check('no building or movement before start',not view.build and h.cmd~='move' and not wall.kind())
    button(2)
    check('explicit HUD start enters prep',view.stage=='prep')
    pressKey('Q');pressKey('E')
    check('quick keys ignored outside menu',not wall.kind() and not view.build)
    wx,wy=151,111
    button(4)
    check('HUD B opens just menu',has('建造列表') and not next(ghosts) and view.build=='menu')
    click(W-161*hs,172*hs)
    check('HUD row enters preview with no click-through',view.build=='preview' and h.cmd~='move'
        and ghost(134268084,175,125,90) and grid(175,125,true) and not has('建造列表'))
    page('camera');cursor(cn(230,176));place(175,125)
    check('unswallowed panel click cannot land construction',view.build=='preview' and h.cmd~='move')
    page('off')
    place(175,125,true)
    check('swallowed field click ignored',view.build=='preview' and h.cmd~='move')
    wx,wy=-260,105;advance(.18)
    check('red under hero',grid(-275,125,false))
    for _,p in ipairs({{-260,105},{940,105},{940,325},{940,-115},{3500,105},{-3500,105}}) do
        place(p[1],p[2])
        check(('forbidden footprint %d,%d rejected'):format(table.unpack(p)),wall.wood()==5 and countCells()==0 and view.build=='preview' and h.cmd~='move')
    end
    wx,wy=151,111;advance(.19)
    check('valid grid recovers',grid(175,125,true))
    pressKey('T')
    check('turn rotates model around same grid',ghost(134268084,175,125,0))
    place(151,111)
    check('walk issued after good click',h.cmd=='move')
    advance(2.12)
    check('no build from time alone',wall.count()==0 and countCells()==0 and wall.wood()==5)
    arrive();advance(2.16)
    local n,u=living(520002)
    check('built wall and 9 collisions match preview',n==1 and at(u.pos,175,125) and u.yaw==0 and footprint(175,125) and wall.wood()==4 and not next(ghosts))
    select('wall',325,125);pressKey('T')
    check('extension retains axis',ghost(134268084,325,125,0))
    place(325,125);arrive();advance(2.16)
    check('east continuation follows original axis',wall.count()==2 and footprint(325,125) and countCells()==18)
end
function cases.cancel()
    for _,phase in ipairs({'menu','preview','walk','work'}) do
        for _,input in ipairs({'RIGHT','B','S'}) do
            reset();start(1)
            if phase=='menu' then pressKey('B') else select('wall',175,125) end
            if phase=='walk' or phase=='work' then place(175,125) end
            if phase=='work' then arrive();advance(1.12) end
            local mode,cmd,dest=view.build,h.cmd,h.dest
            pressKey('SPACE');pressKey('M')
            check(phase..' ignores space and M',view.build==mode and not view.aim and h.cmd==cmd and h.dest==dest)
            if input=='RIGHT' then right(373,862) else pressKey(input) end
            advance(2.25)
            check(phase..' '..input..' cancels without moving or spending',
              h.cmd~='move' and not view.build and not wall.kind() and wall.wood()==5 and not next(ghosts) and countCells()==0)
        end
    end
    for _,errorKind in ipairs({'spawn','collision','drift'}) do
        reset();start(1)
        fault=errorKind;drift=errorKind=='drift' and 'fail' or nil
        select('wall',175,125);place(175,125);arrive();advance(2.28)
        check(errorKind..' failure rolls back partial construction',living(520002)==0 and countCells()==0 and wall.wood()==5 and wall.count()==0 and not next(ghosts))
        drift=nil;fault=nil
    end
end
local function before(a,b)
    adjustedDamage=nil
    emit('ET_UNIT_BE_HURT_BEFORE_APPLY',{__damage=18,__source_unit=a,__target_unit=b,__unit_id=b.id})
    return adjustedDamage
end
local function route(u,goal,label)
    local a,b=u.pos,goal.pos
    local ok=drive(u,10,goal)
    local points={}
    for _,issued in ipairs(u.issued) do
        if issued.kind=='walk' then
            table.insert(points,('%.1f,%.1f'):format(issued.dest:get_x(),issued.dest:get_y()))
        end
    end
    print('ROUTE',label,table.concat(points,' / '),'reached',ok,'attacks',u.attacks)
    check(label..' gets around wall and closes to attack',ok and u.cmd==goal and before(u,goal)==nil)
    return ok
end
function cases.walls()
    for _,run in ipairs({{1,1},{3,1},{3,-1}}) do
        local n,sign=table.unpack(run)
        reset();start(n)
        build('wall',175,125)
        select('wall',175,125);place(175,125)
        check('duplicate stays in preview',view.build=='preview' and wall.wood()==4)
        place(325,125)
        check('right-angle extension rejected',view.build=='preview' and countCells()==9)
        pressKey('S')
        build('wall',175,125+150*sign)
        build('wall',175,125+300*sign)
        h.pos=P(-260,105)
        map(1900,-700)
        local group=spawn(n)
        local center
        for _,u in ipairs(group) do
            if u.start:get_y()==105 then center=u end
        end
        assert(center)
        check('pre-hit melee veto both ways across wall',before(h,center)==0 and before(center,h)==0)
        for i,u in ipairs(group) do
            route(u,h,('sign %d group %d monster %d'):format(sign,n,i))
        end
        for _,u in ipairs(group) do u.pos=u.start end
        pick(center);advance(.1)
        route(h,center,('hero versus group %d sign %d'):format(n,sign))
    end
    reset();start(1)
    for _,y in ipairs({125,275,-25,425,-175}) do build('wall',175,y) end
    check('5 segments / 45 unique grid cells / zero wood',countCells()==45 and wall.wood()==0 and wall.count()==5)
    pressKey('B');pressKey('Q');pressKey('E')
    check('zero wood permits browsing but not committing',view.build=='menu' and has('已建满') and has('还差 2 木') and not wall.kind())
end
function cases.core()
    reset();start(1)
    build('core',-75,-75)
    select('wall',-75,-75);place(-75,-75)
    check('nonblocking core still has footprint',view.build=='preview' and countCells()==0 and wall.wood()==3)
    pressKey('B');pressKey('B');pressKey('E')
    check('core limit explained',view.build=='menu' and has('已建满'))
    pressKey('B')
    h.pos=P(-260,105);h.hp=110
    to(started+29.8)
    check('no prep healing',h.hp==110)
    local m=spawn(1)[1]
    check('one heal at 1s',h.hp==114)
    h.pos=P(-75,-426)
    advance(1)
    check('no heal at radius 351',h.hp==114)
    h.pos=P(-75,-425)
    advance(1)
    check('heal at radius 350',h.hp==118)
    h.hp=158;advance(1)
    check('capped at full HP, HUD effective amount',h.hp==160 and has('累计回血 10'))
    hit(m,h);advance(.15)
    check('first hit and live HP',has('首次受击') and h.hp==142 and has('142 / 160'))
    die(m);advance(3)
    check('win freezes healing',view.stage=='win' and h.hp==142)
    reset();start(1)
    check('previous first hit survives reset',has('上局首次受击'))
end
function cases.pursuit()
    for _,n in ipairs({1,3}) do
        reset();start(n,'NUM_')
        pressKey('SPACE');pressKey(n==3 and 'KEY_1' or 'NUM_3')
        right(-970,-480)
        h.pos=h.dest
        map(3450,-3400)
        page('list')
        local group=spawn(n)
        check('timer and spawn continue while F7 is open',panel.open and #monsters()==n)
        page('off')
        for _,u in ipairs(group) do
            check('each monster proactively targets hero',u.cmd==h and u.attacks>=1)
            check('open field chase can reach hero',drive(u,9,h))
        end
        local first=group[1]
        pressKey('S');hit(first,h);advance(.52)
        check('manual stop respected while hit',h.cmd=='stop')
        right(770,-350);hit(first,h);advance(.4)
        check('move respected while hit',h.cmd=='move' and at(h.dest,770,-350))
        pressKey('M');place(-202,500)
        check('M and left walk',h.cmd=='move' and at(h.dest,-202,500))
        h.pos=h.dest;advance(1.1)
        first.pos=P(-22,500)
        hit(first,h);advance(.28)
        check('idle victim returns fire',h.cmd==first and h.hp==106)
        die(h);advance(.25)
        check('defeat freezes living units',has('倒下') and view.stage~='fight' and first.cmd=='stop')
        check('post-defeat damage blocked',before(first,h)==0)
        pressKey('B');pressKey('SPACE');right(510,410)
        check('no post-defeat building or orders',not view.build and h.cmd~='move')
    end
end
function cases.targets()
    reset();start(3)
    local g=spawn(3)
    local a,b,c=table.unpack(g)
    a.pos=P(130,120);b.pos=P(710,480);c.pos=P(-45,-65)
    local initial=h.attacks
    ground(130,120);pick(b);advance(.12)
    check('native unit wins over conflicting ground event once',h.cmd==b and h.attacks==initial+1)
    pick(a);ground(710,480);advance(.12)
    check('reversed order switches targets once',h.cmd==a and h.attacks==initial+2)
    pick(b);ground(710,480,true);advance(.12)
    check('swallowed event consumes companion unit report',h.cmd==a and h.attacks==initial+2)
    pressKey('SPACE')
    check('space keeps valid target',h.cmd==a)
    right(710,480)
    check('ground body selects second target',h.cmd==b)
    -- Build a projected point from the known raised claw geometry, not pointer.hit.
    c.pos=P(-760,-620)
    local r=math.rad(c.yaw)
    local dx=(225*math.sin(r)+117*math.cos(r))*1.2
    local dy=(225*math.cos(r)-117*math.sin(r)+72*.75)*1.2
    right(-760+dx,-620+dy)
    check('raised claw selects its owner',h.cmd==c)
    right(-1490,-720)
    check('adjacent empty ground means move',h.cmd=='move' and at(h.dest,-1490,-720))
    pick(c);advance(.12)
    die(c)
    check('target death does not end three-enemy encounter',view.stage=='fight' and has('剩余巨蝎 2 / 3') and #monsters()==2)
    pressKey('SPACE')
    check('dead target replaced by nearest living enemy',h.cmd==a)
    die(b)
    check('unrelated death leaves last lock active',view.stage=='fight' and h.cmd==a and has('剩余巨蝎 1 / 3'))
    die(a)
    check('last death wins exactly once',view.stage=='win' and has('胜利') and h.cmd=='stop')
    pressKey('SPACE');pressKey('B');right(105,462)
    check('no post-win movement, construction or respawn',view.stage=='win' and #monsters()==0 and h.cmd=='stop' and not view.build)
    reset();start(1)
    a=spawn(1)[1]
    h.hp=0;die(a)
    check('simultaneous deaths lose',has('倒下') and view.stage~='win')
end
function cases.construction()
    reset();start(3)
    local enemies=spawn(3)
    local a,b=table.unpack(enemies)
    button(4);hit(a,h);advance(.2)
    check('can build while attacked, no invulnerability',view.build=='menu' and h.hp==142 and h.cmd~='move' and h.attacks==0)
    wx,wy=175,125
    click(W-161*hs,172*hs)
    hit(a,h);advance(.2)
    check('preview takes damage without retaliation',view.build=='preview' and h.hp==124 and h.attacks==0)
    place(175,125);hit(a,h);advance(.15)
    check('approach not replaced by retaliation',h.cmd=='move' and view.build=='work')
    arrive();advance(1)
    hit(a,h);advance(.16)
    check('construction not replaced by retaliation',h.cmd=='stop' and h.attacks==0 and view.build=='work')
    b.pos=P(175,125)
    advance(1.21)
    check('enemy walking into site before commit cancels it free',wall.count()==0 and countCells()==0 and wall.wood()==5 and not next(ghosts))
    b.pos=b.start
    h.pos=P(-260,105)
    build('wall',175,125)
    h.pos=P(-260,105)
    advance(.25)
    for _,u in ipairs(enemies) do
        if u.start:get_y()==105 then
            check('in-flight chase reroutes after first wall',u.cmd=='move' and before(u,h)==0)
            route(u,h,'active combat new wall')
        end
    end
    reset();start(1)
    local m=spawn(1)[1]
    select('wall',175,125);place(175,125);arrive();advance(.62)
    die(m);advance(3)
    check('victory cancels unfinished construction',wall.count()==0 and countCells()==0 and wall.wood()==5 and not next(ghosts))
end
function cases.reset()
    reset();start(3)
    to(started+29.9);reset();advance(3)
    check('pre-spawn R kills old timer',living()==1 and view.stage=='ready')
    start(3);to(started+30.23)
    local old=monsters()
    assert(#old==3)
    reset();advance(1.6)
    for _,u in ipairs(old) do check('R removes old unit and pending pursuit',not u.exist and u.attacks==0) end
    start(3);build('wall',175,125);build('core',-325,-175)
    local stale=spawn(3)[1]
    local prior=h
    select('wall',175,275);place(175,275);arrive();advance(.8)
    reset();advance(3)
    emit('ET_UNIT_DIE',{__unit_id=stale.id,__unit=stale})
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=18,__source_unit=stale,__target_unit=prior,__unit_id=prior.id})
    advance(.3)
    check('no delayed construction, healing, death or attack',living()==1 and h.hp==160 and h.attacks==0 and wall.wood()==5 and view.stage=='ready' and countCells()==0 and not next(ghosts))
    for i=1,24 do
        key('R');key('KEY_3');key('SPACE');key('B');key('Q');left(175,125);key('R')
    end
    advance(32)
    check('24 rapid restarts drain old events',living()==1 and view.stage=='ready' and not view.build and wall.wood()==5 and countCells()==0 and not next(ghosts))
    start(1)
    local a=spawn(1)[1]
    check('one fresh attack after repeated restarts',a.attacks==1)
end
local function imageOnce(id)
    local found
    for _,n in ipairs(children) do
        if n.image==id and visible(n) then assert(not found,'duplicate image '..id);found=n end
    end
    return found
end
local function box(n,x,y,w,h)
    if not n or not visible(n) then return false end
    local a,b=bounds(n)
    return math.abs(a-x)<.1 and math.abs(b-y)<.1 and math.abs(n.w-w)<.1 and math.abs(n.h-h)<.1
end
function cases.console()
    local ids=require 'ui_images'
    local hp=ui['CommandHUD.hp_clip']
    local x=W/2-400*hs
    local function near(v,r) return math.abs(v-r)<.1 end
    check('adopted camera profile, 4200 fast and immediate center',distance==4200 and store.load().seq==10 and store.load().speed==3 and store.load().center_ms==0)
    check('borderless startup',windows[1]=='window_mode_full_screen')
    check('deck and status anchored',box(imageOnce(ids.deck),x,0,800*hs,142*hs) and box(imageOnce(ids.top),W/2-362*hs,1080-48*hs,724*hs,48*hs))
    check('minimap is real, deck and restart have margins',
        box(ui['GameHUD.mini_map.mini_map_o.mini_map_1'],0,0,202*hs,202*hs) and
        x>264*hs and x+800*hs<W-254*hs and box(imageOnce(ids.reset),W-254*hs,0,254*hs,91*hs))
    check('portrait and power, empty skills',imageOnce(ids.portrait).parent==ui['CommandHUD.portrait_clip']
        and has('36') and has(h:get_name()) and not ui['CommandHUD.block'].visible and not imageOnce(906203))
    check('health full and clipped',box(hp,x+187*hs,34*hs,356*hs,20*hs) and has('160 / 160') and imageOnce(ids.health_fill).parent==hp)
    page('off')
    map(-6000,5100);advance(.2)
    check('minimap clamp',at(focus,-3500,3500))
    pressKey('F1');pressKey('F1')
    check('double F1',at(focus,-260,105))
    map(1990,-1500);down('F1');advance(.23)
    check('no premature follow',at(focus,1990,-1500))
    advance(.42)
    check('long press to follow',at(focus,-260,105))
    up('F1');map(1223,-1350);advance(.5)
    check('release F1 restores free pan',at(focus,1223,-1350))
    middle('DOWN',0,0);middle('move',75,-100);middle('UP',75,-100)
    check('middle drag',at(focus,1148,-1250))
    map(0,3500);mouseY=.999;advance(.23)
    check('edge badge at boundary',has('镜头已到地图边界') and focus:get_y()==3500)
    mouseY=.001;advance(.13)
    check('reverse edge moves immediately',not has('镜头已到地图边界') and focus:get_y()<3500)
    mouseY=-.08;advance(.28)
    check('outside window disarms edge',cam.edgeReport():find('edge=window_exit'))
    mouseY=.5;advance(.2)
    page('camera')
    check('console at designated position',box(imageOnce(ids.panel),16*cs,1080-544*cs,564*cs,456*cs))
    local slider=press(cn(369,86));advance(.09)
    check('live preview, no writes on drag',distance==2550 and store.load().seq==10 and panel.captured)
    local fx,fy=focus:get_x(),focus:get_y()
    cursor(2,200);ground(310,105);map(1350,10);advance(.12)
    check('saturated drag suppresses move, minimap and edge',distance==900 and at(focus,fx,fy) and h.cmd~='move')
    release(slider)
    check('drag commits once on release',store.load().seq==11 and store.load().distance==900 and not panel.captured)
    tap(52,427)
    check('undo restores 4200',distance==4200 and store.load().seq==12)
    tap(510,139)
    local seq=store.load().seq
    tap(303,189)
    check('disabled speed unavailable',store.load().edge==0 and store.load().seq==seq and imageOnce(ids.rail).alpha==95)
    tap(510,139)
    check('restores fast profile on re-enable',store.load().edge==1 and store.load().speed==3)
    local title=press(cn(180,25));cursor(W,0);advance(.08)
    local ox,oy=bounds(imageOnce(ids.panel))
    check('title drag clamped',near(ox+564*cs,W) and oy>=271.9)
    key('ESCAPE');release(title)
    check('Escape restores panel position',box(imageOnce(ids.panel),16*cs,1080-544*cs,564*cs,456*cs))
    tap(477,25)
    check('collapse retains only title',panel.collapsed and imageOnce(ids.header) and not imageOnce(ids.panel))
    tap(477,25)
    tap(355,427);tap(355,427)
    check('manual window toggle back and forth',windows[2]=='full_screen' and windows[3]=='window_mode_full_screen')
    page('off');start(3)
    local g=spawn(3)
    pressKey('S');page('camera')
    local b=g[2]
    for _,pos in ipairs({{W/2,15},{25*hs,45*hs},{232*hs,44*hs},{W-26,42},{W/2,1060},{66*hs,1080-24*hs},{cn(300,200)}}) do
        cursor(table.unpack(pos));pick(b,true);ground(555,555);pick(b);advance(.04)
        check(('unswallowed UI blocks native + ground %.0f %.0f'):format(table.unpack(pos)),h.cmd=='stop' and h.attacks==0 and not b.outline)
    end
    cursor(100*hs,100*hs);map(1734,1489);advance(.06)
    check('minimap pans with panel open',at(focus,1734,1489))
    cursor(305*hs,38*hs);right(-380,210)
    check('visible field by minimap receives movement',h.cmd=='move' and at(h.dest,-380,210))
    page('off')
    pick(b,true);advance(.13)
    check('left selects, no attack or HP swap',b.outline and h.attacks==0 and has('160 / 160'))
    click(x+89*hs,60*hs)
    check('portrait restores hero, no camera move',not b.outline and at(focus,1734,1489))
    h.hp=80;advance(.18)
    check('half HP reflected',box(hp,x+187*hs,34*hs,178*hs,20*hs) and has('80 / 160'))
    die(h)
    check('zero HP hides bar',not hp.visible and has('0 / 160'))
    local w0,h0=width,height
    width,height=1440,900
    advance(.2)
    local sc=math.min(1080/941,width*1080/height/1672)
    check('post-loss resize keeps deck centered and restart aligned',box(imageOnce(ids.deck),width*540/height-400*sc,0,800*sc,142*sc)
        and box(imageOnce(ids.reset),width*1080/height-254*sc,0,254*sc,91*sc) and not hp.visible)
    width,height=w0,h0;advance(.2)
    button(5)
    check('HUD reset clears roster and restores HP',living()==1 and not h.exist and not b.exist and not imageOnce(906203) and has('160 / 160') and hp.visible)
end
local function disk()
    local seq,marks,body=0,nil,nil
    for i=1,2 do
        local fp=io.open(arg[9]..'/abyss_checklist_0330_'..i..'.txt','rb')
        if fp then
            local raw=fp:read('a');fp:close()
            local n,flags,data,tail=raw:match('^ABYSS0330 (%d+) ([012]+)\n(.-)END (%d+)\n$')
            assert(n and n==tail and #flags==6,raw)
            if tonumber(n)>seq then seq,marks,body=tonumber(n),flags,data end
        end
    end
    return marks,body
end
function cases.feedback()
    if not panel.open or panel.page~='list' then page('list') end
    check('separate 0330 feedback starts all pending',has('0/6') and not disk())
    for i=1,6 do listClick(i,false) end
    local marks,body=disk()
    check('six explicit failures save to 0330',marks=='222222' and has('6/6'))
    assert(body,nodeText())
    print('FEEDBACK',body)
    local rows=0
    for line in body:gmatch('[^\n]+') do
        rows=rows+1
        check('diagnostics '..rows,line:match('round=%d+') and line:match('stage=ready') and line:find('view='..width..'x'..height,1,true)
            and line:find('wood=5') and line:find('live=0') and not line:find('unavailable'))
    end
    check('six diagnostic records',rows==6)
    listClick(2,true);listClick(3,false)
    check('verdict replacement and withdrawal',disk()=='210222' and has('5/6'))
    page('camera')
    tap(515,86);key('KEY_3');key('R');key('B');key('SPACE');key('KEY_1');advance(.16)
    check('numeric entry consumes keys without restart or building',panel.typing() and h.exist and view.stage=='ready' and not view.build)
    key('ESCAPE')
    check('escape cancels numeric entry only',not panel.typing() and distance==4200 and panel.open)
    tap(513,86);key('KEY_3');key('KEY_4');key('KEY_5');key('KEY_3');key('BACKSPACE');key('NUM_6');key('NUM_ENTER')
    check('exact manual distance saved',distance==3456 and store.load().distance==3456)
    tap(515,86);key('KEY_2');key('R')
    check('R blocked while typing',panel.typing() and h.exist)
    button(5)
    check('mouse restart clears typing state',not h.exist and not panel.typing() and store.load().distance==3456)
    reset()
    page('list')
    check('same-version feedback and camera survive R',disk()=='210222' and has('5/6') and distance==3456)
    page('off')
    start(1);page('camera')
    tap(515,86);key('B');key('Q');key('R');key('M');key('SPACE');advance(.15)
    check('numeric edit during prep blocks all gameplay commands',view.stage=='prep' and not view.build and not view.aim and h.exist)
    key('ESCAPE');tap(488,427)
    check('panel restart clears active round',view.stage=='ready' and not h.exist and disk()=='210222')
end
function cases.edge()
    -- Regression: near the upper boundary, native movement may end 30cm short of a waypoint.
    -- Mirror across each axis. Use only live B/Q/T/left inputs and primary pursuit loop.
    for _,sx in ipairs({1,-1}) do for _,sy in ipairs({1,-1}) do
        reset();start(1)
        h.pos=P(1775*sx,3325*sy)
        map(2175*sx,3325*sy)
        build('wall',2175*sx,3325*sy)
        h.pos=P(1999*sx,3341*sy)
        to(started+30.26)
        local u=assert(monsters()[1])
        u.pos=P(2975*sx,3243*sy)
        to(started+31.28)
        local via=u.dest
        local reached=false
        for step=1,200 do
            local a=u.pos
            local target=u.cmd=='move' and u.dest or u.cmd==h and h.pos
            if target then
                local len=dist(a,target)
                local stop=u.cmd=='move' and 30 or 105
                if len<=stop+.001 and u.cmd==h then reached=before(u,h)==nil;break end
                if len>stop+.001 then
                    local dx,dy=target:get_x()-a:get_x(),target:get_y()-a:get_y()
                    local k=math.min(18,len-stop)/len
                    for i=1,6 do
                        local p=P(a:get_x()+dx*k*i/6,a:get_y()+dy*k*i/6)
                        assert(y3.ground.get_collision(p)==0,'edge path cut through occupied wall')
                        assert(math.abs(p:get_y())<=3500 and math.abs(p:get_x())<=3500)
                        u.pos=p
                    end
                end
            end
            advance(.05)
        end
        print(('EDGE sx=%d sy=%d first=%.2f,%.2f final=%.2f,%.2f reached=%s'):format(
            sx,sy,via and via:get_x() or 0,via and via:get_y() or 0,u.pos:get_x(),u.pos:get_y(),tostring(reached)))
        check('edge pursuit reaches contact despite early stop',reached)
    end end
end
function cases.restart()
    local flags=table.concat(require('checklist').marks)
    print('REOPEN',flags)
    check('second process restores settings and list',distance==3456 and has('5/6') and flags=='210222')
end
function cases.recover()
    local flags=table.concat(require('checklist').marks)
    print('REOPEN',flags)
    check('damaged latest record falls back to valid previous',distance==3456 and has('6/6') and flags=='212222')
end
function cases.pressure()
    -- Simultaneous motion at editor speed 2.1 m/s without native separation, attack rolls or physics.
    for _,sign in ipairs({-1,1}) do
        reset();start(3)
        build('core',-525,125)
        for i=0,2 do build('wall',175,125+sign*150*i) end
        h.pos=P(-260,105)
        local g=spawn(3)
        local times={}
        for i=1,240 do
            local all=true
            for j,u in ipairs(g) do
                if not times[j] then
                    all=false
                    local a=u.pos
                    local b=u.cmd=='move' and u.dest or u.cmd==h and h.pos
                    if b then
                        local d=dist(a,b)
                        if u.cmd==h and d<=110 then
                            times[j]=now-spawned
                            check('simultaneous arrival open line '..j,before(u,h)==nil and u:get_id()~=h:get_id())
                            hit(u,h)
                        elseif d>0 then
                            local step=math.min(1,8.4/d)
                            local pos=step==1 and b or P(a:get_x()+(b:get_x()-a:get_x())*step,a:get_y()+(b:get_y()-a:get_y())*step)
                            assert(y3.ground.get_collision(pos)==0,'group motion crossed a blocked cell')
                            u.pos=pos
                        end
                    end
                end
            end
            advance(.04)
            if all then break end
        end
        check('all 3 close to 110 cm, no isolated straggler '..sign,times[1] and times[2] and times[3] and h.hp<160 and h.hp>=106)
        print('PARALLEL',sign,'synthetic arrivals seconds',times[1],times[2],times[3],'HP',h.hp)
        check('real telemetry recorded damage and routes',any_log('INCOMING') and any_log('heal_between=') and any_log('PATH round='))
    end
end
function cases.adversarial()
    reset();start(1)
    GameAPI.create_model_on_point=preview
    modelFault='nil'
    select('core',-525,125);place(-525,125)
    check('missing core model clearly explained and free',has('模型不可用') and view.build=='preview' and wall.wood()==5 and h.cmd~='move')
    pressKey('S')
    local created,removed=0,0
    function GameAPI.create_model_in_scene(key,p,yaw)
        created=created+1
        return createModel(key,p,yaw)
    end
    function GameAPI.destroy_model_in_scene(obj)
        removed=removed+1
        GameAPI.delete_model_entity(obj)
    end
    build('core',-525,125)
    reset()
    check('secondary SDK creation paired with its own destructor',created>0 and created==removed and not next(ghosts))
    modelFault=nil
    GameAPI.create_model_on_point=createModel
    GameAPI.create_model_in_scene=nil
    GameAPI.destroy_model_in_scene=nil
    start(3)
    select('wall',175,125)
    pick(h,true);wx,wy=-425,625;advance(.13)
    check('unit-only mouse event uses initial ground coordinate',h.cmd=='move' and at(h.dest,-60,125))
    pressKey('S')
    select('wall',175,125)
    left(175,125);cursor(W/2,15);wx,wy=675,475;advance(.14)
    check('cursor entering HUD after click does not discard placement',h.cmd=='move' and at(h.dest,-60,125))
    cursor(W/2,540);pressKey('S')
    select('wall',175,125)
    place(175,125);arrive()
    h.pos=P(h.dest:get_x()+65,h.dest:get_y())
    advance(2.15)
    check('displacement cancels active work',not view.build and countCells()==0 and wall.wood()==5 and not next(ghosts))
    h.pos=P(-260,105)
    local g=spawn(3)
    local a=g[1]
    a.cmd='stop';advance(1.46)
    check('restores dropped long-range pursuit',a.cmd==h)
    a.pos=P(-180,105)
    local strikes=a.attacks
    advance(2.2)
    check('does not interrupt close attack with repeated commands',a.attacks==strikes)
    a.pos=a.start
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=0,__source_unit=a,__target_unit=h,__unit_id=h.id})
    advance(.3)
    check('zero damage no first-hit, no retaliation',not has('首次受击') and h.attacks==0)
    build('wall',175,125)
    build('wall',175,275)
    build('wall',175,-25)
    h.pos=P(-260,105);advance(.27)
    check('route updated after extending both ends',a.cmd=='move' and (a.dest:get_y()>350 or a.dest:get_y()<-100))
    route(a,h,'active pursuit through two changes')
    h.pos=P(-260,105)
    right(175,125)
    check('wall click moves to reachable side',h.cmd=='move' and h.dest:get_x()<100 and y3.ground.get_collision(h.dest)==0)
    pressKey('S')
    pick(g[2]);advance(.17)
    pressKey('S');advance(.3)
    check('manual stop clears active pursuit route',h.cmd=='stop')
    reset();start(3)
    to(started+28.8)
    select('wall',175,125);place(175,125);arrive()
    advance(2.23)
    check('prep-to-fight transition preserves construction',view.stage=='fight' and #monsters()==3 and wall.count()==1 and wall.wood()==4)
end
advance(1.45)
h=units[1]
print('START',scenario,nodeText())
local ok,reason=xpcall(assert(cases[scenario],scenario),debug.traceback)
for _,s in ipairs(logs) do
    print('LOG',s)
    if s:find('_ERROR') and not (scenario=='cancel' and s:find('WALL_ERROR')) then check('no runtime errors '..s,false) end
end
assert(ok,reason)
assert(#errors==0)
print('RESULT',arg[2],width,height,scenario,total-bad,total)
assert(bad==0,'failed assertions '..bad)
