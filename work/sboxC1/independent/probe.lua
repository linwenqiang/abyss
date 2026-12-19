-- Run in work/sboxC with Lua 5.4 only. Reuse the test fixture, but drive a different scenario.
local f=assert(io.open('walltest/check.lua'))
local fixture=f:read('a'):match('^(.-)\nreset%(%)\r?\n')
f:close()
assert(fixture)
if arg[1] then fixture=fixture:gsub('src/%?%.lua',function() return arg[1]..'/?.lua' end) end
assert(load(fixture .. '\n' .. [=[
reset()
local cfg=require 'sandbox'
local grove=require 'grove'
local ai=require 'pack_ai'
local function testTime()
    B.wall.seconds=2
    assert(M.begin(owner,hero,'wall'))
    assert(M.place(mouse,done))
    assert(M.enqueue(P(25,175),90))
    while not M.status():match('施工 %d') do step(hero) end
    local startTime=clock
    for i=1,12 do step(hero) end
    B.wall.seconds=.5
    while M.count()==0 do step(hero) end
    local finish=clock-startTime
    print('2s job, new orders changed to 0.5s at 0.6s, first job took',finish)
    settle()
    print('2 jobs finished at',clock-startTime)
    B.wall.seconds=2
    return finish>=1.999
end
local okTime=testTime()
reset()
grove.reset(owner,hero,noop)
local n=grove.pick(P(-765,105));assert(n and grove.begin(n,clock))
local t=clock
for i=1,32 do step(hero); grove.step(clock,{}, {}) end
assert(M.wood()==6)
hero.p=P(100,100)
grove.step(clock,{}, {})
assert(not grove.active)
for i=1,101 do step(hero);grove.step(clock,{}, {}) end
assert(M.wood()==6)
print('PASS grove pick +1 and cancel on leaving')
B.instant=true;B.free=true
local station=build('station',-775,325)
assert(station.source==1)
grove.step(clock,{}, {})
assert(n.station==station and grove.rate==2.5)
assert(not grove.begin(n,clock))
grove.step(clock+24,{}, {})
assert(M.wood()==7)
print('PASS station takeover first cycle, displayed rate',grove.rate, 'actual per minute',60/24)
local tower=build('tower',-275,25)
local trap=build('trap',-50,50)
local function monster(x,y,id)
    local u=actor(P(x,y))
    function u:get_id() return 387+y end
    local d={values=cfg.copy(cfg[id]),id=id}
    u.attrs={['移动速度']=2.1,['攻击范围']=1.1}
    function u:get_attr(k) return self.attrs[k] end
    function u:set_attr(k,v) self.attrs[k]=v end
    function u:set_hp(v) self.hp=v end
    function u:get_hp() return self.hp end
    function u:kill_by(v) self.killedBy=v;self.alive=false end
    ai.apply(u,d)
    return u,d
end
local a,da=monster(-50,0,'scorp')
local b,db=monster(-50,100,'bug')
local stats={[a]=da,[b]=db}
enemies[1],enemies[2]=a,b
grove.step(clock,enemies,stats)
assert(a.hp==162-6-24 and b.hp==58-6)
ai.think(clock,hero,enemies,stats)
assert(a.attrs['移动速度']==1.05 and b.attrs['移动速度']==1.675)
ai.think(clock+1.3,hero,enemies,stats)
assert(a.attrs['移动速度']==2.1 and b.attrs['移动速度']==3.35)
local pre=a.hp
da.values.hp=324
ai.apply(a,da,0,'hp')
assert(a.hp==2*pre)
tower.spec.damage=500
grove.step(clock+1.6,enemies,stats)
assert(not a.alive and a.killedBy==tower.unit and b.alive)
print('PASS tower + trap damage, slow, expiry, hp ratio, lethal owner')
M.reset()
assert(not next(grid) and not next(timers) and M.wood()==5)
assert(okTime,'job duration changed retroactively')
]=]))()
