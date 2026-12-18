-- Run with Lua 5.4 from the thread root. Use real Y3 wrappers and a mock engine.
local lib = 'work/hunt/Duel/maps/EntryMap/script/y3/object/'
local classes, timers, errors = {}, {}, {}
function Class(name) classes[name] = {} return classes[name] end
function New(name)
    return function(...)
        local obj = setmetatable({}, {__index = classes[name]})
        obj:__init(...)
        return obj
    end
end
function Delete(obj)
    assert(not obj.deleted)
    obj.deleted = true
    obj:__del()
end
function IsValid(obj) return not obj.deleted end
local function noop() end
log = {error = function(err) errors[#errors+1] = err end}
y3 = {
    py_converter = {register_type_alias=noop, register_py_to_lua=noop, register_lua_to_py=noop},
    helper = {tonumber = tonumber},
    util = {counter=function() local i=0 return function() i=i+1 return i end end},
    sync = {isSingleMode=function() return true end},
    game = {world_pos_to_camera_pos = function(p)
        return 960 + 0.9*p:get_x(), 540 - 0.72*p:get_y() - 0.54*p:get_z()
    end}
}
function Fix32Vec3(x,z,y)
    return {x=x,y=y,z=z,get_angle_with=function(_,p) return math.deg(math.atan(p.x-x,p.y-y)) end}
end
GameAPI = {
    create_sfx_on_point = function(id,point,angle,s,h,t,now)
        assert(id == 101492 and h>0 and now and t>.45)
        return {point=point, scale=s, frames=0}
    end,
    set_sfx_scale = function(obj,x,y,z)
        assert(not obj.removed and x>0 and x<obj.scale and x==y and y==z)
        obj.frames, obj.scale = obj.frames+1, x
    end,
    delete_sfx = function(obj) assert(not obj.removed) obj.removed = true end
}
Blackbox = {
    add_timer_by_time = function(dt,n,immediate,callback)
        assert(dt*n>=.4 and not immediate)
        local t = {callback=callback,n=n}
        timers[#timers+1]=t
        return t
    end,
    delete_timer = function(t) assert(not t.removed) t.removed=true end
}
y3.point = dofile(lib .. 'scene_object/point.lua')
y3.particle = dofile(lib .. 'runtime_object/particle.lua')
y3.timer = dofile(lib .. 'runtime_object/timer.lua')
package.path = 'work/demo01/target/?.lua;' .. package.path
local pointer = require 'pointer'
local center = y3.point.create(260,-105,0)
local yaw, scale = 210, 1.2
local beast = {
    get_id=function() return 7 end, is_exist=function() return true end,
    is_alive=function() return true end, get_point=function() return center end,
    get_facing=function() return yaw end, get_scale=function() return scale end,
}
local player = {}
local checked = 0
local function check(front, side, raise, expected)
    local a = math.rad(yaw)
    local x = center.x + scale*(front*math.sin(a)+side*math.cos(a))
    local y = center.y + scale*(front*math.cos(a)-side*math.sin(a)+raise*0.75)
    local hit, detail = pointer.hit(beast,y3.point.create(x,y),player,scale)
    assert(hit==(expected~='ground') and detail==expected,
        ('yaw %d front %d side %d expected %s got %s'):format(yaw,front,side,expected,detail))
    checked = checked+1
end
for _, s in ipairs({1.02,1.2,1.4}) do
    scale = s
    for _, angle in ipairs({0,30,90,180,210,270,339}) do
        yaw = angle
        check(0,0,0,'body')
        check(190,0,72,'ground')
        check(-170,90,72,'ground')
        check(0,200,72,'ground')
        check(440,0,0,'ground')
        for _, sign in ipairs({1,-1}) do
            check(130,116*sign,72,'projected-claw')
            check(197,78*sign,72,'projected-claw')
            check(258,98*sign,72,'projected-claw')
            check(226,126*sign,72,'projected-claw')
            check(295,110*sign,72,'ground')
            check(130,204*sign,72,'ground')
        end
    end
end
assert(pointer.hit(beast,nil,player,scale,beast))
assert(not pointer.hit(beast,center,player,scale,{get_id=function() return 8 end}))
y3.game.world_pos_to_camera_pos = function() error('unavailable') end
check(140,120,0,'claw')
check(140,-120,0,'claw')
check(175,0,0,'ground')
local fx = assert(pointer.mark(center,player))
assert(fx.handle.point == center.handle)
timers[1].callback()
assert(fx.handle.frames==1)
local next_fx = assert(pointer.mark(center,player))
assert(timers[1].removed and fx.handle.removed)
timers[1].callback()
assert(not next_fx.handle.removed)
for i=1,timers[2].n do timers[2].callback() end
assert(next_fx.handle.frames==12 and next_fx.handle.removed and timers[2].removed)
local last = assert(pointer.mark(center,player))
pointer.clear()
pointer.clear()
assert(last.handle.removed and timers[3].removed)
GameAPI.create_sfx_on_point = function() error('missing particle') end
assert(not pointer.mark(center,player))
assert(#errors==0,table.concat(errors,'\n'))
print('pointer PASS: geometry='..checked..', native=2, scale frames=12, marker replacement/clear/expiry/error')
