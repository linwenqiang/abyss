local R = require 'debug_registry'
local state=AbyssV01Debug.state
local function apply(id,v)
    local ok,msg=R.apply(id,v)
    assert(ok,id..' '..tostring(msg))
end
local function actors(key)
    local list={}
    for _,u in pairs(units) do if (u:get_key()==key or key==520020 and require("tide").get(u)) and u._owner==(key==520020 and enemyObj or playerObj) and u:is_alive() then list[#list+1]=u end end
    return list
end
local function kill()
    for _,u in ipairs(actors(520020)) do u:set_hp(0) end
end
assert(state().stage=='prep' and state().eta>23 and state().wood==8)
for i=1,4 do
    step(i==1 and 23.9 or 10.2)
    assert(state().wave==i and state().alive==({3,5,8,1})[i])
    kill()
    if i==2 or i==3 then assert(state().stage=='fight');step(1.25) end
    local bag=require('meme').bag
    assert(bag.G==2 and bag.X==2)
    assert(bag.Z==({0,1,1,2})[i] and bag.E==(i>=2 and 1 or 0))
    -- 第三波清场同时击杀了第二次休整出现的链弧游荡精英。
    assert(bag.C==({0,0,1,2})[i] and bag.F==(i>=3 and 2 or 0))
end
step(.2)
assert(state().stage=='win')
apply('game.restart')
assert(not R.apply('game.first',31))
assert(not R.apply('game.start',5))
apply('game.pause',true)
local eta=state().eta
step(.3)
assert(state().eta==eta)
apply('game.total',4)
for i,n in ipairs{5,10,20,30} do
    apply('game.index',i)
    apply('game.count',n)
end
apply('game.infinite',true)
for i,n in ipairs{5,10,20,30,30} do
    apply('game.now')
    assert(state().wave==i and state().alive==n)
    if i>=4 then assert(require('tide').boss,'infinite must repeat boss composition, not just count') end
    kill()
    if require('depth').pending() then step(1.25) end
    assert(state().wave==i+1 and state().stage=='rest')
    assert(not R.apply('game.end'))
end
apply('game.restart')
apply('game.now')
apply('game.total',3)
assert(state().alive==5)
apply('game.index',3)
apply('game.jump')
assert(state().wave==3 and state().alive==20)
apply('game.infinite',false)
apply('monster.clear')
step(.4)
assert(state().stage=='fight' and state().alive==0 and state().wood==8)
apply('game.end')
step(.2)
assert(state().stage=='win')
apply('game.defaults')
assert(state().totalWaves==4 and not state().spawnPaused)
apply('game.wood',50)
apply('game.minus')
apply('game.plus')
assert(state().wood==50)
apply('hero.max',120)
apply('hero.hp',90)
apply('hero.power',70)
apply('hero.speed',300)
apply('hero.rate',160)
apply('hero.range',450)
local h=actors(520010)[1]
assert(h:get_hp()==90 and h:get_attr('物理攻击')==70 and h:get_attr('攻击范围')==450)
assert(h.handle:api_get_unit_attack_interval()==.53125)
apply('monster.position','指定坐标')
apply('monster.x',300)
apply('monster.y',105)
apply('monster.spawn')
local m=actors(520020)[1]
assert(state().alive==0 and m:get_point():get_x()==300)
apply('monster.max',100)
apply('monster.interval',1)
assert(m:get_hp()==100 and math.abs(m.handle:api_get_unit_attack_interval()-1)<.001)
apply('game.now')
assert(state().alive==3 and #actors(520020)==4)
apply('game.restart')
assert(#actors(520020)==0 and state().heroHp==120 and state().power==70 and state().wood==8)
apply('game.now')
assert(actors(520020)[1]:get_hp()==100)
apply('game.defaults')
-- 用真实伤害事件校验射程、停攻与冷却，适配器只负责结算最终获准的伤害。
local function hit(a,b)
    local d={source_unit=a,target_unit=b,ability=a:get_common_attack(),is_normal_hit=true,
        damage=a:get_attr('物理攻击'),damage_instance={}}
    function d.damage_instance:get_damage() return d.damage end
    function d.damage_instance:set_damage(value) d.damage=value end
    fireEvent('单位-受到伤害前',d)
    fireEvent('单位-受到伤害时',d)
    b:set_hp(b:get_hp()-d.damage)
    fireEvent('单位-受到伤害后',d)
    assert(d.damage==0,'native callbacks cannot bypass the timeline')
    local slot=require('players').primary
    if a==slot.hero and slot.input.order~='stop' and require('wall').lineClear(a:get_point(),b:get_point()) and
       math.abs(a:get_point():get_x()-b:get_point():get_x())<=require('spacing').nativeReach(a,b) then
        local before=b:get_hp()
        slot.input.beast,slot.input.order=b,'attack'
        step(.41)
        slot.input.order='idle'
        return before-b:get_hp()
    end
    return d.damage
end
do
    -- 实机悬潮鸣囊相距 210～214 厘米时已完成原生普攻，结算要计入双方体积。
    apply('game.pause',true);apply('monster.frozen',true);apply('monster.eliteC')
    local a,b=actors(520010)[1],actors(520020)[1]
    a:set_collision_radius(89.6);b:set_collision_radius(0)
    b:set_point(makePt(-46,105))
    assert(hit(a,b)==48,'native contact at 214 cm')
    b:set_point(makePt(-45,105))
    assert(hit(a,b)==0,'one cm beyond contact')
    b:set_point(makePt(40,105))
    assert(hit(a,b)==0,'out of contact')
    b:set_point(makePt(-160,105))
    AbyssV01Debug.command('S')
    assert(hit(a,b)==0,'manual stop')
    apply('game.defaults')
end
h=actors(520010)[1]
apply('hero.speed',300)
h:move_to_pos(makePt(500,105),0)
step(.5)
h:stop()
assert(math.abs(h:get_point():get_x()+110)<15,'hero travel')
apply('monster.frozen',true)
apply('monster.interval',1)
apply('monster.speed',200)
apply('monster.max',162)
apply('game.first',1)
apply('game.now')
m=actors(520020)[1]
step(1.2)
assert(m:get_point():get_x()==940)
apply('monster.frozen',false)
step(.55)
assert(math.abs(m:get_point():get_x()-840)<20,'monster travel')
apply('monster.frozen',true)
m:set_point(makePt(h:get_point():get_x()+300,105))
assert(hit(h,m)==0)
apply('hero.range',300)
apply('hero.power',60)
assert(hit(h,m)==60 and m:get_hp()==102)
apply('monster.god',true)
assert(hit(h,m)==0)
m:set_point(makePt(h:get_point():get_x()+90,105))
apply('monster.power',23)
local meleeStart=h:get_hp()
h:set_collision_radius(89.6);m:set_collision_radius(0)
assert(hit(m,h)==0 and h:get_hp()==meleeStart)
m:set_point(makePt(h:get_point():get_x()+180.5,105))
step(.40)
assert(h:get_hp()==meleeStart,'no damage before frame 11/24')
step(.17)
assert(h:get_hp()==meleeStart-23,'exactly one peak')
step(.23)
assert(hit(m,h)==0)
step(.25)
assert(hit(m,h)==0 and h:get_hp()==meleeStart-23)
apply('monster.disarmed',true)
step(1.1)
assert(hit(m,h)==0 and h:get_hp()==meleeStart-23,'disarm cancels windup')
apply('monster.disarmed',false)
apply('hero.god',true)
step(1.1)
assert(hit(m,h)==0 and h:get_hp()==meleeStart-23)
local function nextWindup(u)
    local clock=require 'attack_clock'
    local seq=(clock.get(u) or {}).seq or 0
    for i=1,100 do
        step(.0334)
        local a=clock.get(u)
        if a and a.seq>seq and a.phase=='WINDUP' then return a end
    end
    error('no windup')
end
nextWindup(m)
apply('hero.god',false)
local startPoint=h:get_point()
h:set_point(makePt(m:get_point():get_x()-240,105))
step(.57)
h:set_point(startPoint)
assert(h:get_hp()==meleeStart-23 and hit(m,h)==0,'dodged strike must keep cooldown')
nextWindup(m)
fireEvent('施法-出手',{unit=m,ability_target_unit=h,ability=m:get_common_attack()})
assert(hit(m,h)==0 and hit(m,h)==0)
step(.57)
assert(h:get_hp()==meleeStart-46,'casting and duplicate callbacks must settle once')
print('PASS 9201 peak-gated native melee, dodge, replacement, immunity, disarm, one shot per cooldown')
h:set_attr('物理攻击',67)
assert(R.reset('hero.power') and h:get_attr('物理攻击')==55)
apply('game.defaults')
apply('game.prep',45)
assert(R.read('game.prep')==45 and state().eta==45)
apply('game.restart')
assert(state().eta==45 and R.pending('game.prep')==nil)
apply('game.now')
apply('game.first',20)
assert(R.read('game.first')==20 and state().alive==20)
apply('game.defaults')
apply('game.total',4)
apply('game.index',4)
apply('game.count',29)
apply('game.start',4)
apply('game.restart')
apply('game.now')
assert(state().wave==4 and state().alive==29)
assert(R.resetCategory('对局'))
assert(state().alive==1)
apply('game.total',4)
apply('game.index',4)
assert(R.read('game.count')==1)
apply('game.jump')
assert(state().alive==1)
apply('game.defaults')
apply('game.total',1)
apply('game.now')
kill()
actors(520010)[1]:set_hp(0)
step(.2)
assert(state().stage=='lose')
print('PASS v04 wave transitions, manual and live actors, attributes, restart, simultaneous death')
apply('game.defaults')
apply('game.start',3)
apply('game.restart')
apply('game.now')
apply('game.total',2)
apply('game.index',2)
assert(R.read('game.total')==2 and R.pending('game.total')==nil)
assert(R.read('game.count')==5 and R.pending('game.count')==nil)
assert(R.register{id='broken',kind='toggle',category='测试',label='异常',get=function()return true end,set=function()end,reset=function()error('bad reset')end})
assert(not R.apply('game.defaults') and state().stage=='fight')
R.unregister('broken')
for _,d in ipairs(R.list()) do
    assert(d.group and d.description and d.scope and d.when and d.defaultSource,d.id)
end
print('PASS restore fault isolation, live wave snapshot and metadata',#R.list())

-- 战斗中追加的手动怪不能继承老怪的到场时间，跳波也不能刷新它的出手表。
apply('game.defaults')
apply('game.now')
step(1.2)
h=actors(520010)[1]
apply('monster.position','指定坐标')
apply('monster.x',-170)
apply('monster.y',105)
apply('monster.interval',2)
AbyssV01Debug.command('S')
apply('monster.spawn')
local fresh
for _,u in ipairs(actors(520020)) do
    if u:get_point():get_x()==-170 then fresh=u end
end
step(.9)
assert(fresh and not wall.decision(fresh) and hit(fresh,h)==0,'manual grace')
step(.2)
local decision=wall.decision(fresh)
local initialHp=h:get_hp()
assert(decision and hit(fresh,h)==0 and h:get_hp()==initialHp,'after grace')
apply('game.index',2)
apply('game.jump')
assert(wall.decision(fresh)==decision,'manual brain retained')
step(1.1)
assert(hit(fresh,h)==0 and h:get_hp()==initialHp-18,'manual cooldown retained')
step(.95)
assert(hit(fresh,h)==0)
apply('monster.interval',.5)
step(2.1)
assert(h:get_hp()==initialHp-36 and hit(fresh,h)==0)
apply('game.jump')
step(.55)
assert(h:get_hp()==initialHp-54 and hit(fresh,h)==0,'no second grace for surviving manual')
step(.42)
assert(h:get_hp()==initialHp-72,'short attack interval rescales peak')
print('PASS individual arrival, retained decision and melee cooldown')

for _,mode in ipairs{'自动','立即','暂停'} do
    apply('game.defaults')
    apply('game.index',2)
    apply('game.jump')
    apply('game.infinite',true)
    kill();step(1.25)
    assert(state().stage=='rest' and state().wave==3)
    apply('game.pause',mode=='暂停')
    apply('game.total',2)
    apply('game.infinite',false)
    if mode=='立即' then R.apply('game.now') end
    step(mode=='自动' and 10.2 or .3)
    assert(state().stage=='win' and state().wave==2 and #actors(520020)==0,'shortened rest '..mode)
end
print('PASS shortened wave table while resting')

local function timing(id)
    for _,d in ipairs(R.list('对局')) do
        if d.id=='game.'..id then return d.timing() end
    end
end
apply('game.defaults')
apply('game.first',5)
apply('game.now')
actors(520020)[1]:set_hp(0)
actors(520020)[1]:set_hp(0)
apply('monster.spawn')
apply('game.total',4)
apply('game.index',2)
apply('game.count',8)
assert(state().alive==3)
apply('game.first',4)
assert(state().alive==4 and #actors(520020)==5,'live 3 -> 4')
apply('game.first',2)
assert(state().alive==2 and state().stage=='fight')
apply('game.first',5)
for _,u in ipairs(actors(520020)) do
    if state().alive==3 then break end
    u:set_hp(0)
end
assert(R.resetCategory('对局') and state().alive==3 and state().stage=='fight')
print('PASS casualty edits and category restore')
apply('game.wood',999999)
R.apply('game.plus')
assert(state().wood==999999,'wood limit')
apply('game.wood',999990)
apply('game.plus')
assert(state().wood==999999)
wall.addWood(5,'采木')
R.apply('game.plus')
assert(state().wood==1000004)
print('PASS wood limit')
apply('game.defaults')
assert(timing('prep'):find('即时'))
apply('game.index',2)
apply('game.jump')
apply('game.start',3)
assert(timing('start'):find('实值 1') and timing('start'):find('重开 3'))
apply('monster.clear')
apply('game.first',7)
assert(timing('first'):find('场上 0') and timing('first'):find('结束本波') and timing('first'):find('下次 7'))
assert(state().stage=='fight' and state().alive==0)
apply('game.end')
assert(state().stage=='rest' and timing('rest'):find('即时'))
print('PASS phase timing')
apply('game.defaults')
local meme=require 'meme'
do
    assert(meme.bag.G==1 and meme.bag.X==1 and meme.bag.Z+meme.bag.C+meme.bag.F+meme.bag.E==0)
    local carrier=meme.hero
    assert(wall.wood()==8 and meme.capacityOf(carrier)==2)
    wall.unlock(carrier,4)
    wall.unlock(require('tide').pick(1,1),3)
    assert(wall.wood()==8)
    wall.setWood(68)
    for i,left in ipairs({62,50,30,0}) do
        wall.unlock(carrier,i+2)
        assert(wall.wood()==left and meme.capacityOf(carrier)==i+2)
    end
    apply('game.restart')
    assert(meme.capacityOf(meme.hero)==2)
    apply('game.thorn');apply('game.pulse');apply('game.life');apply('game.arc')
end
local cmd=AbyssV01Debug.command
local h=actors(520010)[1]
-- 历史组合用例显式配齐六类，开局与自然掉落另验。
local function supplies()
    for _,id in ipairs({'thorn','pulse','life','arc'}) do apply('game.'..id) end
end
local function stock(z,x)
    assert(meme.bag.Z==z and meme.bag.X==x,meme.status())
end
stock(1,1)
cmd('Z');cmd('Z');stock(0,1)
assert(meme.reduce(18)==9)
cmd('X');stock(1,0);assert(h:get_attr('移动速度')==630 and meme.rate()==2)
cmd('V');cmd('V');stock(1,1);assert(h:get_attr('移动速度')==450 and meme.rate()==1)
apply('game.thorn');apply('game.swift');stock(2,2)
apply('game.empty');stock(0,0)
apply('game.restart');supplies();stock(1,1)
apply('monster.spawn');kill();stock(1,1)
cmd('SPACE');assert(state().stage=='fight');kill();stock(1,2);assert(meme.bag.G==2)
cmd('EARLY');assert(state().stage=='fight');kill();stock(2,2);assert(meme.bag.C==1)
apply('game.restart');supplies();stock(1,1)
print('PASS meme inventory, hero, F8 and wave drops')

apply('game.pause',true)
apply('monster.frozen',true)
apply('monster.spawn')
local scorp=actors(520020)[1]
h=actors(520010)[1]
scorp:set_point(makePt(-120,105),false)
cmd('X')
step(.12)
assert(scorp:get_hp()==150)
apply('hero.speed',600)
assert(h:get_attr('移动速度')==780 and R.read('hero.speed')==600)
cmd('Z')
assert(h:get_attr('移动速度')==600)
step(1.1)
scorp:set_point(makePt(-170,105),false)
assert(hit(scorp,h)==0 and scorp:get_hp()==150 and h:get_hp()==320)
step(.54)
assert(scorp:get_hp()==126 and h:get_hp()==311)
apply('game.empty')
cmd('X')
assert(meme.hero.socket=='Z','missing replacement must leave armor installed')
cmd('V')
stock(1,0)
print('PASS hero counter, speed stacking, armor and failed swap')

-- 前一击的英雄链弧不能抹掉同一峰帧已有效的后一击。低血攻击者分别先入场、后入场。
for weak=1,2 do
    apply('game.defaults')
    apply('game.pause',true)
    apply('monster.frozen',true)
    apply('game.arc')
    cmd('F')
    cmd('S')
    apply('monster.spawn')
    apply('monster.spawn')
    local hero,group=actors(520010)[1],actors(520020)
    table.sort(group,function(a,b) return a:get_id()<b:get_id() end)
    for i,u in ipairs(group) do
        u:set_point(makePt(i==1 and -350 or -170,105))
        if i==weak then u:set_hp(10) end
    end
    step(1.025)
    for _,u in ipairs(group) do assert(hit(u,hero)==0) end
    step(.4)
    assert(hero:get_hp()==320)
    step(.16)
    assert(hero:get_hp()==284,('same peak weak=%d hp=%g'):format(weak,hero:get_hp()))
    assert(not group[weak]:is_alive() and group[3-weak]:get_hp()==152)
end
print('PASS 9201 simultaneous melee independent of splash victim order')
apply('game.defaults');supplies()
apply('game.pause',true)
apply('build.remote',true)
apply('build.instant',true)
apply('game.plus')
local function button(text)
    for _,n in pairs(uiPool) do
        if n._text==text and n._parent and n._parent._intercept then
            assert(n._parent._events['fast:左键-按下'])()
            step(.08)
            return
        end
    end
    error('missing button '..text)
end
local function press(p,b)
    b=b or 'LEFT'
    fireEvent('鼠标-按下:'..b,{player=playerObj,pointing_world_pos=p})
    fireEvent('鼠标-抬起:'..b,{player=playerObj})
    step(.08)
end
local function place(kind,x,y)
    assert(wall.begin(playerObj,actors(520010)[1],kind))
    assert(wall.place(makePt(x,y)))
    step(.15)
    return assert(wall.at(makePt(x,y)))
end
local fence=place('base',225,125)
local turret=place('base',75,-225)
press(makePt(296,195))
assert(state().selected=='base' and fence.unit._scale==1.5)
local function petal()
    local s=require('ui_v4').sockets[6]
    assert(s.v4_index==1)
    mouseUi.x,mouseUi.y=(1+s.center[1])/1672,1-s.center[2]/941
    press(makePt(-260,105))
    mouseUi.x,mouseUi.y=.5,.5
end
button('棘甲 ×1')
stock(1,1)
assert(#meme.slots(fence)==6 and fence.slots[2].open and not fence.slots[3].open)
petal()
assert(fence.socket=='Z')
button('疾锋 ×1')
petal()
assert(fence.socket=='X')
petal()
stock(1,1)
button('疾锋 ×1')
press(makePt(145,-295))
assert(turret.socket=='X' and state().selected=='base')
local seen=false
for _,n in pairs(uiPool) do if n._text:find('0.5 秒/击',1,true) then seen=true end end
assert(seen)
button('棘甲 ×1')
press(makePt(225,125),'RIGHT')
press(makePt(225,125))
assert(not fence.socket)
button('棘甲 ×1')
cmd('ESCAPE')
press(makePt(-260,105))
assert(not meme.hero.socket)
cmd('B')
button('棘甲 ×1')
cmd('R')
cmd('D')
press(makePt(-260,105))
assert(meme.hero.socket=='Z')
print('PASS socket HUD buttons, footprint, target-first, item-first, cancel and effective interval')

press(makePt(225,125))
cmd('R')
assert(not wall.quote(),'repair enabled at full health')
fence.hp=fence.hp-1
cmd('R')
assert(wall.quote().action=='维修')
cmd('CANCEL_ACTION')
cmd('D')
assert(wall.quote().action=='拆除')
cmd('CANCEL_ACTION')
assert(not fence.job and not wall.quote())
print('PASS R/D full-health guard and cancel')

-- 原地切向让行、低速路点、障碍绕行、异体型与稳定 ID。测试只积分移动命令。
local slots=require 'spacing'
local function distance(a,b) return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5 end
local function intent(id,x,y,goal,key)
    return {a=makePt(x,y),leg=goal,speed=210,s={d={distance=900}},
        u={get_id=function() return id end,get_key=function() return key or 520020 end},
        target={id=1,x=0,y=0,hx=75,hy=75},key=1,finish=function() end,
        clear=function() return true end,hit=function() return false end}
end
local a,b=intent(1,-76,0,makePt(1000,0)),intent(2,76,0,makePt(-1000,0))
local function advance(c)
    if not c.next then return end
    local p,q=c.a,c.next
    local k=math.min(1,10.5/math.max(.001,distance(p,q)))
    c.a=makePt(p:get_x()+(q:get_x()-p:get_x())*k,p:get_y()+(q:get_y()-p:get_y())*k)
    c.next=nil
end
for i=1,60 do
    slots.assign({a,b})
    advance(a)
    advance(b)
    assert(distance(a.a,b.a)>=151.99)
end
assert(a.a:get_x()>100 and b.a:get_x()<-100)
local bypass=intent(3,350,0,makePt(350,300))
bypass.speed,bypass.s.d.distance=10,275
bypass.clear=function(_,q) return q:get_x()>250 end
bypass.hit=function(q) return q:get_x()<=225 end
slots.assign({bypass})
assert(not bypass.wait and bypass.next:get_y()>10)
slots.profiles[990001]={radius=100,reach=180}
local big=intent(4,350,0,nil,990001)
local small=intent(5,350,0,nil)
for _,c in ipairs({big,small}) do
    c.s.d.distance=275
    c.hit=function() return true end
end
slots.assign({small,big})
assert(big.seat:get_x()==243 and distance(big.seat,small.seat)>=182)
slots.profiles[990001]=nil
local x,y=intent(11,350,0,nil),intent(12,350,0,nil)
for _,c in ipairs({x,y}) do c.hit=function() return true end;c.s.d.distance=275 end
slots.assign({y,x})
assert(x.seat:get_x()==213 and distance(x.seat,y.seat)>=152)
print('PASS touching head-on, low-speed detour, mixed radius/reach and stable ID')

-- V07 使用正式出怪表。只替换测量点，不改变部署和伤害决策。
do
    local tide=require 'tide'
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    apply('build.free',true)
    local front=place('base',225,125)
    local back=place('base',-75,325)
    apply('game.pulse')
    meme.swap(front,'Z')
    meme.swap(front,'C',nil,2)
    meme.swap(back,'X')
    meme.swap(back,'C',nil,2)
    assert(meme.interval(back,1)==.5 and meme.radius(back,600)==840)
    apply('game.index',3)
    apply('game.jump')
    local bell,fin,ram
    for _,u in ipairs(actors(520020)) do
        local name=tide.get(u).name
        if name=='悬潮鸣囊' then bell=u elseif name=='逐热镰鳍' then fin=u elseif name=='伏棘吞垒兽' then ram=u end
    end
    assert(fin:get_attr('移动速度')>ram:get_attr('移动速度') and ram:get_hp()>fin:get_hp())
    assert(ram:get_attr('物理防御')>fin:get_attr('物理防御'))
    assert(wall.canStrike(makePt(775,125),front,bell) and not wall.canStrike(makePt(825,125),front,bell))
    assert(not wall.canStrike(makePt(775,125),front,fin))
    fin:set_point(makePt(425,125))
    ram:set_point(makePt(525,125))
    local before=fin:get_hp()
    wall.defend(nowTime,true,{})
    assert(fin:get_attr('移动速度')<200 and fin:get_attr('攻击速度')<45)
    assert(fin:get_hp()==before-9 and back.shot)
    wall.defend(nowTime+.16,true,{})
    assert(fin:get_hp()==before-15-9 and ram:get_hp()==190.5,'splash and pulse')
    assert(back.ready==nowTime+.5)
    apply('game.boss')
    local boss=assert(tide.boss).unit
    boss:set_point(makePt(555,125))
    apply('monster.frozen',true)
    step(4.15)
    local area=assert(tide.boss.area)
    assert(tide.inside(area,225,125) and not tide.inside(area,225,350) and not tide.inside(area,600,125))
    local hp0=front.hp
    step(2)
    assert(front.hp==hp0 and back.hp==144 and not tide.boss.area and tide.get(boss).exposed>nowTime+2)
    boss:set_hp(389)
    step(.25)
    assert(state().alive==6 and tide.boss.called)
    boss:set_hp(400);step(.1);boss:set_hp(360);step(.2)
    assert(state().alive==6)
    boss:set_hp(0)
    step(.25)
    assert(state().stage=='win' and state().authority and state().alive==0)
    apply('game.defaults');supplies()
    assert(not tide.boss and not state().authority and meme.bag.C==1 and meme.count(meme.hero)==0)
    apply('game.boss')
    apply('game.total',5)
    tide.boss.unit:set_hp(0)
    step(.25)
    assert(state().stage=='rest' and state().wave==5,'debug game ended before requested wave')
    apply('game.defaults');supplies()
    print('PASS V07 mixed pack, ranged band, slow, rapid splash, charge, single rally, authority and reset')
end

do
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    apply('build.free',true)
    local h=actors(520010)[1]
    cmd('KEY_6');cmd('C')
    assert(meme.slots(meme.hero)[2].item=='C')
    apply('monster.position','指定坐标')
    apply('monster.x',-80);apply('monster.y',105)
    apply('monster.spawn')
    local foe=actors(520020)[1]
    step(.1)
    assert(foe:get_attr('移动速度')<120 and foe:get_attr('攻击速度')==39)
    cmd('V')
    step(1.6)
    assert(foe:get_attr('移动速度')==210 and foe:get_attr('攻击速度')==65)
    apply('game.restart');supplies()
    assert(place('base',925,125))
    assert(place('base',3025,2425))
    assert(wall.begin(playerObj,actors(520010)[1],'base'))
    assert(not wall.place(makePt(925,125)) and not wall.place(makePt(-260,105)))
    wall.cancel()
    apply('game.now')
    assert(state().alive==3,'blocked entry must reroute')
    print('PASS V07 hero pulse, center guard, remote placement, portal reroute')
end

do
    local grove,B=require 'grove',require 'buildings'
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    local hero=actors(520010)[1]
    assert(#grove.nodes==14 and grove.stock()==252)
    local close=0
    for _,n in ipairs(grove.nodes) do
        assert(grove.pick(n.p)==n and n.left==18)
        assert(wall.harvestPoint(hero:get_point(),n.p))
        if distance(hero:get_point(),n.p)<700 then close=close+1 end
    end
    assert(close==4)
    assert(not wall.canBuild('wall') and not wall.canBuild('tower'))
    cmd('W');assert(not wall.previewing())
    local n=grove.nodes[1]
    hero:set_point(makePt(-640,105))
    press(n.p,'RIGHT')
    step(2.1)
    assert(wall.wood()==9 and n.left==17,'bare hand')
    cmd('S')
    cmd('G');press(n.p,'RIGHT');step(1.1)
    assert(wall.wood()==11 and n.left==15,'G hand')
    cmd('S');cmd('KEY_6');cmd('X')
    assert(meme.rate()==2)
    press(n.p,'RIGHT');step(.6)
    assert(wall.wood()==13 and n.left==13,'G+X hand')
    cmd('S');cmd('V');cmd('KEY_5');cmd('V')
    assert(meme.bag.G==1)
    cmd('Q');press(makePt(-425,125));step(.2)
    local w=assert(wall.selection())
    assert(w.kind=='base' and w.hp==144 and #w.cells==9 and meme.role(w)=='空载')
    assert(not wall.lineClear(makePt(-650,125),makePt(100,125)))
    apply('monster.position','指定坐标')
    apply('monster.x',-125);apply('monster.y',125)
    apply('monster.frozen',true)
    apply('monster.spawn')
    local foe=actors(520020)[1]
    step(2)
    assert(foe:get_hp()==162 and wall.wood()==12,'empty carrier has no function')
    apply('hero.range',750)
    assert(hit(hero,foe)==0,'no native attack through an occupied footprint')
    apply('hero.range',125)
    button('采集 ×1')
    press(makePt(-425,125))
    assert(meme.role(w)=='自动采集')
    step(1.65)
    assert(wall.wood()==13 and n.left==12 and w.harvesting==n)
    cmd('KEY_6');cmd('C');step(.25)
    assert(foe:get_hp()==153 and foe:get_attr('移动速度')<120 and meme.autoRadius(w)==680)
    step(1.35)
    assert(wall.wood()==14 and n.left==11)
    cmd('V');step(.15)
    assert(foe:get_attr('移动速度')==210)
    cmd('X');step(.75)
    assert(foe:get_hp()==123 and meme.role(w)=='采集+疾锋')
    cmd('V');cmd('KEY_5');cmd('V')
    local wood,hp=wall.wood(),foe:get_hp()
    meme.swap(w,'X',hero,1)
    wall.defend(nowTime,true,{})
    assert(foe:get_hp()==hp,'swap bypassed shot cooldown')
    meme.swap(w,'V',hero,1)
    step(3)
    assert(wall.wood()==wood and foe:get_hp()==hp and not w.harvestAt and not w.harvesting)
    cmd('C');step(.15)
    assert(foe:get_hp()==hp-9 and foe:get_attr('攻击速度')==39)
    cmd('V')
    cmd('C');step(.2)
    assert(foe:get_hp()==hp-9,'swap bypassed pulse cooldown')
    cmd('V')
    for _,node in ipairs(grove.nodes) do node.left=0;node.empty=nowTime end
    cmd('G');step(2)
    assert(not w.harvesting and wall.wood()==wood,'empty grove idle')
    step(15)
    assert(wall.wood()==wood+1 and n.left==17,'automatic restart after regen')
    apply('monster.clear')
    cmd('KEY_6');cmd('Z')
    assert(w.maxHp==288)
    w.hp=100
    cmd('R');cmd('CONFIRM');step(5)
    assert(w.hp==288 and not w.job)
    cmd('D');cmd('CONFIRM');step(5)
    assert(not wall.valid(w) and meme.bag.G==1 and meme.bag.Z==1)
    local b=place('base',225,125)
    meme.swap(b,'G',hero,1);meme.swap(b,'X',hero,2)
    b.hp=0;step(.15)
    assert(not wall.valid(b) and meme.bag.G==1 and meme.bag.X==1)
    apply('game.empty')
    for _,key in ipairs({'G','X','Z','C'}) do assert(meme.bag[key]==0) end
    apply('game.gather');assert(meme.bag.G==1)
    apply('game.defaults');supplies()
    assert(grove.stock()==252 and wall.wood()==8 and wall.count()==0)
    print('PASS 8801 sole Q, 14 nodes, hand, G+X, auto, G+C, pulse, detach, idle, regen, repair, retire, F8 and reset')
end

do
    local tide=require 'tide'
    apply('game.defaults');supplies()
    button('提前开波 空格')
    assert(state().stage=='fight' and state().alive==3)
    for _,u in ipairs(actors(520020)) do
        if meme.count(tide.get(u))==0 then u:set_hp(0) end
    end
    assert(state().alive==2 and not meme.reward)
    kill()
    assert(state().stage=='rest')
    button('提前开波 空格')
    assert(state().wave==2 and state().stage=='fight')
    apply('game.defaults');supplies()
    apply('game.pause',true)
    local hero=actors(520010)[1]
    local function elite(k)
        apply('monster.elite'..k)
        local u=actors(520020)[1]
        local kind=tide.get(u)
        assert(meme.count(kind)==1 and meme.has(kind,k))
        return u,kind
    end
    assert(meme.bag.E==1 and meme.bag.F==1)
    for _,key in ipairs({'E','F'}) do
        local unit,kind=elite(key)
        if key=='E' then
            unit:set_hp(30)
            wall.defend(nowTime,true)
            assert(unit:get_hp()>30)
        end
        unit:set_hp(0)
        assert(meme.bag[key]==2 and meme.reward:find(meme.name(key)..' +1',1,true))
        step(.1)
    end
    local x,swift=elite('X')
    assert(x:get_attr('移动速度')>500 and x.handle:api_get_unit_attack_interval()<1.1)
    press(x:get_point())
    assert(state().selected=='enemy')
    local function seen(text)
        for _,n in pairs(uiPool) do if n._text==text then return true end end
    end
    assert(seen('敌方模因 · 击杀掠夺') and seen('只读') and seen('疾锋'))
    cmd('V');cmd('Z');cmd('PICK_C');petal()
    assert(meme.swap(swift,'V')=='敌方模因只读' and meme.has(swift,'X'))
    stock(1,1)
    x:set_hp(0)
    meme.drop(swift)
    stock(1,2)
    assert(meme.reward=='掠夺 · 疾锋 +1')
    local z=elite('Z')
    z:set_point(makePt(-145,105))
    assert(z:get_hp()==294 and hit(hero,z)>0 and hero:get_hp()==320)
    apply('monster.frozen',true);apply('monster.disarmed',true);step(1.05)
    assert(hit(hero,z)>0 and hero:get_hp()==312)
    apply('monster.disarmed',false)
    apply('monster.frozen',false)
    apply('monster.clear')
    assert(meme.bag.Z==1)
    local c=elite('C')
    c:set_point(makePt(125,105))
    wall.defend(nowTime,true,{})
    assert(hero:get_attr('移动速度')==292.5)
    apply('hero.speed',600)
    assert(hero:get_attr('移动速度')==390 and R.read('hero.speed')==600)
    cmd('HERO');cmd('X')
    assert(hero:get_attr('移动速度')==507)
    cmd('V');apply('hero.speed',450)
    c:set_hp(0)
    wall.defend(nowTime,false,{})
    assert(hero:get_attr('移动速度')==450 and meme.bag.C==2)
    apply('build.instant',true)
    local farm=place('base',225,125)
    meme.swap(farm,'G')
    local g=elite('G')
    step(1.15)
    assert(wall.decision(g).primary==farm.id and wall.decision(g).reason=='噬源')
    local tree=require('grove').nodes[1]
    g:set_point(tree.p)
    local left=tree.left
    wall.defend(nowTime,true,{})
    assert(tree.left==left-1)
    g:set_hp(0)
    assert(meme.bag.G==1 and meme.reward=='掠夺 · 采集 +1')
    apply('game.boss')
    local boss=tide.boss.unit
    assert(meme.role(tide.get(boss))=='棘甲+感能' and boss:get_hp()==1092)
    boss:set_hp(0)
    step(.25)
    assert(state().authority and state().stage=='win' and meme.bag.Z==2 and meme.bag.C==3)
    apply('game.defaults');supplies()
    assert(not meme.reward and state().wood==8 and state().eta==24)
    cmd('SPACE');apply('monster.clear')
    elite('X'):set_hp(0)
    assert(meme.bag.X==2 and state().stage=='fight')
    print('PASS 8801 early button, read-only wheel, exact loot, elite effects, double boss and reset')
end

do
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    local hero=actors(520010)[1]
    cmd('E')
    hero:set_hp(200)
    wall.defend(nowTime,false)
    assert(hero:get_hp()==206 and meme.rate(true)==2 and meme.rate()==1)
    cmd('V')
    local w=place('base',225,125)
    local neighbor=place('base',475,125)
    local far=place('base',775,125)
    w.hp,neighbor.hp,far.hp=50,50,50
    meme.swap(w,'E',hero)
    wall.defend(nowTime,false)
    assert(w.hp==58 and neighbor.hp==58 and far.hp==50 and hero:get_hp()==206)
    meme.swap(w,'C',hero,2)
    wall.defend(nowTime+1,true,{})
    assert(far.hp==58 and hero:get_hp()==214)
    local farm=place('base',-575,375)
    meme.swap(farm,'G',hero)
    meme.swap(farm,'F',hero,2)
    local wood=wall.wood()
    step(1.75)
    assert(wall.wood()==wood+2)
    assert(grove.nodes[1].left==17 and grove.nodes[4].left==17)
    local tide=require 'tide'
    local covered={}
    for wave=1,3 do
        for i=1,tide.count(wave) do
            local k=tide.pick(wave,i)
            if meme.count(k)>0 then covered[meme.slots(k)[1].item]=true end
        end
    end
    for _,key in ipairs(meme.keys) do assert(covered[key]) end
    apply('game.empty')
    apply('game.life');apply('game.arc')
    assert(meme.bag.E==1 and meme.bag.F==1)
    apply('monster.eliteF')
    local ram=actors(520020)[1]
    apply('monster.frozen',true)
    apply('monster.disarmed',true)
    step(1.1)
    apply('monster.disarmed',false)
    ram:set_point(makePt(225,-25))
    local hp=neighbor.hp
    w.hp,w.healAt=5,nowTime+1
    tide.get(ram).nextCast=nowTime+2 -- 普攻冷却段，单独验证精英链弧
    local blows={{source=ram,target=w}}
    wall.defend(nowTime,true,blows)
    assert(ram._anim=='attack1_x' and w.hp==5 and neighbor.hp==hp,table.concat({ram._anim,w.hp,neighbor.hp,hp},','))
    nowTime=nowTime+.625
    wall.defend(nowTime,true,blows)
    local history=wall.hits()
    local arc,primary=history[#history],history[#history-1]
    assert(not wall.valid(w) and neighbor.hp==hp-6)
    assert(arc.target==neighbor.id and arc.seq==primary.seq and arc.round==primary.round and arc.time==primary.time)
    apply('monster.clear')
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    hero=actors(520010)[1]
    local tower=place('base',225,125)
    meme.swap(tower,'F',hero)
    for i=1,4 do apply('monster.eliteE') end
    local units=actors(520020)
    for i,u in ipairs(units) do u:set_point(makePt(225+i*200,125)) end
    wall.defend(nowTime,true,{})
    wall.defend(nowTime+.16,true,{})
    assert(units[1]:get_hp()<68 and units[2]:get_hp()<68 and units[3]:get_hp()<68 and units[4]:get_hp()==68)
    meme.swap(tower,'C',hero,2)
    wall.defend(nowTime+1.01,true,{})
    wall.defend(nowTime+1.17,true,{})
    wall.defend(nowTime+1.22,true,{})
    assert(units[3]:get_attr('移动速度')<200 and units[4]:get_attr('移动速度')==345)
    meme.swap(tower,'V',hero)
    meme.swap(meme.hero,'F',hero)
    units[1]:set_point(makePt(-150,105))
    units[2]:set_point(makePt(-150,280))
    step(.45) -- 等塔弹先落地，再独立量英雄弧击。
    local before=units[2]:get_hp()
    assert(hit(hero,units[1])>0 and units[2]:get_hp()==before-10)
    apply('game.defaults');supplies()
    apply('game.pause',true)
    apply('build.instant',true)
    hero=actors(520010)[1]
    cmd('E')
    local repair=place('base',-425,125)
    repair.hp=40
    press(makePt(-425,125))
    cmd('R')
    local quoted=false
    for _,n in pairs(uiPool) do if n._text:find('维修基础构筑 · 1 秒',1,true) then quoted=true end end
    assert(quoted)
    cmd('CONFIRM');step(.75)
    assert(repair.hp==40 and repair.job)
    step(.55)
    assert(repair.hp==144 and not repair.job)
    hero:set_hp(100)
    wall.defend(nowTime+2,false,nil,true)
    assert(hero:get_hp()==100)
    for _,spec in ipairs({{1,1,134255819,.445},{1,3,134249948,.5},{3,3,134266583,.565},{4,1,134270756,1.01}}) do
        local k=tide.pick(spec[1],spec[2])
        assert(k.model==spec[3] and k.size==spec[4])
        if k.boss then
            local fake={play_animation=function(_,name) assert(name=='attack1_x') end}
            local u=actors(520020)[1]
            if u then assert(u:get_model()==tide.get(u).model) end
            fake.replace_model=function() end
            fake.set_scale=function() end
            fake.set_blood_bar_type=function() end
            fake.set_attr=function() end
            local saved=tide.boss
            tide.attach(fake,k,nowTime)
            assert(tide.attack(fake,nowTime,.2)<=.131)
            tide.boss=saved
        end
    end
    assert(tide.manual().model==134255819 and tide.elite('C').reach==500)
    print('PASS 9001 four mappings, fast boss windup, 500 cm bell, F8 default')
    print('PASS 8901 aura radius, regen, repair rate, arc, splash, dual harvest, affixes, loot and F8')
end

do
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    apply('game.empty');apply('game.all')
    local hero=actors(520010)[1]
    for _,remove in ipairs({'salvage','destroy'}) do
        wall.setWood(69)
        local w=place('base',-575,375)
        press(makePt(-575,375))
        assert(wall.selection()==w and wall.wood()==68)
        wall.setWood(5)
        assert(wall.unlock(w,3)=='还差 1 建材' and wall.wood()==5 and not w.slots[3].open)
        wall.setWood(68)
        for i=3,6 do wall.unlock(w,i) end
        assert(wall.wood()==0 and meme.capacityOf(meme.hero)==2)
        for i,key in ipairs({'G','F','C','X','E','Z'}) do
            cmd('KEY_'..((i+4)%10));cmd(key)
            assert(w.slots[i].item==key and meme.bag[key]==0)
            if i==3 then
                local before=wall.wood()
                step(1.85)
                assert(meme.autoRadius(w)==680 and wall.wood()==before+2,wall.wood()-before)
            end
        end
        assert(meme.count(w)==6 and w.maxHp==288 and meme.healRadius(w)==620)
        assert(meme.interval(w,1)==.5 and meme.radius(w,600)==840)
        if remove=='salvage' then cmd('D');cmd('CONFIRM');step(5)
        else w.hp=0;step(.15) end
        assert(not wall.valid(w) and meme.count(w)==0)
        for _,key in ipairs(meme.keys) do assert(meme.bag[key]==1) end
    end
    cmd('F1');apply('game.expand');apply('game.swift')
    cmd('KEY_5');cmd('X');cmd('KEY_7');cmd('X')
    assert(meme.count(meme.hero)==2 and hero:get_attr('移动速度')==630)
    cmd('V');assert(hero:get_attr('移动速度')==630)
    cmd('KEY_5');cmd('V');assert(hero:get_attr('移动速度')==450 and meme.bag.X==2)
    print('PASS 9101 natural wave loot, unlock guards, per-carrier six slots, dual harvest, duplicate lifecycle and all returns')
end

do
    apply('game.defaults');apply('game.pause',true);apply('monster.spawn')
    local u,h=actors(520020)[1],actors(520010)[1]
    local tide=require 'tide'
    local function yes() return true end
    local nav={clear=yes,stand=yes,valid=yes,terrain=yes,turn=10,trace=function() end,
        distance=function(a,b) return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5 end}
    local brain=require('scorpion').new(nav)
    local function target(id,y)
        return {id=id,hp=144,maxHp=144,x=200,y=y,hx=75,hy=75,unit=h}
    end
    local armor,hot,tower,rich=target(1,125),target(2,125),target(3,125),target(4,125)
    armor.maxHp=288;armor.socket='Z'
    hot.harvesting=true
    tower.socket='X';tower.lastShot=10
    for i,k in ipairs({'F','E','C','G'}) do meme.slots(rich)[i]={open=true,item=k} end
    local map={parts={armor,hot,tower,rich}}
    u:set_point(makePt(750,125))
    h:set_point(makePt(-750,125))
    local function aim(t)
        brain.hunt(u,h,map,t)
        return brain.decision(u).target
    end
    for _,spec in ipairs({{1,2,2},{1,3,1},{2,3,3},{4,1,4}}) do
        brain.reset()
        tide.attach(u,tide.pick(spec[1],spec[2]),10)
        local got=aim(10);assert(got==spec[3],tide.get(u).name..' selected '..got)
    end
    brain.reset();tide.attach(u,tide.manual(),10)
    map.parts={armor,rich}
    assert(aim(10)==1)
    rich.x=230
    assert(aim(10.6)==1)
    brain.record(rich,u,10.61,40)
    assert(aim(10.62)==4)
    brain.record(armor,u,10.65,45)
    assert(aim(10.66)==4 and aim(11.3)==4)
    armor.x=550
    assert(aim(11.31)==1)
    print('PASS 9101 four target preferences, distance hysteresis, recent damage, short lock and contact override')
end

-- 注册表与首领技能独立算例。第五种怪复用已有资源，主流程不用另写分支。
do
    local tide,book,skills=require 'tide',require 'bestiary',require 'boss_skills'
    local extra={}
    for key,value in pairs(book.kinds.bell) do extra[key]=value end
    extra.name,extra.reach,extra.radius,extra.peak='试炼远卫',420,96,12
    book.kinds.guard=extra
    local a,b=tide.create('guard','F'),tide.create('guard','F')
    meme.slots(a)[1].item='E'
    assert(meme.slots(b)[1].item=='F' and not extra.slots)
    assert(b.radius==96 and b.reach==420 and b.ranged and b.yaw==-math.pi/2)
    book.kinds.guard=nil
    local function area(spec)
        return skills.area(spec,100,200,100,400)
    end
    local ray=area{shape='line',length=200,half=25}
    local circle=area{shape='circle',radius=50}
    local fan=area{shape='fan',radius=100,angle=90}
    assert(tide.inside(ray,125,400) and not tide.inside(ray,126,400) and not tide.inside(ray,100,199))
    assert(tide.inside(circle,130,440) and not tide.inside(circle,130,441) and not tide.inside(circle,100,200))
    assert(tide.inside(fan,150,250) and not tide.inside(fan,151,250) and not tide.inside(fan,100,301))
    for _,shape in ipairs({ray,circle,fan}) do
        local strokes=0
        skills.lines(shape,function(x,y,a,b)
            assert(tide.inside(shape,x,y) and tide.inside(shape,a,b),'telegraph extends beyond damage')
            strokes=strokes+1
        end)
        assert(strokes>=12)
    end
    apply('game.defaults');apply('game.pause',true);apply('monster.spawn')
    local unit=actors(520020)[1]
    tide.attach(unit,b,nowTime)
    assert(require('spacing').profile(unit).radius==96 and unit:get_attr('攻击范围')==420)
    assert(tide.attack(unit,nowTime,2)==.5)
    tide.hurt(unit,nowTime+.1)
    tide.motion(unit,nowTime+.2)
    assert(unit._anim=='attack1_x' and tide.get(unit).hurtUntil>nowTime+.1)
    tide.motion(unit,nowTime+1)
    assert(unit._anim=='idle1')
    for _,v in ipairs({{1,1},{1,3},{3,3},{4,1}}) do
        local k=tide.pick(v[1],v[2])
        tide.attach(unit,k,nowTime)
        for _,delta in ipairs({{250,0},{0,250},{-250,0},{0,-250}}) do
            local p=unit:get_point()
            local x,y=p:get_x()+delta[1],p:get_y()+delta[2]
            tide.face(unit,{x=x,y=y})
            assert(unit:get_facing()==p:get_angle_with(makePt(x,y)))
            tide.releaseFacing(unit)
            assert(not unit._states['禁止移动'] and not unit._states['禁止转向'])
        end
    end
    apply('game.defaults');apply('game.boss')
    local boss=tide.boss.unit
    boss:set_point(makePt(50,105))
    apply('monster.frozen',true)
    step(4.15)
    assert(tide.boss.area and tide.status(nowTime):find('阶段 1'))
    boss:set_hp(546);step(.1)
    assert(tide.status(nowTime):find('阶段 2') and state().alive==6)
    boss:set_hp(0)
    assert(boss._anim=='die' and not tide.charging(boss))
    apply('game.defaults')
    assert(not boss:is_exist() and not tide.boss and tide.pendingDeaths()==0)
    print('PASS 9201 registry extension, isolated affixes, line/circle/fan boundaries, poses, 16 bearings, phase threshold and cleanup')
end

do
    local events,grove=require 'world_events',require 'grove'
    apply('game.defaults')
    step(6.3)
    assert(state().event.id=='ore' and state().event.phase=='forecast' and #grove.nodes==14)
    step(4.1)
    assert(state().event.phase=='active' and #grove.nodes==15)
    local ore=grove.nodes[15]
    assert(ore.rich and ore.left==48 and grove.pick(ore.p)==ore)
    assert(grove.stock()==252 and select(2,grove.stock())==252,'ore is independent of living wood')
    local h=actors(520010)[1]
    h:set_point(makePt(ore.p:get_x()+130,ore.p:get_y()))
    press(ore.p,'RIGHT');step(2.2)
    assert(wall.wood()==10 and ore.left==47 and state().event.gain==2)
    cmd('S')
    apply('build.instant',true)
    local farm=place('base',-925,325)
    meme.swap(farm,'G')
    step(1.7)
    assert(wall.wood()==11 and ore.left==46 and state().event.gain==4)
    apply('game.pause',true)
    step(16.6)
    assert(not ore.u:is_exist() and #grove.nodes==14 and farm.harvesting~=ore and not grove.pick(ore.p))
    assert(meme.has(farm,'G') and farm.harvesting,'farm should keep harvesting normal wood')
    apply('game.raid')
    assert(state().event.id=='raid' and state().event.phase=='forecast')
    step(3.1)
    local elite=actors(520020)[1]
    assert(elite and state().alive==0 and state().event.phase=='active')
    assert(meme.has(require('tide').get(elite),'F'))
    elite:set_hp(0);step(.15)
    assert(meme.bag.F==1 and state().event.phase=='result')
    step(2.5);assert(not state().event)
    apply('hero.god',true)
    apply('game.raid');step(3.1)
    local flee=actors(520020)[1]
    step(18.1)
    assert(not flee:is_exist() and meme.bag.F==1,'timeout must not drop')
    apply('game.surge');apply('monster.spawn');apply('monster.frozen',true)
    local east=actors(520020)[1]
    local speed=east:get_attr('移动速度')
    step(4.2)
    assert(east:get_attr('移动速度')==speed+70)
    east:set_point(makePt(-350,105));step(.1)
    assert(east:get_attr('移动速度')==speed)
    east:set_point(makePt(940,105));step(.1)
    assert(east:get_attr('移动速度')==speed+70)
    apply('game.ore')
    assert(east:get_attr('移动速度')==speed)
    step(4.2)
    assert(#grove.nodes==15)
    for _,id in ipairs({'ore','raid','surge'}) do
        apply('game.'..id);step(4.1)
        assert(state().event.phase=='active')
        apply('game.restart')
        assert(not state().event and #grove.nodes==14 and #actors(520020)==0 and grove.stock()==252 and wall.wood()==8)
    end
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    apply('game.ore')
    local point=state().event
    local early=actors(520010)[1]
    early:set_point(makePt(point.x,point.y))
    step(.35)
    local hint=state().event
    assert(hint.phase=='forecast' and (hint.x-point.x)^2+(hint.y-point.y)^2==150^2,'move nearby when occupied')
    step(3.8)
    local node=grove.nodes[15]
    assert(node.p:get_x()==hint.x and node.p:get_y()==hint.y,'last preview is the actual mine')
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    apply('game.ore')
    point=state().event
    local blocker=place('base',point.x,point.y)
    step(4.1)
    local replacement=grove.nodes[15]
    assert(replacement.rich and wall.valid(blocker) and replacement.p:get_x()~=point.x)
    local h=actors(520010)[1]
    h:set_point(makePt(replacement.p:get_x()+130,replacement.p:get_y()))
    press(replacement.p,'RIGHT');step(.5)
    assert(grove.isGathering())
    apply('game.raid')
    assert(not grove.isGathering() and not replacement.u:is_exist() and #grove.nodes==14)
    step(3.1);apply('monster.clear');step(.1)
    assert(not state().event and meme.bag.F==0 and #actors(520020)==0)
    apply('game.surge');apply('monster.spawn');apply('monster.frozen',true)
    step(4.1)
    local boosted=actors(520020)[1]
    apply('monster.speed',310)
    assert(boosted:get_attr('移动速度')==380)
    apply('game.ore')
    assert(boosted:get_attr('移动速度')==310)
    step(4.1);h:set_hp(0);step(.25)
    assert(state().stage=='lose' and not state().event and #grove.nodes==14)
    assert(not R.apply('game.ore'))
    apply('game.defaults')
    print('PASS 9201 occupied point fallback, interrupted hand mining, debug clear without loot, speed edit and defeat teardown')
    print('PASS 9201 world events, natural forecast, hand +2, priority farm +2, uninterrupted fallback, interception, retreat, area exit, F8 and reset')
end

do
    local map=require 'battle_map'
    assert(map.direction(900,0)=='东' and map.direction(0,400)=='南' and map.direction(-1,-1)=='西北')
    assert(select(2,map.project(0,1260))<112 and select(2,map.project(0,-1260))>112)
    -- 波次计数不含游荡目标，顶栏也必须只跟本波方向。两侧同时越界时分别指路。
    local function liveAt(x,y)
        return {is_exist=function() return true end,is_alive=function() return true end,
            get_point=function() return makePt(x,y) end}
    end
    local flank,front=liveAt(-120,0),liveAt(1300,0)
    local opposing=map.scan(liveAt(0,0),{},{},{},{flank,front},{id='raid',x=-120,y=0},false,{[flank]=true})
    assert(opposing.direction=='东' and opposing.event.direction=='西','raid must not replace wave direction')
    local x,y=map.edge(-200,470,1672,941,54)
    assert(x==54 and y>460)
    x,y=map.edge(1900,470,1672,941,26)
    assert(x==1646 and y>460)
    x,y=map.edge(800,100,1672,941,26)
    assert(x<836 and y>=220,'bottom bar hides enemy')
    assert(not map.edge(800,400,1672,941,26))
    local panel=require 'camera_panel'
    local bounds=panel.bounds
    panel.bounds=function() return 1125,267,534,590 end
    local dx,dy=map.edge(2000,470,1672,941,26)
    assert(dx<=1100 and dy>460)
    dx,dy=map.edge(1400,470,1672,941,54)
    assert(dx<1080 and dy>460)
    panel.bounds=bounds
    for _,v in ipairs({{0,0},{940,105},{-260,105},{-2175,3190},{5000,-5000}}) do
        local x,y=map.project(v[1],v[2])
        assert(x>=30 and x<=194 and y>=30 and y<=194)
        local point=map.unproject(x,y)
        assert(math.abs(point:get_x()-v[1])<.01 and math.abs(point:get_y()-v[2])<.01)
    end
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    local w=place('base',-575,325)
    apply('game.ore');step(4.1)
    apply('game.index',3);apply('game.jump');step(.1)
    local function points()
        local view=state().map
        local n={}
        for _,p in ipairs(view.points) do n[p.kind]=(n[p.kind] or 0)+1 end
        return n,view
    end
    local n,view=points()
    assert(n.hero==1 and n.gate==5 and n.wood==14 and n.ore==1 and n.event==1)
    assert(n.base==1 and n.elite==3 and n.enemy==5 and view.direction=='东')
    local h=actors(520010)[1]
    h:set_point(makePt(1700,50));step(.2)
    n,view=points()
    assert(view.direction:find('西') and view.hero.x==1700)
    apply('game.boss');step(.2)
    n=points()
    assert(n.boss==1 and not n.enemy and not n.elite)
    require('tide').boss.unit:set_hp(0);step(.3)
    assert(#state().map.points==0)
    apply('game.restart')
    n=points()
    assert(n.hero==1 and n.wood==14 and n.gate==5 and not n.ore and not n.base and not n.event and not n.boss)
    apply('game.defaults')
    print('PASS 9201 map inverse, cardinal directions, hero movement, 5 gates, 14 wood, ore, event, structure, squad, boss, victory and reset')
end

do
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    local cam,tips=require 'camera02',require 'tooltip'
    local zoomed,centered=nil,nil
    local oldZoom,oldCenter=y3.camera.set_distance,y3.camera.linear_move_by_time
    y3.camera.set_distance=function(_,d) zoomed=d end
    y3.camera.linear_move_by_time=function(_,p) centered=p end
    -- 没有进入视口前，原生客户端可能持续上报左上角 (0,1)。
    local projection=y3.game.world_pos_to_camera_pos
    y3.game.world_pos_to_camera_pos=function(p) return 836+p:get_x()*.4,470-p:get_y()*.4 end
    mouseUi.x,mouseUi.y=0,1
    cam.reset();step(.7)
    assert(centered:get_x()==-260 and centered:get_y()==105,'startup corner pushed camera')
    mouseUi.x,mouseUi.y=.5,.5;step(.1)
    mouseUi.x,mouseUi.y=.994,.5;step(.2)
    assert(centered:get_x()~=-260,'edge should arm after entering viewport')
    cam.center();step(.3)
    assert(centered:get_x()==-260 and centered:get_y()==105,'F1 should hold until edge re-entry')
    y3.game.world_pos_to_camera_pos=projection
    print('PASS 9201 idle startup corner, intentional edge and F1 edge release')
    local function wheel(up) fireEvent('鼠标-滚轮:'..(up and 0xF3 or 0xF4)) end
    mouseUi.x,mouseUi.y=.5,.5
    wheel(true);step(.06)
    assert(zoomed and zoomed>5200 and zoomed<5500)
    local reverse=math.min(5500,math.floor(cam.zoomState()+.5)+300)
    wheel(false);step(.85);assert(zoomed==reverse)
    for i=1,6 do wheel(false) end
    step(1);assert(zoomed==5500 and cam.snapshot().distance==5500)
    mouseUi.x,mouseUi.y=.052,.09
    wheel(true);step(.3);assert(zoomed==5500)
    local function overlapsHud(x,y)
        mouseUi.x,mouseUi.y=x/1672,y/941
        assert(not cam.wheel(-1),'wheel passed HUD at '..x..','..y)
        cmd('Q')
        press(makePt(225,125))
        assert(wall.previewing() and wall.wood()==8 and wall.count()==0,'click passed HUD')
        cmd('ESCAPE')
        mouseUi.x,mouseUi.y=.5,.5
    end
    apply('game.ore');step(.2)
    overlapsHud(342,901)
    apply('game.boss');step(.2)
    overlapsHud(836,860)
    apply('monster.frozen',true);apply('monster.amount',13);apply('monster.spawn');step(.2)
    overlapsHud(98,224)
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    print('PASS 9201 event, boss and dense map readouts block Q placement and wheel')
    mouseUi.x,mouseUi.y=.5,.5
    for i=1,18 do wheel(true) end
    step(1);assert(zoomed==1800 and cam.snapshot().distance==5500)
    cam.panTo(makePt(-9000,5500))
    assert(centered:get_x()==-5000 and centered:get_y()==5000)
    fireEvent('键盘-按下:F1');fireEvent('键盘-抬起:F1')
    assert(cam.zoomState()==5500)
    assert(centered:get_x()==-260 and centered:get_y()==105)
    step(.5)
    y3.camera.set_distance,y3.camera.linear_move_by_time=oldZoom,oldCenter
    apply('game.restart');assert(cam.zoomState()==5500)
    local h=actors(520010)[1]
    cmd('PICK_G');cmd('KEY_6');assert(meme.slots(meme.hero)[2].item=='G')
    cmd('KEY_5');cmd('X');local w=meme.hero
    cmd('KEY_6');petal()
    assert(w.activeSlot==1 and w.slots[1].item=='X' and w.slots[2].item=='G')
    petal();assert(not w.slots[1].item and meme.bag.X==1)
    cmd('KEY_7');assert(w.activeSlot==1)
    cmd('Q');step(.12);assert(wall.previewing());cmd('ESCAPE');assert(not wall.previewing())
    cmd('Q');press(makePt(225,125),'RIGHT');assert(not wall.previewing() and wall.count()==0)
    local base=place('base',-425,125)
    press(makePt(-425,125));cmd('Q');assert(wall.previewing());cmd('ESCAPE')
    local line,key=tips.world(makePt(-425,125),nil,nowTime)
    assert(key==base and line[2]:find('耐久') and line[4]:find('6 建材'))
    press(makePt(-425,125));base.hp=40
    cmd('R');assert(wall.quote());cmd('CONFIRM')
    press(makePt(-260,105),'RIGHT')
    assert(not wall.action() and not wall.quote() and wall.wood()==7 and base.hp==40)
    local function hint(x,y)
        return tips.world(makePt(x,y),nil,nowTime,state().event,{makePt(940,105)},h)
    end
    assert(hint(940,105)[1]=='危险出怪口' and hint(-260,105)[1]=='开拓者')
    assert(hint(-765,105)[1]:find('活木'))
    apply('game.ore')
    assert(hint(-1175,175)[2]:find('后出现'))
    step(4.15)
    local ore=hint(-1175,175)
    assert(ore[1]:find('原质富矿') and ore[3]:find('2 建材'))
    apply('game.surge');step(4.1)
    assert(hint(630,105)[3]:find('移速'))
    apply('monster.eliteE');step(.2)
    local enemy=actors(520020)[1]
    assert(tips.world(enemy:get_point(),enemy,nowTime)[3]:find('生机'))
    apply('game.defaults')
    print('PASS 9201 transient wheel damping, HUD guard, map clamp, single F1, two-way slot selection, cancel, live hover, event time and loot')
end

do
    local book=require 'meme_catalog'
    local slots={}
    local permutations=0
    local function visit(depth,used)
        if depth>6 then
            local b,h,e=book.resolve(slots,'base'),book.resolve(slots,'hero'),book.resolve(slots,'enemy')
            assert(b.shoot and b.loads==2 and b.gatherRadius==680 and b.healRadius==620 and b.hops==2)
            assert(b.interval==.5 and b.chill==1.25 and b.rangeBonus==240 and not b.splashRadius)
            assert(h.cut==12 and h.reflect==24 and h.handYield==2 and h.heal==6 and h.splash==10 and h.shockRadius==325)
            assert(e.drain==.35 and e.farmThreat==850 and e.attackRate==2 and e.reflect==8 and e.splash==6 and e.heal==3)
            permutations=permutations+1
            return
        end
        for _,key in ipairs({'Z','X','C','G','E','F'}) do
            if not used[key] then
                used[key]=true;slots[depth]={item=key,open=true}
                visit(depth+1,used)
                used[key]=nil
            end
        end
    end
    visit(1,{})
    assert(permutations==720)
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    apply('game.pulse')
    local w=place('base',225,125)
    local h=actors(520010)[1]
    meme.swap(w,'C')
    apply('game.surge');step(4.1)
    apply('monster.spawn')
    local u=actors(520020)[1]
    u:set_point(makePt(545,125));step(.2)
    assert(math.abs(u:get_attr('移动速度')-(210*.52+70))<.001)
    apply('monster.speed',310);step(.2)
    assert(math.abs(u:get_attr('移动速度')-(310*.52+70))<.001)
    meme.swap(w,'V');step(.2)
    assert(u:get_attr('移动速度')==380)
    apply('game.ore');step(.1)
    assert(u:get_attr('移动速度')==310)
    apply('game.defaults')
    assert(not meme.loot and not meme.reward and not meme.untilTime and meme.page==1)
    print('PASS 9201 all 720 slot permutations x 3 carriers; combined aura, surge and debug speed restore; clean rewards')
end

do
    local ring,ptr,tide=require 'tower_ring',require 'pointer',require 'tide'
    local function clocks()
        local n=0
        for _,timer in ipairs(timers) do if not timer.removed then n=n+1 end end
        return n
    end
    apply('game.defaults');step(.25)
    local base=clocks()
    for i=1,9 do
        apply('game.pause',true);apply('build.instant',true)
        apply('game.empty');apply('game.all')
        local h=actors(520010)[1]
        wall.setWood(70)
        local w=place('base',-575,375)
        for slot=3,6 do wall.unlock(w,slot) end
        for slot,key in ipairs(meme.keys) do meme.swap(w,key,h,slot) end
        apply(({'game.ore','game.raid','game.surge'})[i%3+1])
        step(4.12)
        apply('game.boss')
        step(.25)
        local u=tide.boss.unit
        assert(meme.count(w)==6 and state().event)
        ring.arc(h:get_point(),u:get_point(),nowTime)
        ptr.mark(makePt(10,15),playerObj)
        cmd('Q')
        assert(wall.previewing())
        if i%2==0 then u:set_hp(0) end
        local trees=grove.nodes
        apply('game.defaults')
        local r,fx=wall.transients(),ring.transients()
        assert(r.timers==0 and r.popup==0 and r.slows==0 and not r.paths and not r.quote and not r.draft)
        assert(fx.bolts==0 and fx.fields==0 and fx.visible==0 and not fx.event)
        assert(not ptr.pending() and tide.pendingDeaths()==0 and not tide.boss and #tide.bosses==0)
        assert(not require('structure_health').layout and not state().event)
        assert(#state().map.points==20 and #grove.nodes==14 and wall.wood()==8 and #wall.ledger()==0)
        assert(not w.unit:is_exist() and not h:is_exist() and not u:is_exist())
        for _,tree in ipairs(trees) do assert(not tree.u:is_exist()) end
        step(.3)
        assert(clocks()==base and not meme.reward and not meme.loot and #actors(520020)==0)
        assert(meme.bag.G==1 and meme.bag.X==1 and meme.count(meme.hero)==0)
    end
    print('PASS 9201 nine resets under active events, boss, deaths, aura, marker, shot and placement; stable clocks',base)
end

do
    -- 500 次 90 毫秒轮询等于 45 秒。持续采集不得每次都丢弃跨过截止时刻的零头。
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    local w=place('base',-575,375)
    meme.swap(w,'G',actors(520010)[1],1)
    local amount=wall.wood()
    for i=0,500 do grove.step(nowTime+i*.09,{w}) end
    assert(wall.wood()==amount+30,'45 seconds of continuous gathering, actual '..(wall.wood()-amount))
    grove.step(nowTime+70,{w})
    grove.step(nowTime+70.09,{w})
    assert(wall.wood()==amount+31,'no burst after a suspended tick')
    apply('game.defaults')
    print('PASS 9201 45s uninterrupted gathering, 30 payouts and no catch-up burst')
end

do
    local players=require 'players'
    local primary,second=players.get(1),players.get(2)
    local other=meme.forPlayer(2)
    assert(primary==players.primary and primary.player==playerObj and primary.hero==actors(520010)[1])
    assert(primary~=second and primary.input~=second.input and primary.input.pending~=second.input.pending)
    assert(primary.inventory==meme and other==second.inventory and other~=meme and other.hero~=meme.hero)
    assert(primary.account~=second.account and wall.wood(1)==8 and wall.wood(2)==8)
    local p2={get_id=function() return 2 end}
    assert(players.bind(p2)==second and second.player==p2)
    assert(not pcall(players.get,0) and not pcall(players.get,31) and not pcall(players.get,1.5))
    wall.addWood(20,'自动采集',2)
    assert(wall.wood(2)==28 and wall.wood()==8 and #wall.ledger(2)==1 and #wall.ledger()==0)
    assert(wall.unlock(other.hero,3)=='不可扩槽' and wall.wood(1)==8)
    wall.unlock(other.hero,3,2)
    assert(meme.capacityOf(other.hero)==3 and wall.wood(2)==22 and meme.capacityOf(meme.hero)==2)
    other.swap(other.hero,'G')
    assert(other.bag.G==0 and meme.bag.G==1 and meme.count(meme.hero)==0)
    assert(meme.swap(other.hero,'V')=='无操作权限' and other.hero.slots[1].item=='G')
    second.input.selected,second.input.arming,second.input.order='enemy','G','attack'
    second.input.pending.LEFT={round=2}
    fireEvent('键盘-按下:Q',{player=p2})
    fireEvent('鼠标-按下:RIGHT',{player=p2,pointing_world_pos=makePt(20,105)})
    assert(not wall.previewing() and not primary.input.pending.RIGHT and primary.input.selected=='hero')
    apply('game.pause',true);apply('build.instant',true)
    local w=place('base',225,125)
    press(makePt(225,125))
    assert(w.player_id==1 and w.account==primary.account and primary.input.structure==w)
    assert(other.swap(w,'X')=='无操作权限' and not meme.has(w,'X'))
    assert(not wall.select(w,2) and wall.selection(1)==w and not wall.selection(2))
    assert(wall.unlock(w,3,2)=='不可扩槽' and wall.wood(2)==22)
    assert(wall.wood(1)==7 and second.input.pending.LEFT.round==2 and second.input.selected=='enemy')
    cmd('Q')
    assert(primary.input.draft and not second.input.draft)
    apply('game.defaults')
    for _,s in ipairs({primary,second}) do
        assert(s.account.balance==8 and #s.account.entries==0 and s.inventory.bag.G==1 and s.inventory.bag.X==1)
        assert(s.input.selected=='hero' and not s.input.structure and not s.input.arming and not s.input.draft)
        assert(s.input.order=='idle' and next(s.input.pending)==nil and meme.capacityOf(s.inventory.hero)==2)
    end
    assert(second.player==p2 and not second.hero and state().player_id==1)
    local grove=require 'grove'
    local tree=grove.nodes[1]
    primary.hero:set_point(makePt(-625,105))
    second.hero=y3.unit.create_unit(p2,520010,makePt(-905,105),0)
    other.swap(other.hero,'G',second.hero)
    assert(grove.begin(tree,nowTime,nil,1) and grove.begin(tree,nowTime,nil,2))
    assert(grove.isHarvesting(1) and grove.isHarvesting(2))
    grove.step(nowTime+.6,{})
    assert(primary.input.gather.work==second.input.gather.work/2)
    grove.stop(false,1)
    assert(not grove.isGathering(1) and grove.isHarvesting(2))
    grove.step(nowTime+1.01,{})
    assert(tree.left==16 and wall.wood(1)==8 and wall.wood(2)==10)
    assert(meme.bag.G==1 and other.bag.G==0 and #wall.ledger(1)==0 and #wall.ledger(2)==1)
    local ore=grove.openMine(nowTime+18)
    for id,slot in players.each() do
        slot.hero:set_point(makePt(ore.p:get_x()+(id==1 and 130 or -130),ore.p:get_y()))
        assert(grove.begin(ore,nowTime+1.1,nil,slot.player_id))
    end
    grove.step(nowTime+2.11,{})
    assert(ore.left==46 and ore.total==4 and wall.wood(1)==8 and wall.wood(2)==14 and grove.stock()==250,
        table.concat({ore.left,wall.wood(1),wall.wood(2),grove.stock()},'/'))
    grove.closeMine(ore)
    assert(not grove.isGathering(1) and not grove.isGathering(2))
    second.hero:remove()
    apply('game.defaults')
    assert(not second.hero and wall.wood(2)==8 and other.bag.G==1)
    print('PASS 9201 player IDs 1/2, independent inventory, ledger, selection, input queue, concurrent gathering, foreign actions and restart')
end

do
    -- 视图未动时只采四个相机参照点，移镜、半径与位置变化必须在下一次绘制生效。
    local ring=require 'tower_ring'
    local original=y3.game.world_pos_to_camera_pos
    local count,dx=0,0
    y3.game.world_pos_to_camera_pos=function(point)
        count=count+1
        return 840+point:get_x()*.4+dx,465+point:get_y()*.4
    end
    local w={x=100,y=75}
    ring.reset()
    ring.draw(playerObj,nowTime,w,520)
    local first=count
    local fx=ring.transients()
    assert(first>100 and fx.visible>100)
    count=0;ring.draw(playerObj,nowTime+.05,w,520)
    assert(count==4 and ring.transients().visible==fx.visible)
    dx=20;count=0;ring.draw(playerObj,nowTime+.1,w,520)
    assert(count==first)
    count=0;ring.draw(playerObj,nowTime+.15,w,680)
    assert(count>100)
    w.x=w.x+50;count=0;ring.draw(playerObj,nowTime+.2,w,680)
    assert(count==first)
    ring.reset()
    assert(ring.transients().visible==0)
    y3.game.world_pos_to_camera_pos=original
    print('PASS 9201 projection cache invalidation on pan, range, position and restart')
end

do
    apply('game.defaults');apply('game.pause',true);apply('game.arc');cmd('F');cmd('S')
    apply('build.instant',true);apply('build.remote',true)
    local w=place('base',-25,125)
    apply('monster.frozen',true);apply('monster.spawn');apply('monster.spawn')
    step(1.12)
    local hero,group=actors(520010)[1],actors(520020)
    local a,b=group[1],group[2]
    a:set_point(makePt(-290,195));b:set_point(makePt(-200,260));b:set_hp(10)
    local strikes={{source=b,target=w}}
    assert(hit(a,hero)==0)
    wall.engage(a,hero)
    wall.defend(nowTime,true,strikes)
    assert(w.hp==144 and b._anim=='attack1_x')
    nowTime=nowTime+.49
    local count=0
    wall.defend(nowTime,true,strikes,false,function(source)
        count=count+1
        meme.splash(source,group,hero,nowTime)
    end)
    assert(count==1 and hero:get_hp()==302 and not b:is_alive() and w.hp==126,
        ('mixed same peak count=%d hero=%g monster=%g wall=%g'):format(count,hero:get_hp(),b:get_hp(),w.hp))
    apply('game.defaults')
    print('PASS 9201 simultaneous structure and hero hits precede lethal splash')
end

do
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
    local w=place('base',225,125)
    local p=makePt(225,125)
    for _,k in ipairs({'Z','X','C','G'}) do meme.grant(k) end
    local function tap(k)
        fireEvent('键盘-按下:'..k,{player=playerObj})
        press(p)
    end
    cmd('PICK_Z');press(p)
    tap('X')
    local slots=meme.slots(w)
    assert(slots[1].item=='Z' and slots[2].item=='X','physical hotkey must fill second open slot')
    local old=meme.bag.C
    cmd('PICK_C');press(p)
    assert(meme.bag.C==old and slots[1].item=='Z' and slots[2].item=='X','full must not replace')
    wall.setWood(40)
    wall.unlock(w,3)
    cmd('PICK_C');press(p)
    assert(slots[3].item=='C' and meme.bag.C==old-1 and slots[1].item=='Z' and slots[2].item=='X')
    cmd('PICK_G');cmd('KEY_6')
    assert(slots[2].item=='G' and slots[1].item=='Z' and slots[3].item=='C')
    print('PASS 9503 world auto-insert 1/2 2/3 full refusal and explicit replacement')
end

do
    local tide,clock=require 'tide',require 'attack_clock'
    local function setup(id)
        apply('game.defaults');apply('game.pause',true);apply('build.instant',true)
        local w=place('base',225,125)
        apply('monster.spawn')
        local u=actors(520020)[1]
        local k=tide.create(id)
        tide.attach(u,k,nowTime)
        u:set_point(makePt(475,125))
        k.invasion=id~='eel'
        return w,u,k
    end
    for _,id in ipairs{'fin','boss','eel'} do
        local w,u,k=setup(id)
        local a=assert(clock.start(u,w,makePt(w.x,w.y),nowTime,k,w))
        local ready=a.ready
        if id=='fin' then w.unit:remove() else w.hp=0 end
        wall.defend(nowTime,false,{})
        assert(not wall.valid(w) and not k.planted and not k.plantedTarget and not a.locked and not a.victim)
        assert(a.ready==ready and not clock.start(u,w,makePt(w.x,w.y),nowTime,k,w))
    end
    -- 爆囊先结算，再让同帧普攻重新审视目标，不得把旧命中转给旁边的墙。
    local w,u,k=setup('boss')
    local nextWall=place('base',75,-225)
    local h=actors(520010)[1]
    h:set_point(makePt(-1300,825))
    u:set_hp(600)
    w.hp=40
    local a=assert(clock.start(u,w,makePt(w.x,w.y),nowTime,k,w))
    require('depth').fuse(u,nowTime-1.2)
    wall.arrive(u,nowTime-2)
    wall.defend(nowTime,true)
    assert(not wall.valid(w) and not a.victim and not a.locked and nextWall.hp==nextWall.maxHp)
    assert(wall.decision(u).target==nextWall.id)
    print('PASS 9802 hostile sac blast retires target and reselects adjacent wall without transferring hit')
    w,u,k=setup('fin')
    h=actors(520010)[1]
    u:set_point(makePt(1700,125))
    h:set_point(makePt(-10,125))
    apply('monster.frozen',true)
    wall.select(w)
    assert(wall.request('拆除',playerObj,h))
    assert(wall.confirm(wall.quote()))
    step(3.5)
    assert(w.hp==144 and not wall.valid(w) and not wall.at(makePt(w.x,w.y)))
    apply('monster.frozen',false)
    u:set_point(makePt(465,125))
    wall.hunt(u,h)
    assert(k.marching=='hero' and k.destination:get_x()==h:get_point():get_x())
    print('PASS 9802 full HP dismantle and 475cm hero approach')
    w,u,k=setup('eel')
    k.cast={target=w,due=nowTime+1}
    u:add_state('禁止移动')
    w.hp=0
    wall.defend(nowTime,false,{})
    assert(not k.cast)
    w,u,k=setup('boss')
    h=actors(520010)[1]
    h:set_point(makePt(1000,825))
    local b=k.encounter
    b.next=nowTime
    tide.tick(nowTime,function() return w end)
    assert(b.area and b.target==w)
    local tech=require 'research'
    wall.setWood(40);tech.collect(20)
    tech.learn(1,h,1);tech.learn(1,h,1)
    local original=w.unit
    function original:set_name(value) self._name=value end
    function original:set_outlined_color() end
    function original:set_outline_visible() end
    tech.evolve(w,1)
    assert(w.form==1 and wall.valid(w) and original==w.unit and not b.area and not b.target)
    w.hp=0
    wall.defend(nowTime,false,{})
    u:set_point(makePt(-260,105))
    wall.arrive(u,nowTime-2)
    wall.hunt(u,h)
    assert(k.breached and k.marching and k.destination:get_x()==1000)
    u:set_point(makePt(250,105))
    wall.hunt(u,h)
    assert(k.destination:get_x()==1000,'must not turn back after crossing camp')
    print('PASS 9802 boss/fin/eel death, invalid handle, cooldown, cast, evolve, camp handoff')
end

do
    apply('game.defaults');apply('game.pause',true);apply('build.instant',true);apply('build.remote',true)
    local slot=require('players').primary
    local h=actors(520010)[1]
    local w=place('base',225,125)
    local function pointAt(x,y)
        mousePos.x,mousePos.y=x,y
        step(.1)
        local d=assert(slot.input.draft)
        local mask=''
        for i=1,9 do mask=mask..(d.preview.blockedCells[i] and 'R' or 'G') end
        return mask,d
    end
    mousePos.x,mousePos.y=325,125
    assert(wall.begin(playerObj,h,'base'))
    local mask,d=pointAt(326,123)
    local ghost=assert(d.ghost)
    assert(ghost:get_model()==134293115 and ghost:get_facing()==90)
    assert(wall.rotate() and ghost:get_facing()==0 and d.ghost==ghost)
    assert(mask=='RRRGGGGGG' and d.preview.x==325 and d.preview.y==125 and d.reason)
    local wood=wall.wood()
    assert(not wall.place(makePt(325,125)) and wall.wood()==wood)
    assert(pointAt(375,125)=='GGGGGGGGG' and d.ghost==ghost and not d.reason)
    assert(ghost:get_model()==134293114 and ghost:get_facing()==0)
    assert(ghost._scale==w.unit._scale and ghost._radius==0 and ghost:get_key()==520034)
    local owner={}
    local footprint=require 'footprint'
    footprint.register(owner,makePt(375,125))
    assert(pointAt(375,125)=='GGGGRGGGG' and d.reason)
    assert(ghost:get_model()==134293115)
    footprint.remove(owner)
    wall.sources({makePt(475,125)})
    assert(pointAt(375,125)=='GGGGGGRRR')
    wall.sources({})
    h:set_point(makePt(375,125))
    assert(pointAt(375,125):sub(5,5)=='R' and not wall.place(makePt(375,125)))
    h:set_point(makePt(-260,105))
    assert(pointAt(375,125)=='GGGGGGGGG')
    wall.cancel()
    assert(not ghost:is_exist() and wall.wood()==wood and wall.count()==1)
    local neighbor=place('base',375,125)
    assert(w.unit._scale==1.5 and neighbor.unit._scale==w.unit._scale)
    assert(wall.begin(playerObj,h,'base'))
    local draft=slot.input.draft
    apply('game.restart')
    assert(not draft.ghost and not slot.input.draft)
    print('PASS 9804 3D tint, rotation, nine-cell preview matches placement, adjacency, terrain, resource, hero, ghost reuse, cancellation and reset')
end
