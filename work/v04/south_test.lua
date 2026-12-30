-- Drive the production camera tick and the real alpha-tested bottom frame.
package.path='src/?.lua;'..package.path
local settings=require('camera_store').default()
local geometry=require 'battle_layout'
local function noop() end
local panel={build=noop,blocked=function() return false end,cancel=noop}
package.loaded.camera_panel=panel
package.loaded.camera_debug=noop
package.loaded.camera_store={load=function() return settings end}
package.loaded.tune={}
local clock,mx,my,down,tick=0,.5,.5,false
local w,h=2560,1440
local function point(x,y)
    return {get_x=function() return x end,get_y=function() return y end}
end
local q=point(0,0)
GameAPI={get_local_player_camera_focus=function() return q end,
    get_local_role_ui_x_per=function() return mx end,get_local_role_ui_y_per=function() return my end}
local player={is_key_pressed=function(_,k) return down and k=='DOWNARROW' end}
y3={point={create=point,get_by_handle=function(p) return p end},area={create_rectangle_area=noop},
    sync={isSingleMode=function() return true end},ui={get_window_width=function() return w end,get_window_height=function() return h end},
    camera=setmetatable({linear_move_by_time=function(_,p) q=p end},{__index=function() return noop end}),
    game={event=noop,current_game_run_time=function() return clock end,
          world_pos_to_camera_pos=function(p) return p:get_x(),-p:get_y() end},
    timer={loop=function(_,fn) tick=fn end}}
local eye,lenses=nil,0
function y3.camera.create_camera(_,distance,_,yaw,pitch,fov)
    assert(distance==2250 and yaw==360 and pitch==81)
    assert(math.abs(distance*math.tan(math.rad(fov/2))-5500*math.tan(math.rad(17.5)))<.01)
    local half=math.tan(math.rad(fov/2))
    local corner=distance*math.sqrt(1+half^2*(1+(16/9)^2))/(1-half/math.tan(math.rad(pitch)))
    assert(corner<4800)
    lenses=lenses+1
    return {apply=noop}
end
function y3.camera.set_distance(_,d) eye=d end
local camera=require 'camera02'
local function hud() return geometry.hit(mx*1672,my*941,1672) or mx<.15 or mx>.8 end
camera.init(player,noop,hud)
local function step()
    clock=clock+1/60
    tick()
end
for _,fps in ipairs({30,60,120}) do
    for _,x in ipairs({.06,.50,.91}) do
        camera.reset()
        assert(eye==2250 and lenses==1)
        mx,my=.5,.5
        q=point(0,-850)
        step()
        mx,my=x,.008
        assert(hud(),'expected bottom HUD hit')
        assert(not camera.wheel(-1))
        for i=1,fps do
            local before=q:get_y()
            clock=clock+1/fps
            tick()
            assert(q:get_y()>before and math.abs(q:get_x())<.01)
        end
        assert(q:get_y()+850>1000)
        for i=1,5*fps do
            local before=q:get_y()
            clock=clock+1/fps
            tick()
            assert(q:get_y()>=before and q:get_y()<=5000)
        end
        assert(q:get_y()==5000)
        q=point(0,0)
        panel.captured=true
        local y=q:get_y()
        step()
        assert(q:get_y()==y)
        panel.captured=false
        settings.edge=0
        step()
        assert(q:get_y()==y)
        my=.05
        down=true
        step()
        assert(q:get_y()>y)
        down=false
        settings.edge=1
    end
end
w=3440
for i=1,20 do step() end
assert(eye==math.floor(2250*2560/w+.5))
w=2560
for i=1,20 do step() end
assert(eye==2250)
print('PASS continuous south over actual HUD, left/centre/right, 30/60/120 Hz, capture, wheel, edge disabled, down arrow')
