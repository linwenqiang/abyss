local command=AbyssV01Debug.command
local p=makePt(225,125)
local h
local function setup(kind)
    resetHook()
    step(.4)
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
    assert(wall.begin(playerObj,h,kind) and wall.place(p))
    step(3)
    gesture('LEFT',p)
    return assert(wall.selection())
end
local function button(text)
    for _,n in pairs(uiPool) do
        if n._vis and n._text==text then
            n._parent._events['fast:左键-按下']()
            step(.12)
            return n._parent
        end
    end
    error('missing button '..text)
end
local w=setup('wall')
local ok,why=wall.request('维修',playerObj,h)
assert(not ok and why=='已满血' and wall.wood()==1,why)
w.hp=143
local repair=button('维修')
local q=assert(wall.quote())
assert(q.action=='维修' and q.amount==1 and q.cost==1 and q.seconds==2 and wall.wood()==1)
assert(button('确认维修')~=repair)
assert(wall.wood()==0 and not wall.confirm(q) and not wall.request('拆除',playerObj,h))
step(2.4)
assert(w.hp==144 and w.paid==1 and wall.wood()==0 and not w.job and #wall.ledger()==4)
print('PASS D4 light damage, buttons and single charge')

local function right(w)
    gesture('RIGHT',p,w.bow or w.unit)
    local quote=assert(wall.quote(),'right-click repair')
    assert(quote.action=='维修' and quote.target==w)
    return quote
end
local function start(w)
    local quote=right(w)
    command('CONFIRM')
    command('CONFIRM')
    assert(not wall.confirm(quote) and w.job and wall.wood()==0)
end
local function halfTower()
    local t=setup('tower')
    t.hp=54
    assert(not wall.request('维修',enemyObj,h))
    assert(not wall.request('维修',playerObj,t.mast))
    local quote=right(t)
    assert(quote.cost==1 and quote.amount==54)
    local accepted,reason=wall.confirm(quote)
    assert(not accepted and reason=='缺 1 木' and wall.wood()==0 and not t.job)
    wall.addWood(1)
    return t
end
local function salvage(t,expected)
    command('DEMOLISH')
    assert(wall.quote().amount==expected)
    command('CONFIRM')
    assert(not wall.request('维修',playerObj,h))
    step(2.4)
    assert(not wall.valid(t))
    return wall.wood()
end
local direct=salvage(halfTower(),1)
local t=halfTower()
right(t)
gesture('RIGHT',p)
assert(not wall.quote() and wall.wood()==1)
right(t)
t.hp=55
command('CONFIRM')
assert(wall.quote().amount==53 and not t.job and wall.wood()==1)
key('ESCAPE')
t.hp=54
start(t)
local foe=makeUnit(enemyObj,520020,makePt(425,125),0)
wall.configure({foe},{makePt(940,105)})
local hp=foe:get_hp()
wall.defend(100,true)
assert(foe:get_hp()==hp-15)
local healthText
for _,node in pairs(uiPool) do
    if node._vis and node._text=='54/108' and node._intercept==false then healthText=node end
end
assert(healthText,'missing damaged tower health during repair')
foe:remove()
step(2.4)
assert(t.hp==108 and t.paid==2 and not t.job)
assert(not healthText._vis,'full health should clear the floating bar')
assert(salvage(t,2)==direct and direct==2)
print('PASS D4 right click, permissions, shortfall, reprice, fire, half tower net +1 either way')

w=setup('wall')
w.hp=2
q=right(w)
local collision=y3.ground.get_collision
y3.ground.get_collision=function() return 1 end
ok,why=wall.confirm(q)
y3.ground.get_collision=collision
assert(not ok and why=='无施工点' and wall.wood()==1 and #wall.ledger()==2)
h:set_point(makePt(-1000,125))
start(w)
step(.4)
assert(not w.job.startTime and w.hp==2)
h:set_hp(h:get_hp()-1)
step(.1)
assert(not w.job and wall.wood()==1)
local function cancelled()
    assert(not w.job and wall.wood()==1 and w.hp==2)
    local entries=wall.ledger()
    local n=#entries
    assert(entries[n].reason=='撤销' and entries[n].id==entries[n-1].id)
    command('CANCEL_ACTION')
    wall.interrupt(w)
    assert(wall.wood()==1 and #entries==n)
end
cancelled()
h:set_point(makePt(-10,125))
start(w)
step(.15)
assert(w.job.startTime)
h:set_point(makePt(-66,125))
step(.1)
cancelled()
start(w)
key('S')
cancelled()
start(w)
gesture('RIGHT',makePt(-800,125))
cancelled()
start(w)
button('取消维修')
cancelled()
start(w)
h:set_hp(0)
step(.2)
assert(AbyssV01Debug.state().stage=='lose')
cancelled()
print('PASS D4 no access, walk before timing, hurt, leave, stop, move, cancel, settlement and no double refund')

t=halfTower()
t.hp=3
t.maxHp=107
start(t)
step(2.5)
assert(t.hp==56 and not t.job)
wall.addWood(1)
start(t)
local old=t.job.timer.fn
w=setup('wall')
old()
assert(not wall.action() and wall.wood()==1 and #wall.ledger()==2)
print('PASS D4 odd half cap and stale timer')

wall.hunt=function() end
w.hp=20
while AbyssV01Debug.state().stage=='prep' do step(.05) end
local u
for _,unit in pairs(units) do
    if unit._owner==enemyObj and unit._key==520020 and unit:is_alive() then u=unit;break end
end
u:set_point(makePt(425,125))
step(1.1)
start(w)
assert(wall.strike(u,w).actual==18)
cancelled()
start(w)
step(.2)
local job=w.job
local tick=job.timer.fn
local hit
job.timer.fn=function()
    tick()
    if nowTime+.00001>=job.startTime+2 and not hit then hit=assert(wall.strike(u,w)) end
end
step(2.4)
assert(hit.lethal and w.hp==0 and not wall.valid(w) and not wall.action() and wall.wood()==1)
tick()
assert(w.hp==0 and wall.wood()==1 and #wall.ledger()==6)
print('PASS D4 actual damage, same-tick death wins, no resurrection')

w=setup('wall')
w.hp=100
q=right(w)
w.owner=enemyObj
ok,why=wall.confirm(q)
assert(not ok and why=='无操作权限' and not w.job and wall.wood()==1)
w.owner=playerObj
q=right(w)
w.hp=144
ok,why=wall.confirm(q)
assert(not ok and why=='已满血' and not w.job and wall.wood()==1)
w.hp=100
gesture('RIGHT',p,w.unit,true)
assert(not wall.quote())
local slot=button('维修')
q=wall.quote()
slot._events['fast:左键-按下']()
assert(q and wall.quote()==q and not w.job and wall.wood()==1)
step(.12) -- let the HUD input guard expire before the next world click
gesture('LEFT',makePt(-260,125))
assert(not wall.quote() and not wall.confirm(q) and wall.wood()==1)
start(w)
step(.2)
assert(w.job.startTime)
y3.ground.get_collision=function() return 1 end
step(.1)
y3.ground.get_collision=collision
assert(not w.job and w.hp==100 and wall.wood()==1)
print('PASS D4 permission and HP recheck, swallowed input, double tap, retarget and invalid stand')

-- 适配器将所有点投到同一屏幕位置，两个建筑的数字仍须分开。
local a=setup('wall')
local second=makePt(225,475)
assert(wall.begin(playerObj,h,'wall') and wall.place(second))
step(4)
local b=assert(wall.at(second))
a.hp,b.hp=90,72
wall.select(nil)
step(.1)
local function visible(value)
    for _,node in pairs(uiPool) do
        if node._vis and node._text==value and node._intercept==false then return node end
    end
end
local one,two=assert(visible('90/144')),assert(visible('72/144'))
assert(math.abs(one._y-two._y)>=31,'overlapping health values')
resetHook()
step(.1)
assert(not one._vis and not two._vis,'stale bars after reset')
print('PASS unselected damaged structures, separate labels, repair, destruction and reset')
