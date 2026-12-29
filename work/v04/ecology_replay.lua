local state=AbyssV01Debug.state
local tide=require 'tide'
local function residents()
    local list={}
    for _,u in pairs(units) do
        if u:is_alive() and tide.get(u) then list[#list+1]=u end
    end
    return list
end
local world=require('ecology').current
assert(state().stage=='fight' and state().wood==8 and state().alive==15 and not tide.boss)
local first=world.groups[2].units[1].u
local pos=first:get_point()
step(36)
assert(state().alive==15 and state().heroHp==320 and not state().event)
for _,u in ipairs(residents()) do assert(not tide.get(u).home.alert) end
local nodes=grove.nodes
local rich=nodes[#nodes]
rich.total=2
step(1.5)
assert(rich.group.alert and not tide.get(first).home.alert)
local s=world.tide
for i=1,3 do
    s.next=0
    step(.5)
    assert(s.core and #s.keys==2 and state().event)
    if i==1 then
        s.g.units[1].u:set_hp(0)
        step(.4)
        assert(#s.keys==1)
        s.core:set_hp(0)
    else
        s.due=0
        step(.5)
        assert(s.boss and not s.core and tide.boss and #residents()>15)
        s.boss:set_hp(0)
    end
    step(.5)
    assert(s.done==i and state().stage==(i==3 and 'win' or 'fight'))
end
assert(state().authority and require('research').ore==44)
assert(not state().event and world.closed)
require('ecology').seed=72
AbyssV01Debug.command('INTERNAL_RESET')
step(.5)
assert(not first:is_exist() and #residents()==15 and state().heroHp==320)
assert(require('research').ore==0 and nodes~=grove.nodes)
print('PASS ecology idle, harvest alert, denied, hatch, three rounds, clean restart')
step(6)
local hero=require('players').primary.hero
local pack=require('ecology').current.groups[2]
local a,b=pack.units[1],pack.units[2]
assert(a.kind.idlePhase~=b.kind.idlePhase and a.nextWalk~=b.nextWalk)
pack.alert=true
a.u:stop()
a.u:set_point(makePt(-160,105))
local wall=require 'wall'
wall.engage(a.u,hero)
assert(a.kind.planted and a.u._states['禁止移动'])
hero:set_point(makePt(-720,105))
step(.52)
assert(a.kind.planted and a.u:get_point():get_x()==-160 and state().heroHp==320)
step(.5)
assert(not a.kind.planted and not a.u._states['禁止移动'] and state().heroHp==320)
require('ecology').current.tide.next=0
step(.4)
assert(state().event)
local before=state().map
assert(#before.points>30 and before.enemyCounts.boss==0)
hero:set_hp(0)
step(.4)
assert(state().stage=='lose' and not state().event and state().map==before and #state().map.points>30)
print('PASS planted swing, miss, release, asynchronous idle and defeat map')
