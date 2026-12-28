package.path='src/?.lua;'..package.path
local clock,ai,grid=require 'attack_clock',require 'wildlife',require 'footprint'
local function pt(x,y)
    return {x=x,y=y,get_x=function(p)return p.x end,get_y=function(p)return p.y end,
        get_angle_with=function() return 15 end}
end
local changes={}
y3={point={create=pt},helper={tonumber=tonumber},ground={set_collision=function(p,on)
    changes[#changes+1]=on
end}}
package.loaded.builder_visual={stop=function()end}
local noop=function() end
local u={handle={api_get_unit_attack_interval=function()return 1 end},
    pos=pt(0,0),is_alive=function()return true end,is_exist=function()return true end,
    get_point=function(self)return self.pos end,get_id=function()return 4 end,
    stop=function(self)self.dest=nil end,is_moving=function(self)return self.dest~=nil end,
    move_to_pos=function(self,p)self.dest=p end,add_state=noop,remove_state=noop,
    set_facing=noop,play_animation=noop,stop_animation=noop}
local target=pt(80,0)
local a=clock.start(u,target,target,0)
assert(a.phase=='WINDUP' and not clock.impact(u,target,.33))
clock.cancel(u)
assert(a.phase=='CANCELLED' and not clock.impact(u,target,.34) and not clock.start(u,target,target,.99))
a=clock.start(u,target,target,1)
assert(clock.impact(u,target,1.34)==a and a.phase=='IMPACT')
assert(not clock.impact(u,target,1.34) and clock.update(u,1.4).phase=='RECOVERY')
assert(not clock.update(u,1.59).locked)
a=clock.start(u,target,target,2)
assert(clock.impact(u,target,2.7)==a and not clock.impact(u,target,2.71))
local k={ai='IDLE'}
package.loaded.tide={attack=function(_,t) k.untilTime=t+.58;return .34 end}
k.clips={attack='attack'}
assert(ai.enter(u,k,'CHASE') and ai.chase(u,k,target,3))
target.x=230
assert(u.dest.x==80 and not ai.chase(u,k,target,3.05))
assert(ai.chase(u,k,target,3.12) and u.dest.x==230)
a=clock.start(u,target,target,3.2,k)
assert(not u.dest and k.ai=='ATTACK_WINDUP' and not ai.chase(u,k,target,3.4))
assert(not clock.impact(u,pt(230,0),3.54) and k.ai=='ATTACK_RECOVERY')
assert(not ai.enter(u,k,'CHASE'))
clock.update(u,3.8)
assert(ai.enter(u,k,'RETURN_HOME'))
local home={x=-400,y=0,kind=k,u=u}
assert(ai.returning(home,4) and u.dest.x==-400)
u.pos=pt(-410,0)
assert(ai.returning(home,5) and k.ai=='IDLE' and not u.dest)
local minerals,building={},{}
local p=pt(-25,25)
grid.register(minerals,p)
grid.register(minerals,p)
grid.register(building,p)
grid.remove(minerals)
assert(grid.occupied(p) and #changes==1 and changes[1])
grid.remove(building)
assert(not grid.occupied(p) and #changes==2 and not changes[2])
print('PASS cancel, cooldown, single impact, skipped frame, independent sensing, return home, shared cells')
