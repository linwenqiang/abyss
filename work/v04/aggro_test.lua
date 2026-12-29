-- Run the shipping hunt and invalidation paths with a native command recorder.
package.path='src/?.lua;'..package.path
local function point(x,y)
    return {get_angle_with=function() return 0 end,get_x=function() return x end,get_y=function() return y end}
end
local t=3
y3={point={create=point},game={current_game_run_time=function() return t end},helper={tonumber=tonumber}}
log={info=function() end}
local function yes() return true end
local function noop() end
local k
package.loaded.tide={get=function() return k end,releaseFacing=noop,charging=function() return false end,
    attack=function() k.untilTime=t+.6;return .4 end}
package.loaded.combat_debug={monster={}}
for _,name in ipairs{'meme','tower_ring','combat_fx','tower','depth','structure_health'} do package.loaded[name]={} end
local wall,clock=require 'wall',require 'attack_clock'
local locks=0
local u={is_exist=yes,is_alive=yes,is_enemy=yes,get_id=function() return 1 end,
    handle={api_get_unit_attack_interval=function() return 2 end},
    add_state=function() locks=locks+1 end,remove_state=function() locks=locks-1 end,
    get_point=function(self) return self.pos end,is_moving=function(self) return self.dest~=nil end,
    stop=function(self) self.dest=nil end,move_to_pos=function(self,p) self.dest=p end,
    set_facing=noop,stop_animation=noop}
function u:get_collision_radius() return 145 end
function u:get_attr() return 110 end
local hero={get_collision_radius=function() return 65 end,is_exist=yes,is_alive=yes,get_point=function() return point(2000,0) end}
local w={id=42}
wall.configure({u},{})
wall.arrive(u,0)
for _,phase in ipairs{'WINDUP','IMPACT','RECOVERY'} do
    k={radius=145,invasion=true,ai='CHASE',clips={attack='attack'},home={alert=false}}
    u.pos=point(-1800,0)
    local a=assert(clock.start(u,w,u.pos,t,k,w))
    if phase~='WINDUP' then t=t+.45;assert(clock.impact(u,w,t)) end
    if phase=='RECOVERY' then t=t+.05;clock.update(u,t) end
    assert(a.phase==phase and locks==2)
    wall.invalidateTarget({id=43})
    assert(a.locked)
    wall.invalidateTarget(w)
    wall.invalidateTarget(w)
    assert(not a.victim and not a.locked and locks==0 and not k.planted and not k.plantedTarget and a.ready>t)
    wall.hunt(u,hero)
    assert(u.dest:get_x()==-260)
    u.pos=point(-260,105)
    t=t+.5
    wall.hunt(u,hero)
    assert(u.dest:get_x()==2000)
    u.pos=point(350,105)
    u:stop()
    wall.hunt(u,hero)
    assert(u.dest:get_x()==2000 and k.ai=='CHASE')
    u.pos=point(1525,0)
    u:stop()
    wall.hunt(u,hero)
    assert(u.dest and u.dest:get_x()==2000 and k.marching=='hero','475cm must continue to native attack range')
    t=t+3
end
print('PASS 9802 windup, impact, recovery, unrelated removal, repeated invalidation, remote bait, camp exit and stopped native command')
