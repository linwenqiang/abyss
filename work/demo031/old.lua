script_path=assert(arg[1])..'/?.lua'
local width,height=tonumber(arg[2]) or 1920,tonumber(arg[3]) or 1080
local function noop() end
local function point(x,y)
    return {get_x=function()return x end,get_y=function()return y end}
end
local p=point(0,0)
local hero={is_exist=function()return true end,get_point=function()return p end}
local now,tick,x,y,pressed,alt=0,nil,.5,.5,false,false
local owner={get_id=function()return 1 end,is_key_pressed=function(self,k)
    return k=='F1' and pressed or k=='LALT' and alt
end}
local callbacks={}
local edge,q,dist,sec
local logs={}
log={info=function(s)logs[#logs+1]=s end}
GameAPI={get_local_player_camera_focus=function()return q end,
    get_local_role_ui_x_per=function()return x end,get_local_role_ui_y_per=function()return y end}
local nodes={}
local function child()
    local n=setmetatable({events={},create_child=child},{__index=function(_,k)
        if k:match('^set_') then return noop end
    end})
    nodes[#nodes+1]=n
    function n:set_pos(a,b)self.x=a;self.y=b end
    function n:set_text(t)self.text=t end
    function n:add_local_event(k,f)self.events[k]=f end
    return n
end
local function click(cx,cy,button)
    for _,n in ipairs(nodes)do
        if n.x==cx and n.y==cy then
            n.events[button or '左键-按下']()
            return
        end
    end
    error('missing button '..cx..','..cy)
end
y3={config={sync={mouse=true,key=true}},
    game={current_game_run_time=function()return now end,event=function(self,name,key,f) callbacks[name]=f or key end,
        world_pos_to_camera_pos=function(m)
            return width/2+(m:get_x()-q:get_x())*.5,height/2+(m:get_y()-q:get_y())*.5
        end},
    point={create=point,get_by_handle=function(v)return v end},sync={isSingleMode=function()return true end},
    area={create_rectangle_area=noop},timer={loop=function(dt,f)tick=f end},
    camera={set_moving_with_mouse=function(_,v)edge=v end,
        cancel_camera_follow_unit=noop,enable_camera_move=noop,limit_in_rectangle_area=noop,set_max_distance=noop,
        set_distance=function(_,v)dist=v end,
        get_attr_integer=function(k)return ({focus_distance=dist,min_focus_dist=1500,max_focus_dist=3150})[k] end,
        get_attr_real=function(k)return k=='pitch' and 60 or 90 end,
        linear_move_by_time=function(_,z,s,a)assert(a==0);q=z;sec=s end},
    ui={get_window_width=function()return width end,get_window_height=function()return height end,get_ui=child}}
local cam=require'camera02'
local store=require'camera_store'
local function step(frames)
    for _=1,frames do now=now+.032;tick() end
end
local function down()pressed=true;assert(cam.down());assert(not cam.down()) end
local function up()pressed=false;cam.up() end
local function pan(pos)
    callbacks['玩家-点击小地图'](nil,{player=owner,mini_map_touched_world_pos=point(pos,0)})
end
local function drag()
    callbacks['本地-鼠标-按下'](nil,{player=owner,pointing_world_pos=point(3,2)})
    callbacks['本地-鼠标-移动'](nil,{player=owner,pointing_world_pos=point(8,2)})
    callbacks['本地-鼠标-抬起'](nil,{player=owner})
end
cam.init(owner,function()return hero end)
cam.reset()
step(1)
cam.toggle()
click(396,336)
for _,xpos in ipairs({.990,1}) do
 pan(0)
 x=xpos
 step(10)
 print("slow: x",xpos,"focus moved",q:get_x())
end
print("stored sequence",store.load().seq)
