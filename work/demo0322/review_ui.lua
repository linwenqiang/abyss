-- Offline Lua 5.4, cwd = candidate's maps/EntryMap/script, arg[1] = work/duel/review/probe.lua
-- Reuse the legacy mock API adapter and exercise the actual subscriptions in y3.
local localMode=arg[2]~='sync'
local main=arg[3] or 'main.lua'
if arg[4] then package.path=arg[4]..';'..package.path end
local f=assert(io.open(arg[1],"rb"))
local source=f:read('a')
f:close()
local mock=assert(source:match("^(.-)dofile%('main.lua'%)"))
local units,emit,errors,logs,fake,callbacks=assert(load(mock..'return units,emit,errors,logs,fake,callbacks'))()
local old=arg[7]=='old'
local inventory=dofile(arg[8])
script_path=arg[9]..'/?.lua'
local rawOpen=io.open
io.open=function(path,mode)
    assert(path==arg[9]..'/abyss_checklist_0322_1.txt' or path==arg[9]..'/abyss_checklist_0322_2.txt' or path==arg[9]..'/abyss_camera_1.json' or path==arg[9]..'/abyss_camera_2.json', 'Unexpected file '..path)
    return rawOpen(path,mode)
end
local now,seq,queue=0,0,{}
local function add(delay,fn,period,count)
    seq=seq+1
    local h={when=now+delay,fn=fn,period=period,tick=0,limit=count,id=seq}
    function h:remove() self.cancel=true end
    queue[#queue+1]=h
    return h
end
local function advance(dt)
    local target=now+dt
    while #queue>0 do
        table.sort(queue,function(a,b) return a.when<b.when or (a.when==b.when and a.id<b.id) end)
        if queue[1].when>target then break end
        local h=table.remove(queue,1)
        now=h.when
        if not h.cancel then
            h.tick=h.tick+1
            h.fn(h,h.tick)
            if h.period and not h.cancel and (not h.limit or h.tick<h.limit) then
                h.when=now+h.period
                queue[#queue+1]=h
            end
        end
    end
    now=target
end
y3.timer.wait=function(dt,fn)return add(dt,fn) end
y3.timer.loop=function(dt,fn)return add(dt,fn,dt) end
y3.timer.count_loop=function(dt,count,fn)return add(dt,fn,dt,count) end
y3.game.current_game_run_time=function()return now end
y3.sync={isSingleMode=function()return true end}
local edge,focus,rect,distance,looks=false,nil,nil,nil,0
local width,height=tonumber(arg[5]) or 1920,tonumber(arg[6]) or 1080
if localMode and not old then
    os.clock_banned=function()return now end
    y3.reload={getCurrentIncludeName=function() return 'main' end}
    y3.ctimer=require 'y3.util.client_timer'
    add(1/60,y3.ctimer.update_frame,1/60)
end
local function at(p,x,y) return p and p:get_x()==x and p:get_y()==y end
local mouseX,mouseY,held=.5,.5,{}
local function coordinate(value)
    if width==2560 and localMode and not old then
        return {float=function() return value end}
    end
    return value
end
function GameAPI.get_local_role_ui_x_per() return coordinate(mouseX) end
function GameAPI.get_local_role_ui_y_per() return coordinate(mouseY) end
if width==1366 and not localMode and not old then
    GameAPI.get_local_role_ui_x_per=nil
    GameAPI.get_local_role_ui_y_per=nil
end
require 'y3.object.runtime_object.damage_instance'
local adjustedDamage
Fix32=function(v) return v end
GameAPI.set_cur_damage=function(v) adjustedDamage=v end
local wx,wy=150,105
local player=y3.player
y3.player=function(id)
    local p=player(id)
    function p:get_mouse_pos() assert(y3.config.sync.mouse);return y3.point.create(wx,wy) end
    function p:get_mouse_ui_x_percent() assert(y3.config.sync.mouse);return mouseX end
    function p:get_mouse_ui_y_percent() assert(y3.config.sync.mouse);return mouseY end
    function p:is_key_pressed(k) assert(y3.config.sync.key);return held[y3.const.KeyboardKey[k] or y3.const.MouseKey[k] or k] or false end
    return p
end
if localMode and not old then
    local ctor=y3.player
    y3.player=setmetatable({get_local=function()return ctor(1)end},{__call=function(_,id)return ctor(id)end})
end
local cells={}
local function cell(p)
    local x,y=p:get_x(),p:get_y()
    assert(x%50==25 and y%50==25)
    return x..','..y
end
y3.ground={
    get_collision=function(p)
        local x,y=math.floor(p:get_x()/50)*50+25,math.floor(p:get_y()/50)*50+25
        return cells[x..','..y] or 0
    end,
    set_collision=function(p,on,land,air)
        assert(type(on)=='boolean' and land and air==false)
        cells[cell(p)]=on and 1 or nil
    end
}
local function countCells()
    local n=0
    for _,v in pairs(cells) do if v>0 then n=n+1 end end
    return n
end
local function living(k)
    local n,last=0,nil
    for _,u in ipairs(units) do if u.exist and (not k or u.key==k) then n=n+1;last=u end end
    return n,last
end
y3.area={create_rectangle_area=function(p,w,h) return {p=p,w=w,h=h} end}
GameAPI.force_enable_camera_sync=function()end
local camera=y3.camera
function camera.cancel_camera_follow_unit()end
function camera.enable_camera_move()end
function camera.limit_in_rectangle_area(_,r)rect=r end
function camera.set_moving_with_mouse(_,b)edge=b end
function camera.set_distance(_,d)distance=d end
function camera.look_at_point() error('unexpected camera rotation') end
local lastDuration=0
function camera.linear_move_by_time(_,point,dt,a) assert(dt>=0 and dt<=.6 and a==0);lastDuration=dt;focus=point; looks=looks+1 end
function camera.get_camera_center_raycast()assert(y3.config.sync.camera);return focus end
local mockDistance
function camera.get_attr_integer(k)
    local attrs={focus_distance=mockDistance or math.floor((distance or 2700)/100),min_focus_dist=9,max_focus_dist=42}
    return assert(attrs[k],k)
end
function camera.get_attr_real(k)return assert(({pitch=.977,yaw=6.283,roll=0,fov=.611})[k],k) end
GameAPI.get_camera_attr_integer=camera.get_attr_integer
GameAPI.get_camera_attr_real_num=camera.get_attr_real
if localMode then GameAPI.get_local_player_camera_focus=function()return focus end end
y3.point.get_by_handle=function(p)return p end
y3.game.world_pos_to_camera_pos=function(p)
    return width/2+(p:get_x()-focus:get_x())*.5,height/2+(p:get_y()-focus:get_y()+.75*p:get_z())*.5
end
y3.ui.get_window_width=function()return width end
y3.ui.get_window_height=function()return height end
if arg[10]=='windows' and arg[11]~='missing' then
    y3.ui.get_screen_width=function()return tonumber(arg[11]) end
    y3.ui.get_screen_height=function()return tonumber(arg[12]) end
end
local windows={}
function y3.ui.set_window_mode(p,mode)
    assert(p:get_id()==1 and (mode=='window_mode_full_screen' or mode=='full_screen'),mode)
    windows[#windows+1]=mode
end
local markers,buttons,ui={},{},{}
y3.particle={create=function(opt)
    local fx=fake{pos=opt.target}
    function fx:remove() assert(not self.gone) self.gone=true end
    markers[#markers+1]=fx
    return fx
end}
local children={}
local function makeNode(id)
    local obj=fake{id=id,events={}}
    function obj:add_local_event(name,fn)
        assert(y3.const.UIEventMap[name] and not self.events[name],name)
        self.events[name]=fn
    end
    function obj:add_fast_event(name,fn)
        assert(name=='左键-按下' and not buttons[id])
        buttons[id]=fn
    end
    function obj:set_text_alignment(x,y) self.align=x end
    function obj:set_image(id) self.image=id end
    function obj:set_anchor(x,y) self.ax=x;self.ay=y end
    function obj:set_z_order(z) self.z=z end
    function obj:set_image_color(r,g,b,a) self.alpha=a end
    function obj:set_font_size(s) self.font=s end
    function obj:set_progress_bar_value(n) self.progress=n end
    function obj:set_max_progress_bar_value(n) self.max=n end
    function obj:set_text(s)self.text=s end
    function obj:set_widget_relative_scale(x,y)self.sx=x;self.sy=y end
    function obj:set_text_color(r,g,b,a)self.alpha=a;self.red=r;self.green=g;self.blue=b end
    function obj:set_visible(v)self.visible=v end
    function obj:set_intercepts_operations(v)self.intercepts=v end
    function obj:set_pos(x,y)self.x=x;self.y=y end
    function obj:set_ui_size(w,h)self.w=w; self.h=h end
    function obj:get_width()return self.w or (id=='GameHUD.mini_map' and 248 or width*1080/height-248) end
    function obj:get_height()return self.h or 248 end
    function obj:create_child(kind)
        local name='child'..(#children+1)
        local child=makeNode(name)
        child.kind=assert(y3.const.UIComponentType[kind],kind)
        child.parent=self
        children[#children+1]=child
        return child
    end
    return obj
end
y3.ui.get_ui=function(_,id)
    assert(inventory[id],'Missing HUD reference '..id)
    if not ui[id] then ui[id]=makeNode(id) end
    return ui[id]
end
y3.point.create=function(x,y,z)
    return {handle={x=x,y=y},get_x=function()return x end,get_y=function()return y end,get_z=function()return z or 0 end,
        get_angle_with=function(_,p)return math.deg(math.atan(p:get_x()-x,p:get_y()-y)) end}
end
local ghosts={}
function GameAPI.create_model_on_point(key,point,angle)
    assert((key==134268084 or key==134270153) and point.x and point.y and (angle==90 or angle==0))
    local ghost={point=point,key=key,angle=angle}
    ghosts[ghost]=true
    return ghost
end
function GameAPI.delete_model_entity(ghost)
    assert(ghosts[ghost])
    ghosts[ghost]=nil
end
local create=y3.unit.create_unit
local drift=nil
y3.unit.create_unit=function(p,k,pos,yaw)
    local u=create(p,k,pos,yaw)
    if k==520002 and drift then
        u.pos=y3.point.create(pos:get_x()+50,pos:get_y())
        function u:set_point(p,b)
            assert(not b)
            self.corrected=true
            if drift=='recover' then self.pos=p end
        end
    end
    u.yaw=yaw
    u.handle=u.id
    function u:add_state(s) assert(y3.const.UnitEnumState[s],s); self.states=self.states or {}; self.states[s]=true end
    u.attrs={}
    function u:set_attr(k,v) self.attrs[k]=v end
    function u:get_attr(k) return self.attrs[k] end
    function u:get_key()return k end
    function u:get_icon()return k==520010 and 903952 or 906203 end
    function u:get_name()return k==520010 and '营地探险者' or '裂口杂兵' end
    function u:set_collision_radius(r) self.radius=r end
    function u:get_facing()return yaw end
    function u:set_outline_visible(b)self.outline=b end
    function u:move_to_pos(p)self.cmd='move';self.dest=p end
    function u:is_moving()return self.cmd=='move' and not self.blocked and self.dest~=self.pos end
    return u
end
local function ground(x,y,ui,role)
    emit('ET_MOUSE_KEY_DOWN_EVENT:241',{__role_id=role or 1,__pointing_world_pos=y3.point.create(x,y),
        __is_click_swallowed_by_ui=ui})
end
local function pick(u,left)
    emit('MOUSE_KEY_DOWN_UNIT_EVENT:'..(left and 240 or 241),{__role_id=1,__unit_id=u.id})
end
local function down(k,role)
    if not role or role==1 then held[y3.const.KeyboardKey[k]]=true end
    emit('ET_KEYBOARD_KEY_DOWN_EVENT:'..y3.const.KeyboardKey[k],{__role_id=role or 1})
end
local function up(k,role)
    if not role or role==1 then held[y3.const.KeyboardKey[k]]=false end
    emit('ET_KEYBOARD_KEY_UP_EVENT:'..y3.const.KeyboardKey[k],{__role_id=role or 1})
end
local function key(k)
    down(k)
    if k=='F1' and not old then up(k) end
end
local function hit(src,dst)
    dst.hp=dst.hp-18
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=18,__source_unit=src,__target_unit=dst,__unit_id=dst.id})
end
local function any_log(text)
    for _,v in ipairs(logs) do if v:find(text,1,true) then return true end end
end
local function map(x,y,role)
    emit('ET_ON_CLICK_MINI_MAP_PANEL:0',{__role_id=role or 1,__mini_map_touched_world_pos=y3.point.create(x,y)})
end
local function middle(action,x,y,swallowed,role)
    local tag = action=='move' and (localMode and 'ET_ASYNC_MOUSE_MOVE_EVENT' or 'MOUSE_MOVE_EVENT')
        or ((localMode and 'ET_ASYNC_MOUSE_KEY_' or 'ET_MOUSE_KEY_')..action..'_EVENT:242')
    emit(tag,{__role_id=role or 1,__pointing_world_pos=y3.point.create(x,y),__is_click_swallowed_by_ui=swallowed or false})
end
local function left(x,y,swallowed)
    emit('ET_MOUSE_KEY_DOWN_EVENT:240',{__role_id=1,__pointing_world_pos=y3.point.create(x,y),
        __is_click_swallowed_by_ui=swallowed or false})
end
local function arrow()
    for _,n in ipairs(children) do if n.text=='◆' then return n end end
    error('Missing marker glyph')
end
local bad,total=0,0
local function check(label,ok)
    total=total+1
    if not ok then bad=bad+1 end
    print(ok and 'PASS' or 'FAIL',label)
end
dofile(main)
-- Point dispatch in 1080-unit UI space. All targets come from the design,
-- not production button references. Simulate both UI and raw ground reports.
local W=width*1080/height
local cs=math.min(1080/942,W/596)
local hs=math.min(1080/941,W/1672)
local panel=require 'camera_panel'
local store=require 'camera_store'
local function visible(n)
    while n do
        if n.visible==false then return false end
        n=n.parent
    end
    return true
end
local function bounds(n)
    local x,y=0,0
    while n do
        x=x+(n.x or 0)-(n.ax or 0)*(n.w or 0)
        y=y+(n.y or 0)-(n.ay or 0)*(n.h or 0)
        n=n.parent
    end
    return x,y
end
local function nodeText()
    local list={}
    for _,n in ipairs(children) do if visible(n) and n.text then list[#list+1]=n.text end end
    return table.concat(list,' | ')
end
local function has(s) return nodeText():gsub(' ',''):find(s:gsub(' ',''),1,true)~=nil end
local function locate(x,y)
    local hit,layer
    for _,n in ipairs(children) do
        if n.intercepts and visible(n) then
            local l,b=bounds(n)
            if x>=l and y>=b and x<l+(n.w or 0) and y<b+(n.h or 0) then
                local z=0
                local p=n
                while p and p.id~='CommandHUD' do z=z/1000+(p.z or 0)+.000001;p=p.parent end
                if not layer or z>=layer then hit,layer=n,z end
            end
        end
    end
    return hit
end
local function event(n,key)
    if n and n.events[key] then n.events[key](y3.player(1));return true end
end
local function cursor(x,y)
    mouseX=x/W;mouseY=y/1080
end
local function cn(x,y) return (16+x)*cs,1080-(88+y)*cs end
local function press(x,y)
    held[240]=true
    cursor(x,y)
    local n=assert(locate(x,y),('UI miss (%.1f, %.1f) %s'):format(x,y,nodeText()))
    event(n,'鼠标-移入')
    event(n,'左键-按下')
    if buttons[n.id] then buttons[n.id](y3.player(1)) end
    left(175,125,true)
    return n
end
local function release(n)
    held[240]=false
    if n==locate(mouseX*W,mouseY*1080) then
        event(n,'左键-抬起')
        event(n,'左键-点击')
    end
    for _,tag in ipairs({'ET_ASYNC_MOUSE_KEY_UP_EVENT:240','ET_MOUSE_KEY_UP_EVENT:240'}) do
        if callbacks[tag] then emit(tag,{__role_id=1,__pointing_world_pos=y3.point.create(wx,wy)}) end
    end
    event(n,'鼠标-移出')
    mouseX,mouseY=.5,.5
    advance(.13)
end
local function click(x,y)
    local n=press(x,y)
    advance(.02)
    release(n)
end
local function tap(x,y) click(cn(x,y)) end
local function button(i)
    local dx=({227,104,173,31,127})[i]
    click(W-dx*hs,(i==5 and 26 or 73)*hs)
end
local function listClick(i,pass) tap(pass and 438 or 514,80+(i-1)*48) end
local function page(tab)
    if tab=='off' then
        if panel.open then tap(529,25) end
        assert(not panel.open)
    else
        key(tab=='list' and 'F7' or 'F8');advance(.04)
        assert(panel.open and not panel.collapsed and panel.page==tab,tab..' vs '..tostring(panel.page)..' '..nodeText())
    end
end
emit('ET_GAME_INIT',{})

advance(1.5)
local function dump(tag)
 local function p(n)
    if not visible(n) or not n.w or not n.x or n.alpha==1 then return end
    if not n.image and (not n.text or n.text=='') then return end
    local l,b=bounds(n)
    local g,z=n,0
    while g and g.id~='CommandHUD' do z=z/1000+(g.z or 0)+.000001;g=g.parent end
    local cx,cy,cw,ch=0,0,W,1080
    local parent=n.parent
    if parent and (parent.id=='CommandHUD.hp_clip' or parent.id=='CommandHUD.portrait_clip') then
        cx,cy=bounds(parent)
        cw,ch=parent.w,parent.h
    end
    local s=height/1080
    print('DRAW',tag,z,l*s,height-(b+n.h)*s,n.w*s,n.h*s,n.image or 0,n.text or '',(n.font or 0)*s,n.align or '中',n.red or 255,n.green or 255,n.blue or 255,n.alpha or 255,cx*s,height-(cy+ch)*s,cw*s,ch*s)
 end
 for _,n in pairs(ui) do p(n) end
 for _,n in ipairs(children) do p(n) end
end
dump('list')
key('F8');advance(.15);dump('camera')
tap(90,203);dump('tools')
