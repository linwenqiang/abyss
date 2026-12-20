-- R2 离线独立样例。引擎减伤后只扣 10，攻击属性仍为 18。
local B=require 'buildings'
B.wall.maxHp,B.tower.maxHp=80,60
local p=makePt(225,125)
local h
local function setup()
    resetHook()
    step(.4)
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
end
local function build(kind,point)
    assert(wall.begin(playerObj,h,kind))
    assert(wall.place(point))
    step(3)
    return assert(wall.at(point))
end
local function release()
    while AbyssV01Debug.state().stage=='prep' do step(.05) end
    for _,u in pairs(units) do
        if u._owner==enemyObj and u._key==520020 and u:is_alive() then
            u:set_attr('攻击间隔',1)
            u.handle={api_get_unit_attack_interval=function() return 1 end}
            function u:damage(d)
                assert(d.damage==18 and d.type=='物理' and d.no_miss)
                d.target:set_hp(d.target:get_hp()-10)
                for i=1,2 do
                    fireEvent('单位-受到伤害后',{target_unit=d.target,source_unit=self,damage=18})
                end
            end
            return u
        end
    end
    error('no ordinary scorpion')
end
wall.hunt=function() end
for _,case in ipairs({{'wall',8},{'tower',6}}) do
    setup()
    local w=build(case[1],p)
    local u=release()
    u:set_point(makePt(450,125))
    assert(not wall.strike(u,w),'arrival protection')
    step(1)
    u:set_point(makePt(451,125))
    assert(not wall.strike(u,w),'151')
    local label
    local wood=wall.wood()
    for i=1,case[2] do
        if i>1 then step(1) end
        u:set_point(i==1 and makePt(450,125) or i==2 and makePt(449,125) or makePt(390,320))
        local hit=assert(wall.strike(u,w))
        assert(hit.seq==i and hit.source==u:get_id() and hit.target==w.id and hit.actual==10)
        assert(hit.before-hit.after==10 and hit.after==w.hp and hit.lethal==(i==case[2]))
        assert(not wall.strike(u,w) and #wall.hits()==i)
        if i==case[2]-1 then assert(w.hp==10) end
        if i==1 then
            step(.1)
            for _,node in pairs(uiPool) do
                if node._vis and node._text==('%d/%d'):format(w.hp,w.maxHp) then label=node end
            end
            assert(label and label._intercept==false,'missing unselected '..w.kind..' health')
            for _,part in ipairs(w.parts) do assert(part._states['禁止移动'],'mobile '..w.kind) end
            wall.select(w)
        end
    end
    assert(not wall.selection() and not T.circle() and not wall.valid(w))
    assert(wall.count(w.kind)==0 and wall.wood()==wood and w.hp==0)
    for _,part in ipairs(w.parts) do assert(not part:is_exist() and not wall.resolve(part)) end
    assert(wall.lineClear(makePt(-260,125),makePt(710,125)))
    local hp=u:get_hp()
    step(1.1)
    assert(not label._vis,"stale health after destruction")
    assert(hp==u:get_hp() and h:is_alive() and AbyssV01Debug.state().stage=='fight')
end
print('PASS D3 controlled damage')
local function order(w)
    wall.select(w)
    assert(wall.request('拆除',playerObj,h))
    assert(wall.confirm(wall.quote()))
    step(.3)
    assert(w.job.startTime)
    return w.job
end
setup()
assert(#wall.hits()==0)
local a=build('wall',p)
local b=build('wall',makePt(225,275))
local u=release()
u:set_point(makePt(425,200))
step(1.1)
assert(not wall.strike(u,a) and not wall.strike(u,b),'shared corner')
u:set_point(makePt(425,125))
order(a)
assert(wall.strike(u,a).after==70 and not wall.action() and wall.wood()==0)
u:set_point(makePt(425,275))
assert(not wall.strike(u,b),'swap reset cooldown')
step(1)
u:set_point(makePt(425,125))
a.hp=5
local job=order(a)
local original=job.timer.fn
local hit
job.timer.fn=function()
    original()
    if nowTime+.00001>=job.startTime+2 and not hit then
        hit=assert(wall.strike(u,a),'demolition committed before same-tick damage')
    end
end
step(2)
assert(hit.lethal and hit.actual==5 and wall.wood()==0 and not wall.action())
assert(wall.valid(b) and not wall.lineClear(makePt(0,275),makePt(700,275)))
assert(wall.lineClear(makePt(0,125),makePt(700,125)))
for _,e in ipairs(wall.ledger()) do assert(e.reason~='回收') end
print('PASS D3 same-tick priority and adjacent blocker')
setup()
local tower=build('tower',p)
u=release()
u:set_point(makePt(425,125))
step(1.1)
tower.hp,tower.ready=10,nowTime
u:set_hp(15)
wall.defend(nowTime,true,{{source=u,target=tower},{source=u,target=tower}})
assert(not u:is_alive() and tower.hp==0 and not tower.mast:is_exist() and #wall.hits()==1,'mutual lethal')
step(.1)
assert(AbyssV01Debug.state().stage=='rest' and wall.count('tower')==0)
print('PASS D3 mutual lethal')
setup()
local old=build('tower',p)
u=release()
u:set_point(makePt(425,125))
step(1.1)
local function launch()
    fireEvent('施法-出手',{unit=u,ability_target_unit=h,ability=u:get_common_attack()})
end
local function native(target)
    local d={source_unit=u,target_unit=target,damage=18,is_normal_hit=true,ability=u:get_common_attack()}
    d.damage_instance={set_damage=function(_,n) d.damage=n end}
    fireEvent('单位-受到伤害时',d)
    return d.damage
end
assert(native(old.bow)==0 and native(old.mast)==0)
local attack=u.damage
u.damage=function() end
local work=order(old)
assert(wall.strike(u,old).actual==0 and old.job==work)
wall.cancel()
u.damage=attack
step(1)
h:set_point(makePt(500,125))
launch()
h:set_point(makePt(-260,125))
assert(native(h)==0 and not wall.strike(u,old),'intervening blocker refunded a swing')
h:set_point(makePt(500,125))
assert(native(h)==0,'late duplicate reused a blocked swing')
step(1)
launch()
assert(not wall.strike(u,old),'swing not reserved until impact')
step(.3)
assert(native(h)==18 and native(h)==0 and not wall.strike(u,old),'native to building')
step(.7)
assert(wall.strike(u,old),'cooldown incorrectly started at impact')
step(1)
old.hp=5
h:set_point(makePt(-260,125))
local dest=makePt(710,125)
assert(wall.move(h,dest) and wall.busy(h))
assert(wall.strike(u,old).lethal and not wall.busy(h))
assert(h._moving and h._dest.x==710,'in-flight route did not reopen')
h:set_point(makePt(500,125))
launch()
assert(native(h)==0,'building to native')
h:stop()
h:set_point(makePt(-260,125))
wall.addWood(2)
local fresh=build('tower',p)
assert(fresh.id~=old.id and not wall.strike(u,old) and fresh.hp==60)
assert(wall.strike(u,fresh).after==50)
local stale=u
setup()
local replacement=build('tower',p)
u=release()
step(1.1)
assert(not wall.strike(stale,replacement) and not wall.strike(u,fresh) and #wall.hits()==0)
h:set_hp(0)
assert(AbyssV01Debug.state().stage=='lose' and not wall.strike(u,replacement))
print('PASS D3 zero, shared cooldown, reroute, rebuild, reset and hero loss')
for _,mutual in ipairs({true,false}) do
    setup()
    local command=AbyssV01Debug.command
    for i=1,2 do
        command('INTERNAL_NEXT_WAVE')
        command('INTERNAL_CLEAR_ENEMIES')
    end
    command('INTERNAL_NEXT_WAVE')
    assert(AbyssV01Debug.state().wave==3)
    for _,foe in pairs(units) do
        if foe:is_alive() and foe:is_enemy(h) and foe._key==520020 then foe:set_hp(0) end
    end
    if mutual then h:set_hp(0) end
    step(.15)
    assert(AbyssV01Debug.state().stage==(mutual and 'lose' or 'win'),'last scorpion death callback won too early')
end
print('PASS D3 hero death outranks final kill')
-- 原生已出手；同一攻击周期内完工墙改变了命中线。攻击者在墙外仍可近战。
setup()
u=release()
step(1.1)
assert(wall.begin(playerObj,h,'wall') and wall.place(p))
step(1.95)
assert(wall.isWorking() and not wall.at(p))
u:set_point(makePt(h._x-75,h._y))
launch()
u:set_point(makePt(425,125))
step(.45)
local newWall=assert(wall.at(p))
assert(wall.canStrike(u:get_point(),newWall) and not wall.lineClear(u:get_point(),h:get_point()))
assert(native(h)==0 and not wall.strike(u,newWall))
step(.55)
assert(wall.strike(u,newWall).after==70)
print('PASS D3 new wall blocks native hit without refunding cooldown')
-- Y3 520020 简易普攻仅派伤害事件，没有施法事件。
setup()
local blocker=build('wall',p)
u=release()
u:set_point(makePt(425,125))
step(1.1)
h:set_point(makePt(500,125))
assert(native(h)==18 and native(h)==0,'native simple attack')
step(1)
h:set_point(makePt(-260,125))
assert(native(h)==0 and not wall.strike(u,blocker),'simple attack refunded on block')
step(1)
h:set_point(makePt(500,125))
fireEvent('单位-受到伤害前',{source_unit=u,target_unit=h,ability=u:get_common_attack(),is_normal_hit=true})
assert(not wall.strike(u,blocker))
assert(native(h)==18 and native(h)==0)
print('PASS D3 native simple attack with and without pre-damage event')
