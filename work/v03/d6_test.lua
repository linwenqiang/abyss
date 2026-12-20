local state=AbyssV01Debug.state
local h,tree
local function reset()
    resetHook()
    step(.15)
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
    tree=grove.nodes[1]
    assert(state().stage=='prep' and wall.wood()==2 and tree.left==5)
end
local function waitFor(predicate,limit)
    local untilTime=nowTime+limit
    while not predicate() do
        assert(nowTime<untilTime,'timeout at '..nowTime..' stage '..state().stage)
        step(.05)
    end
end
local function build(kind,x,y)
    local p=makePt(x,y)
    assert(wall.begin(playerObj,h,kind))
    assert(wall.place(p))
    waitFor(function() return wall.at(p) end,10)
    return assert(wall.at(p))
end
reset()
local fence=build('wall',-525,125)
h:set_point(makePt(-250,105))
assert(grove.begin(tree,nowTime))
assert(wall.busy(h) and not grove.isHarvesting())
-- 模拟引擎卡住，不推进移动。超时应撤销中转点与原生移动。
grove.step(nowTime)
grove.step(nowTime+4.1)
assert(not grove.isGathering() and not wall.busy(h) and not h:is_moving(),'harvest timeout leaked route')
assert(grove.begin(tree,nowTime))
waitFor(grove.isHarvesting,6)
assert(wall.canGather(h:get_point(),tree.p) and not wall.busy(h))
step(1.8)
h:set_point(makePt(-525,125))
step(.3)
assert(not grove.isGathering() and tree.left==5 and wall.wood()==1)
h:set_point(makePt(-250,105))
assert(grove.begin(tree,nowTime))
gesture('LEFT',makePt(-525,125))
AbyssV01Debug.command('DEMOLISH')
AbyssV01Debug.command('CONFIRM')
assert(not grove.isGathering() and fence.job)
waitFor(function() return not wall.valid(fence) end,5)
assert(wall.wood()==2 and wall.lineClear(h:get_point(),tree.p))
print('PASS D6 blocked harvest, timeout, interrupted yield and demolition handoff')

local function enemiesNow()
    local list={}
    for _,u in pairs(units) do
        if u._owner==enemyObj and u._key==520020 and u:is_alive() then list[#list+1]=u end
    end
    return list
end
local function wave(i)
    waitFor(function() return state().stage=='fight' and state().wave==i end,13)
    local foes=enemiesNow()
    assert(#foes==i)
    return foes
end
local function job(w,action)
    assert(wall.select(w))
    assert(wall.request(action,playerObj,h))
    assert(wall.confirm(wall.quote()))
    waitFor(function() return not w.job end,7)
end
-- 测试类型只存在于此进程，复用正式墙的素材及配置。
reset()
B.barricade={}
for k,v in pairs(B.wall) do B.barricade[k]=v end
B.barricade.name,B.barricade.max='测试路障',1
local test=build('barricade',225,125)
assert(not findUiText('测试路障') and wall.resolve(test.unit)==test)
assert(not wall.canBuild('barricade') and not wall.lineClear(makePt(0,125),makePt(450,125)))
local foe=wave(1)[1]
step(1.05)
foe:set_point(makePt(435,125))
assert(wall.strike(foe,test).actual==18 and test.hp==126)
job(test,'维修')
assert(test.hp==144 and wall.wood()==0)
job(test,'拆除')
assert(not test.unit:is_exist() and wall.wood()==1 and wall.count('barricade')==0)
local again=build('barricade',225,125)
assert(again.id~=test.id and not wall.resolve(test.unit))
reset()
assert(not again.unit:is_exist() and not wall.selection() and #wall.hits()==0)
assert(wall.lineClear(makePt(0,125),makePt(450,125)))
B.barricade=nil
print('PASS D6 test-only blocker, damage, repair, demolition, refund, rebuild and reset')
-- 两类建筑分别计数。余额充足时仍须拒绝第六墙、第三塔。
for _,case in ipairs({{'wall',5},{'tower',2}}) do
    reset()
    wall.setWood(12)
    local kind,limit=case[1],case[2]
    for i=1,limit do build(kind,-75+i*200,975) end
    local before=wall.wood()
    local ok,why=wall.begin(playerObj,h,kind)
    assert(not ok and why:find('已建满') and wall.wood()==before and wall.count(kind)==limit)
end
reset()
gesture('RIGHT',tree.p)
waitFor(function() return tree.empty end,14)
assert(wall.wood()==7 and tree.left==0)
-- 独立边界夹具，第一波清场时对齐零木采空的起点。
wave(1)[1]:set_hp(0)
wall.setWood(0)
assert(state().stage=='rest' and not grove.begin(tree,nowTime))
gesture('RIGHT',makePt(-300,105))
wave(2)
assert(h:get_point():get_x()>-350 and wall.harvestPoint(h:get_point(),tree.p))
step(tree.empty+14.95-nowTime)
assert(tree.left==0 and wall.wood()==0)
step(.2)
assert(tree.left==5 and not tree.empty)
gesture('RIGHT',tree.p)
waitFor(function() return wall.wood()==1 end,6)
AbyssV01Debug.command('S')
assert(tree.left==4)
build('wall',-275,475)
assert(wall.wood()==0)
print('PASS D6 wall/tower limits and empty stock across 10s rest, 15s regen, harvest and rebuild')

local function clearFixture(i)
    for _,u in ipairs(wave(i)) do u:set_hp(0) end
end
local function compare(relocate)
    reset()
    wall.setWood(4)
    build('wall',525,125)
    h:set_point(makePt(90,125))
    local tower=build('tower',325,125)
    clearFixture(1)
    clearFixture(2)
    local rest=nowTime
    tower.hp=54
    h:set_point(makePt(90,125))
    assert(state().stage=='rest' and wall.wood()==1)
    if relocate then
        job(tower,'拆除')
        assert(wall.wood()==2)
        tower=build('tower',475,325)
    else
        job(tower,'维修')
    end
    local elapsed=nowTime-rest
    assert(elapsed<10 and tower.hp==108 and wall.wood()==0 and state().stage=='rest')
    local targets=wave(3)
    local release=nowTime
    waitFor(function() return tower.ready>0 end,5)
    local first=nowTime-release
    local hit
    for _,u in ipairs(targets) do if u:get_hp()<162 then assert(not hit);hit=u end end
    assert(hit and hit:get_hp()==147)
    print(('D6 fixture tower=(%d,%d) work=%.2f wood=0 shot=%.2f hit=(%.1f,%.1f)'):format(
        tower.x,tower.y,elapsed,first,hit._x,hit._y))
    return first
end
local old=compare(false)
local new=compare(true)
assert(new<.1 and old>=1)
print('PASS D6 same rest fixture, earlier interception after relocation')
-- 第三波末敌与英雄同帧死亡，英雄死亡优先。
local last=enemiesNow()
for _,u in ipairs(last) do u:set_hp(0) end
h:set_hp(0)
step(.2)
assert(state().stage=='lose')

-- 离线补齐旧适配器缺少的单位普攻。只对已经收到攻击指令、
-- 中心距不超过模拟攻击范围的单位派发事件，无减伤，间隔取实测值。
local function melee(u)
    local v=u._target
    if not v or not v:is_alive() or not u:is_alive() then return end
    local dx,dy=v._x-u._x,v._y-u._y
    local distance=math.sqrt(dx*dx+dy*dy)
    local range=u:get_attr('攻击范围')
    if distance>range+.001 then
        -- 绕行交由生产路网，只模拟原生攻击指令最后一段的直线追击。
        local stride=math.min(distance-range,u:get_attr('移动速度')*.05)
        local p=makePt(u._x+dx*stride/distance,u._y+dy*stride/distance)
        if wall.lineClear(u:get_point(),v:get_point()) and wall.canMove(u,p) then u:set_point(p) end
        return
    end
    if nowTime<(u.nextHit or 0) then return end
    u.nextHit=nowTime+u.handle:api_get_unit_attack_interval()
    local d={source_unit=u,target_unit=v,ability=u:get_common_attack(),is_normal_hit=true,
        damage=u:get_attr('物理攻击'),damage_instance={}}
    function d.damage_instance:set_damage(value) d.damage=value end
    fireEvent('单位-受到伤害前',d)
    fireEvent('单位-受到伤害时',d)
    v:set_hp(v:get_hp()-d.damage)
    fireEvent('单位-受到伤害后',d)
end
reset()
y3.timer.loop(.05,function()
    if state().stage~='fight' then return end
    for _,u in ipairs(enemiesNow()) do melee(u) end
    melee(h)
end)
local first=build('tower',375,125)
assert(wall.wood()==0)
gesture('RIGHT',makePt(-260,105))
wave(1)
waitFor(function() return state().stage=='rest' end,15)
assert(wall.valid(first) and first.hp<108 and h:is_alive())
print('D6 simulated wave',1,state().stage,h:get_hp(),first.hp)
wave(2)
waitFor(function() return not wall.valid(first) end,12)
assert(wall.wood()==0 and wall.count('tower')==0 and #wall.hits()==6)
gesture('RIGHT',tree.p)
waitFor(function() return wall.wood()==2 end,8)
AbyssV01Debug.command('S')
assert(tree.left==3)
local replacement=build('tower',-525,425)
assert(replacement.id~=first.id and wall.wood()==0)
for i=2,3 do
    if i==3 then
        gesture('RIGHT',tree.p)
        waitFor(function() return wall.wood()==2 end,8)
        AbyssV01Debug.command('S')
        build('tower',-525,-175)
        gesture('RIGHT',makePt(-875,105))
        wave(i)
    end
    waitFor(function()
        if state().stage~='fight' then return true end
        if not h._target or not h._target:is_alive() then
            for _,u in ipairs(enemiesNow()) do
                if (h._x-u._x)^2+(h._y-u._y)^2<=250^2 then
                    AbyssV01Debug.command('SPACE')
                    break
                end
            end
        end
    end,35)
    print('D6 simulated wave',i,state().stage,h:get_hp(),wall.count('tower'))
    assert(not state().godMode and not state().spawnPaused and h:is_alive())
end
assert(state().stage=='win')
reset()
assert(not wall.valid(replacement) and not grove.isGathering() and not wall.busy(h))
print('PASS D6 simulated three waves: tower lost, gathered, rebuilt, won and reset')
