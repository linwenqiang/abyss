local h,u
local function setup()
    resetHook()
    step(.4)
    for _,v in pairs(units) do if v._key==520010 and v:is_alive() then h=v end end
    wall.setWood(12)
    wall.setSeconds(.5)
end
local function build(kind,x,y)
    h:set_point(makePt(620,y))
    assert(wall.begin(playerObj,h,kind))
    local p=makePt(x,y)
    assert(wall.place(p))
    step(1.5)
    return assert(wall.at(p))
end
local function start()
    h:set_point(makePt(-260,105))
    AbyssV01Debug.command('INTERNAL_NEXT_WAVE')
    for _,v in pairs(units) do
        if v._owner==enemyObj and v._key==520020 and v:is_alive() then u=v end
    end
    u:set_attr('移动速度',210)
    u:set_attr('攻击范围',110)
    step(.95)
    assert(not wall.decision(u))
    step(.12)
    return assert(wall.decision(u))
end
for n=0,3 do
    setup()
    local tower=n==3 and build('tower',175,125)
    local mid=n>0 and build('wall',375,125)
    if n>=2 then build('wall',375,-25); build('wall',375,275) end
    local d=start()
    print('sample',n,d.reason,d.extra,d.actualLength,d.baseLength)
    if n<2 then
        assert(d.target==0 and d.extra<1)
        step(3)
        assert(u._target==h and #wall.hits()==0)
    else
        assert(d.target==mid.id and d.extra>=1)
        step(2)
        assert(#wall.hits()>0 and wall.hits()[1].target==mid.id)
        if tower then
            d=wall.decision(u)
            assert(d.primary==tower.id and d.target==mid.id and tower.hp==tower.maxHp)
        end
    end
end
-- 独立推进游戏时钟，不调用适配器的自动移动，复现卡死、记录到期和同距重选。
local function inspect(t)
    nowTime=t
    wall.hunt(u,h)
    return wall.decision(u)
end
local function freeze()
    u:stop()
    u:set_point(makePt(940,105))
    wall.wave(nowTime-2)
    return nowTime
end
setup()
local mid=build('wall',375,125)
start()
local t=freeze()
local d=inspect(t)
local delta=d.actualLength-d.baseLength
u:set_attr('移动速度',delta/.99)
d=inspect(t+1)
assert(math.abs(d.extra-.99)<.0001 and d.target==0)
t=freeze()
u:set_attr('移动速度',delta)
d=inspect(t)
assert(d.extra==1 and d.target==mid.id and #wall.hits()==0)
u:set_attr('移动速度',210)
t=freeze()
assert(inspect(t).target==0 and inspect(t+1).target==0)
assert(inspect(t+2).target==mid.id and #wall.hits()==0)
u:set_point(makePt(570,125))
mid.hp=18
wall.defend(nowTime,true)
assert(not wall.valid(mid) and wall.hits()[1].lethal)
assert(inspect(t+2.05).target==0 and u._moving)
print('PASS D5 0.99 / 1.00, stuck, breach, immediate reroute')
setup()
local a=build('tower',425,275)
local b=build('tower',425,-25)
start()
t=freeze()
u:set_point(makePt(940,125))
a.ready,b.ready=t,t
wall.defend(t,true)
d=inspect(t+1)
assert(d.primary==a.id and d.source==a.id and d.damage==15 and d.sourceTime==t)
u:set_point(makePt(1300,-25))
assert(inspect(t+3).primary==a.id)
assert(inspect(t+3.001).primary==0)
u:set_point(makePt(940,125))
wall.defend(nowTime,true)
d=inspect(nowTime+1)
assert(d.primary==a.id)
wall.select(a)
assert(wall.request('拆除',playerObj,h))
assert(wall.confirm(wall.quote()))
wall.cancel()
assert(inspect(nowTime+.01).primary==b.id)
b.bow:remove()
wall.count('tower')
assert(inspect(nowTime+.01).primary==0)
u:set_point(makePt(620,275))
wall.defend(nowTime,true)
wall.defend(nowTime+1,true)
d=inspect(nowTime+1)
assert(d.primary==a.id)
h:set_point(makePt(700,275))
assert(inspect(nowTime+.01).reason=='近战')
print('PASS D5 tie, sticky focus, 3s expiry, dismantle/cancel, invalid part, melee')
setup()
start()
t=freeze()
local count=0
function u:move_to_pos(p) count=count+1 end
for i=0,29 do inspect(t+i*.1) end
assert(count==2,'excluded route orders '..count)
assert(inspect(t+3) and count==3)
print('PASS D5 failed route excluded for 1s')
setup()
mid=build('wall',375,125)
start()
t=freeze()
local terrain=y3.ground.get_collision
u:set_attr('移动速度',0)
assert(not inspect(t) and not u._moving)
u:set_attr('移动速度',50)
y3.ground.get_collision=function(p)
    local x,y=math.abs(p:get_x()-375),math.abs(p:get_y()-125)
    -- 仅注入不可站立的攻击位，格心仍可走；整片静态地形另测。
    if x<=226 and y<=226 and (x<190 or y<190) and (x%50~=0 or y%50~=0) then return 1 end
    return terrain(p)
end
d=inspect(t+.1)
assert(d.extra>=1 and d.target==0 and u._moving,'unreachable blocker should be bypassed')
y3.ground.get_collision=function(p)
    if p:get_x()>100 and p:get_x()<650 then return 1 end
    return terrain(p)
end
t=freeze()
assert(not inspect(t) and not u._moving and #wall.hits()==0)
y3.ground.get_collision=terrain
print('PASS D5 stationary, unreachable first blocker, no route')
setup()
a=build('tower',425,275)
start()
t=freeze()
u:set_point(makePt(940,125))
local other=makeUnit(enemyObj,520020,makePt(730,125),0)
other:set_attr('最大生命',162)
other:set_hp(162)
wall.configure({u,other},{makePt(940,105)})
a.ready=t
wall.defend(t,true)
assert(other:get_hp()==147 and inspect(t+1).primary==0)
wall.hunt(other,h)
assert(wall.decision(other).primary==a.id)
local fire=a.bow.damage
a.bow.damage=function() end
wall.configure({u},{makePt(940,105)})
wall.defend(nowTime,true)
assert(inspect(nowTime+1).primary==0)
a.bow.damage=fire
wall.defend(nowTime,true)
assert(inspect(nowTime+1).primary==a.id)
other:remove()
print('PASS D5 only positive damage on this scorpion triggers retaliation')
setup()
a=build('tower',375,125)
start()
step(2)
d=wall.decision(u)
assert(d.primary==a.id and d.target==a.id and d.reason=='反击' and #wall.hits()>0)
local p=u:get_point()
h:set_point(makePt(p:get_x()+75,p:get_y()))
wall.defend(nowTime,true)
assert(wall.decision(u).target==0 and u._target==h)
assert(not wall.consumeMelee(u,h,u:get_common_attack()),'hero switch refunded cooldown')
setup()
mid=build('wall',375,125)
-- 中段移除后净宽 250，足够 170 直径的巨蝎通过。
build('wall',375,-75)
build('wall',375,325)
start()
assert(wall.decision(u).target==mid.id)
h:set_point(makePt(140,125))
wall.select(mid)
assert(wall.request('拆除',playerObj,h))
assert(wall.confirm(wall.quote()))
u:set_attr('移动速度',0)
u:stop()
step(2.5)
assert(not wall.valid(mid))
u:set_attr('移动速度',210)
step(.12)
assert(wall.decision(u).target==0 and #wall.hits()==0 and u._moving)
print('PASS D5 retaliation to hero shared cooldown and demolition reroute')
setup()
a=build('tower',425,275)
b=build('tower',425,-25)
start()
t=freeze()
u:set_point(makePt(940,125))
a.ready,b.ready=t,t
for i=0,3 do
    nowTime=t+i
    wall.defend(nowTime,true)
    if i==1 or i==2 then assert(wall.decision(u).primary==a.id) end
end
d=assert(wall.decision(u),'stalled source blocked a second valid route')
assert(d.primary==b.id and d.sourceTime==t+2 and u._moving and u._dest.y<125)
assert(inspect(t+3.5).primary==b.id)
print('PASS D5 stalled retaliation immediately switches to the other firing tower')
setup()
start()
t=freeze()
-- 中间一格静态地形不在任一端点；实走和对照都不应穿过去。
y3.ground.get_collision=function(p)
    if p:get_x()>=400 and p:get_x()<450 and p:get_y()>=100 and p:get_y()<150 then return 1 end
    return terrain(p)
end
d=assert(inspect(t),'one rock should not seal the map')
assert(d.target==0 and d.actualLength>1090 and d.actualLength==d.baseLength and u._moving)
for i=1,6 do
    if u._target==h then break end
    local q=assert(u._dest)
    local p=u:get_point()
    for j=0,100 do
        local x=p:get_x()+(q.x-p:get_x())*j/100
        local y=p:get_y()+(q.y-p:get_y())*j/100
        assert(math.max(0,math.abs(x-425)-25)^2+math.max(0,math.abs(y-125)-25)^2>=85^2)
    end
    u:set_point(makePt(q.x,q.y))
    inspect(t+i*.2)
end
assert(u._target==h,'detour did not reach hero')
t=freeze()
y3.ground.get_collision=function(p)
    if p:get_x()>=400 and p:get_x()<450 then return 1 end
    return terrain(p)
end
assert(not inspect(t) and not u._moving,'continuous barrier across the field')
y3.ground.get_collision=terrain
print('PASS D5 static terrain on segment')
setup()
mid=build('wall',375,125)
start()
t=freeze()
u:set_point(makePt(900,105))
local send=u.move_to_pos
local sent=0
function u:move_to_pos(p,angle)
    sent=sent+1
    send(self,p,angle)
end
assert(inspect(t).reason=='绕行')
u:set_point(makePt(u._dest.x,u._dest.y))
inspect(t+.8)
assert(sent==2 and u._moving)
inspect(t+1)
assert(sent==2,'next leg was longer than first and counted as stuck')
print('PASS D5 progress survives a turn onto a longer segment')
setup()
a=build('tower',175,125)
mid=build('wall',375,125)
build('wall',375,-25)
build('wall',375,275)
start()
t=freeze()
-- 还原墙后塔实机坐标。模拟引擎按格返回已落成墙体的碰撞。
y3.ground.get_collision=function(p)
    if p:get_x()>=300 and p:get_x()<450 and p:get_y()>=-100 and p:get_y()<350 then return 1 end
    return terrain(p)
end
u:set_point(makePt(590,105))
a.ready=t
wall.defend(t,true)
for i,x in ipairs({618,625,611,590}) do
    u:set_point(makePt(x,105))
    nowTime=t+i
    wall.defend(nowTime,true)
    d=wall.decision(u)
    assert(d.primary==a.id and d.target==mid.id and math.abs(d.baseLength-(x-400))<.01)
end
y3.ground.get_collision=terrain
print('PASS D5 knockback keeps the nearest blocking section')
