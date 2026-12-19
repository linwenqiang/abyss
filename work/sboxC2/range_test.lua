-- Lua 5.4，从 work/sboxC1 运行。模拟相机投影和计时器，检查选中对象与范围圈寿命。
package.path=(arg[1] or 'src')..'/?.lua;'..package.path
local function noop() end
local function yes() return true end
local function point(x,y)
    return {get_x=function() return x end,get_y=function() return y end,
        get_angle_with=function(_,q) return math.deg(math.atan(q:get_y()-y,q:get_x()-x)) end}
end
local widgets,timers={},{}
local offset,calls,t=0,0,0
local function widget()
    local n=setmetatable({visible=true},{__index=function() return noop end})
    function n:set_text(v) self.text=v end
    function n:set_intercepts_operations(v) self.click=v end
    function n:set_visible(v) self.visible=v end
    function n:set_pos(x,y) self.x,self.y=x,y end
    widgets[#widgets+1]=n
    return n
end
local function dots(w)
    local count=0
    for _,n in ipairs(widgets) do
        assert(n.click==false)
        if n.text=='●' and n.visible then
            count=count+1
            assert(w)
            local dx,dy=(n.x-960-offset)*2-w.x,(n.y-540)*2-w.y
            assert(math.abs(dx*dx+dy*dy-w.spec.radius^2)<.01)
        end
    end
    return count
end
local function unit(_,_,p)
    local handle={shown=true}
    function handle:api_set_unit_is_mini_map_show(v) self.shown=v end
    return setmetatable({handle=handle,get_point=function() return p end,is_exist=yes,is_alive=yes},
        {__index=function() return noop end})
end
log={info=noop}
y3={point={create=point},unit={create_unit=unit},
    game={set_object_color=noop,current_game_run_time=function() return t end,
        world_pos_to_camera_pos=function(p)
            calls=calls+1
            return 960+offset+p:get_x()/2,540+p:get_y()/2
        end},
    ground={get_collision=function() return 0 end,set_collision=noop},
    ui={get_window_width=function() return 1920 end,get_window_height=function() return 1080 end,
        get_ui=function() return {create_child=widget} end},
    timer={loop=function(_,fn,name)
        timers[name]=fn
        return {remove=function() timers[name]=nil end}
    end}}
local wall=require 'wall'
local B=require 'buildings'
local p=point(25,25)
local player={get_mouse_pos=function() return p end}
local hero=unit(nil,nil,point(-700,50))
local starts,stops,playing,facing=0,0,false,nil
function hero:set_facing(angle,duration)
    assert(duration==0)
    facing=angle
end
function hero:play_animation(name,speed,a,b,loop,back)
    assert(facing and not playing and name=='attack1' and speed>0 and loop and back)
    starts,playing=starts+1,true
end
function hero:stop_animation(name)
    assert(playing and name=='attack1')
    stops,playing,facing=stops+1,false,nil
end
assert(not wall.inspect(nil) and not wall.details(nil).valid)
B.instant=true
for _,kind in ipairs({'tower','burst','core','trap','station','wall'}) do
    wall.sources({point(25,300)})
    assert(wall.begin(player,hero,kind))
    local pose=B.pose(kind,25,25)
    assert((dots(pose)>0)==(kind~='wall'))
    assert(wall.place(p))
    local w=assert(wall.inspect(p))
    assert(not w.ghost.unit.handle.shown)
    assert(wall.details(w).working and dots()==0)
    wall.highlight(w)
    timers['Abyss wall site']()
    assert(wall.inspect(p)==w and wall.details(w).valid and not wall.details(w).working)
    assert(w.unit.handle.shown and starts==0)
    if kind~='wall' then
        assert(dots(w)>=24)
        calls=0
        timers['Abyss selected range']()
        assert(calls==4)
        offset=offset+10
        w.spec.radius=900
        timers['Abyss selected range']()
        assert(dots(w)>24)
    end
    wall.reset()
    assert(not wall.details(w).valid and not next(timers) and dots()==0)
end
B.instant=false
assert(wall.begin(player,hero,'trap') and wall.place(p))
local second=point(300,300)
assert(wall.enqueue(second))
local first,w=wall.inspect(p),wall.inspect(second)
assert(wall.details(w).working and not wall.details(w).progress)
hero.get_point=function() return first.stand end
timers['Abyss wall site']()
t=1
timers['Abyss wall site']()
assert(math.abs(wall.details(first).progress-.5)<.001)
assert(starts==1 and playing and facing==first.stand:get_angle_with(first.center))
wall.highlight(w)
assert(dots(w)>0)
wall.cancel()
assert(not next(timers) and dots()==0 and wall.wood()==B.initialWood)
assert(stops==1 and not playing)
local home=point(-700,50)
local function at(pos) hero.get_point=function() return pos end end
local function tick(dt) t=t+dt;timers['Abyss wall site']() end
at(home)
assert(wall.begin(player,hero,'trap') and wall.place(p) and wall.enqueue(second))
first,w=wall.inspect(p),wall.inspect(second)
assert(first.paid==1 and first.duration==2)
at(first.stand);tick(.05);tick(2)
assert(not playing and stops==2 and wall.count('trap')==1 and wall.queueCount()==1)
at(w.stand);tick(.05)
assert(playing and starts==3 and facing==w.stand:get_angle_with(w.center))
at(home);tick(.05)
assert(not playing and stops==3 and wall.queueCount()==0 and wall.wood()==B.initialWood-1)
wall.reset()
print('PASS ranges, camera, queue, selection, completion, refund, reset, minimap, facing, interruption')

