local state=AbyssV01Debug.state
local tide=require 'tide'
local function residents()
    local list={}
    for _,u in pairs(units) do
        if u:is_alive() and tide.get(u) then list[#list+1]=u end
    end
    return list
end
assert(state().stage=='fight' and state().wood==8 and state().alive==16)
local first=tide.boss.unit
local pos=first:get_point()
step(36)
assert(state().alive==16 and state().heroHp==320 and not state().event)
for _,u in ipairs(residents()) do assert(not tide.get(u).home.alert) end
local nodes=grove.nodes
local rich=nodes[#nodes]
rich.total=2
step(1.5)
assert(rich.group.alert and not tide.get(first).home.alert)
first:set_hp(0)
step(.4)
assert(state().stage=='win' and state().authority)
require('ecology').seed=72
AbyssV01Debug.command('INTERNAL_RESET')
step(.5)
assert(not first:is_exist() and #residents()==16 and state().heroHp==320)
assert(tide.boss.unit:get_point():get_x()~=pos:get_x() and nodes~=grove.nodes)
print('PASS ecology 36s idle, harvest alert, boss-only victory, clean restart')

step(6)
local hero=require('players').primary.hero
local pack=require('ecology').current.groups[2]
local a,b=pack.units[1],pack.units[2]
assert(a.kind.idlePhase~=b.kind.idlePhase and a.nextWalk~=b.nextWalk)
pack.alert=true
a.u:stop()
a.u:set_point(makePt(-160,105))
local wall=require 'wall'
wall.consumeMelee(a.u,hero,a.u:get_common_attack(),11)
assert(a.kind.planted and a.u._states['禁止移动'])
hero:set_point(makePt(-720,105))
step(.52)
assert(a.kind.planted and a.u:get_point():get_x()==-160 and state().heroHp==320)
step(.5)
assert(not a.kind.planted and not a.u._states['禁止移动'] and state().heroHp==320)
local before=state().map
assert(#before.points>30 and before.enemyCounts.boss==1)
hero:set_hp(0)
step(.4)
assert(state().stage=='lose' and state().map==before and #state().map.points>30)
print('PASS planted swing, miss, release, asynchronous idle and defeat map')
