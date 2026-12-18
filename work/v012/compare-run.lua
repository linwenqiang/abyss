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
script_path=arg[9]..'/?.lua;'..arg[9]..'/?/init.lua'
local rawOpen=io.open
io.open=function(path,mode)
    assert(path==arg[9]..'/abyss_tune_0332_1.json' or path==arg[9]..'/abyss_tune_0332_2.json' or path==arg[9]..'/abyss_checklist_0332_1.txt' or path==arg[9]..'/abyss_checklist_0332_2.txt' or path==arg[9]..'/abyss_camera_1.json' or path==arg[9]..'/abyss_camera_2.json', 'Unexpected file '..path)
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
    function obj:set_image(id) self.image=id end
    function obj:set_anchor(x,y) self.ax=x;self.ay=y end
    function obj:set_z_order(z) self.z=z end
    function obj:set_image_color(r,g,b,a) self.alpha=a end
    function obj:set_font_size(s) self.font=s end
    function obj:set_progress_bar_value(n) self.progress=n end
    function obj:set_max_progress_bar_value(n) self.max=n end
    function obj:set_text(s)self.text=s end
    function obj:set_widget_relative_scale(x,y)self.sx=x;self.sy=y end
    function obj:set_text_color(r,g,b,a)self.alpha=a;self.red=r;self.green=g end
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
local function ground(x,y,ui,role) wx,wy=x,y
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
local function left(x,y,swallowed) wx,wy=x,y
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
-- Use shipping SDK's Y3 ground adapter, event decoder, damage interface and, for local mode, client timer.
-- Only native calls, UI nodes, simple kinematics and game time are simulated.
local scenario,baseline=arg[10],arg[11]=='baseline'
local function nativePoint(p) return y3.point.create(p.x,p.y) end
local gridMock=y3.ground
local fault,modelFault
local nativeEdge,priorBlock
function GameAPI.get_point_ground_collision(h)
    local x,y=math.floor(h.x/50)*50+25,math.floor(h.y/50)*50+25
    if priorBlock and x==priorBlock.x and y==priorBlock.y then return 1 end
    if nativeEdge then
        for _,u in ipairs(units) do
            if u.key==520002 and u.exist and x==u.pos:get_x() and y==u.pos:get_y()+100 then return 1 end
        end
    end
    return gridMock.get_collision(nativePoint(h))
end
function GameAPI.set_point_collision(h,on,land,air)
    if fault=='collision' and on and countCells()==4 then error('Injected collision fault') end
    return gridMock.set_collision(nativePoint(h),on,land,air)
end
y3.ground=require 'y3.game.ground'
local createModel=GameAPI.create_model_on_point
local function preview(key,p,angle)
    if modelFault=='nil' then return nil end
    if modelFault=='error' then error('Injected display model failure') end
    return createModel(key,p,angle)
end
local oldCreate=y3.unit.create_unit
y3.unit.create_unit=function(owner,key,point,angle)
    if fault=='spawn' and key==520002 then return nil end
    local u=oldCreate(owner,key,point,angle)
    function u:set_outlined_color(r,g,b) self.rgb={r,g,b} end
    function u:is_casting() return self.casting or false end
    u.start=point
    u.owner=owner
    u.issued={}
    local walk,attack,stop=u.move_to_pos,u.attack_target,u.stop
    function u:move_to_pos(dest,range)
        self.issued[#self.issued+1]={kind='walk',dest=dest,t=now}
        return walk(self,dest,range)
    end
    function u:attack_target(target,range)
        assert(target and target.exist and target.hp>0,'issued an attack against a dead or missing target')
        self.issued[#self.issued+1]={kind='attack',target=target,t=now}
        return attack(self,target,range)
    end
    function u:stop()
        self.issued[#self.issued+1]={kind='stop',t=now}
        return stop(self)
    end
    return u
end
-- Observe exactly the values handed to the live HUD. All HUD methods still run.
local view={}
local mount=require 'field_hud'
package.loaded.field_hud=function(...)
    local paint,blocked=mount(...)
    return function(stage,order,selected,hp,bhp,aim,hunting,building,...)
        view.stage,view.order,view.selected,view.hp,view.bhp,view.aim,view.build=stage,order,selected,hp,bhp,aim,building
        view.info=select(select('#',...),...)
        return paint(stage,order,selected,hp,bhp,aim,hunting,building,...)
    end,blocked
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
        if tab=='camera' then
            assert(panel.open and panel.page=='tune','F8 did not show trial setup '..nodeText())
            tap(90,146)
        end
        assert(panel.open and not panel.collapsed and panel.page==tab,tab..' vs '..tostring(panel.page)..' '..nodeText())
    end
end
emit('ET_GAME_INIT',{})

local wall=require 'wall'
local cam=require 'camera02'
local P=y3.point.create
local h,started,spawned
local preparation=10
local function tunePage()
    if panel.open then page('off') end
    if baseline then page('camera');tap(90,260) else page('tune') end
end
local function changeTime(t)
    local idx=assert(({[0]=0,[3]=1,[5]=2,[10]=3,[15]=4,[20]=5,[30]=6,[45]=7,[60]=8})[t])
    tunePage();tap(200+41*idx,baseline and 126 or 170);page('off')
    assert(require('tune').delay()==t,'tuning did not change delay '..nodeText())
    preparation=t
end
local function right(x,y) wx,wy=x,y;ground(x,y);advance(.12) end
local function place(x,y,ui)
    wx,wy=x,y
    left(x,y,ui);advance(.12)
end
local function pressKey(k) key(k);advance(.12) end
local function monsters()
    local out={}
    for _,u in ipairs(units) do
        if u.exist and u.key==520020 and u.hp>0 then out[#out+1]=u end
    end
    return out
end
local function die(u)
    u.hp=0
    emit('ET_UNIT_DIE',{__unit_id=u.id,__unit=u})
    advance(.12)
end
local function reset()
    if panel.open then page('off') end
    cursor(W/2,540)
    wx,wy=-3200,2200
    pressKey('R')
    h=units[#units]
    check('R left one healthy hero and no build or collisions',
        h.key==520010 and (baseline or (h.hp==320 and h.attrs['物理攻击']==48)) and living()==1 and at(h.pos,-260,105) and
        wall.wood()==5 and wall.count()==0 and wall.count('core')==0 and next(ghosts)==nil
        and countCells()==0 and not view.build and (baseline or view.stage=='ready'))
end
local function start(n,prefix)
    assert(not panel.open)
    if require('tune').delay()~=preparation then changeTime(preparation) end
    pressKey((prefix or 'KEY_')..n)
    check('selected east group '..n,view.info.total==n)
    started=now
    pressKey('SPACE')
    assert(view.stage=='prep' and #monsters()==0,view.stage)
end
local function to(t)
    assert(now<t,'clock already at '..now..', target '..t)
    advance(t-now)
end
local function spawn(n)
    to(started+preparation-.04)
    check('no early spawn',#monsters()==0 and view.stage=='prep')
    to(started+preparation+0.17)
    spawned=started+preparation
    local group=monsters()
    assert(#group==n and view.stage=='fight',('fight expected %d, got %d in %s'):format(n,#group,view.stage))
    local ys={[105]=true,[325]=n>=2,[-115]=n>=3,[545]=n>=4,[-335]=n>=5}
    for _,u in ipairs(group) do
        local y=u.start:get_y()
        check('unique fixed east point '..y,u.start:get_x()==940 and ys[y] and u.owner:get_id()==31 and u.hp==162 and u.attrs['物理攻击']==18)
        ys[y]=false
    end
    to(spawned+.92)
    for _,u in ipairs(group) do check('no pursuit before 1s',u.cmd=='idle' or u.cmd=='stop') end
    to(spawned+1.25)
    return group
end
local function select(kind,x,y)
    wx,wy=x,y
    if view.build=='preview' then pressKey('S') end
    pressKey('B')
    assert(view.build=='menu','B not opening menu in '..tostring(view.stage))
    pressKey(kind=='wall' and 'Q' or 'E')
    assert(view.build=='preview' and wall.kind()==kind,nodeText())
end
local function grid(x,y,valid)
    local found={}
    for _,n in ipairs(children) do
        if visible(n) and n.text=='■' and not n.intercepts and (n.green>n.red)==valid then
            local a=(n.x*height/1080-width/2)*2+focus:get_x()
            local b=(n.y*height/1080-height/2)*2+focus:get_y()
            found[('%d,%d'):format(math.floor(a+.5),math.floor(b+.5))]=true
        end
    end
    for i=-1,1 do for j=-1,1 do if not found[(x+i*50)..','..(y+j*50)] then return false end end end
    return true
end
local function footprint(x,y)
    for i=-1,1 do for j=-1,1 do if not cells[(x+i*50)..','..(y+j*50)] then return false end end end
    return true
end
local function ghost(key,x,y,yaw)
    for obj in pairs(ghosts) do
        if obj.key==key and obj.point.x==x and obj.point.y==y and obj.angle==yaw then return true end
    end
end
local function dist(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
-- Integrate real issued waypoints with fixed test speed. Never jump directly over a wall.
local function drive(u,seconds,goal)
    for i=1,math.ceil(seconds/.04) do
        local d=u.cmd=='move' and u.dest or (goal and u.cmd==goal and goal.pos)
        if not d then return false end
        local old=u.pos
        local length=dist(old,d)
        if goal and u.cmd==goal and length<=115 then return true end
        if length>0 then
            local step=math.min(1,14/length)
            local q=P(old:get_x()+(d:get_x()-old:get_x())*step,old:get_y()+(d:get_y()-old:get_y())*step)
            assert(y3.ground.get_collision(q)==0,'path cuts through occupied cells')
            u.pos=step==1 and d or q
        end
        advance(.04)
    end
    return false
end
local function arrive()
    assert(h.cmd=='move' or tostring(wall.status()):find('施工'),'no approach '..nodeText())
    drive(h,6)
    assert(tostring(wall.status()):find('施工'),'did not reach work '..tostring(wall.status()))
end
local function build(kind,x,y,turn)
    local cost=kind=='wall' and 1 or 2
    local wood,count,collision=wall.wood(),wall.count(kind),countCells()
    select(kind,x,y)
    if turn then pressKey('T') end
    place(x,y)
    check('valid left press immediately charges '..cost,wall.wood()==wood-cost)
    arrive()
    advance(1.72)
    check('paid once, no early collision',wall.wood()==wood-cost and wall.count(kind)==count and countCells()==collision)
    advance(.5)
    local ok=wall.count(kind)==count+1 and wall.wood()==wood-cost
    if kind=='wall' then
        local amount,u=living(520002)
        ok=ok and amount==count+1 and at(u.pos,x,y) and footprint(x,y) and countCells()==collision+9
        if wood>1 then
            check('auto-preview next segment with remaining wood',view.build=='preview' and wall.kind()=='wall')
        end
    else
        ok=ok and ghost(134270153,x,y,0) and countCells()==collision
    end
    check('committed once '..kind..' '..x..','..y,ok)
    assert(ok,nodeText())
    if view.build then pressKey('S') end
end
local cases={}
function cases.fallback()
    for _,condition in ipairs({'normal','nil','error','missing'}) do
        reset()
        start(1)
        modelFault=condition
        GameAPI.create_model_on_point=condition~='missing' and preview or nil
        select('wall',175,125)
        check('projected green 3x3 with preview '..condition,grid(175,125,true))
        place(175,125)
        print('TRACE',condition,'after click',view.build,h.cmd,wall.status(),nodeText())
        check(condition..' preview allows walk',h.cmd=='move')
        if h.cmd=='move' then arrive();advance(2.24) end
        check(condition..' preview allows actual wall',wall.count()==1 and living(520002)==1 and wall.wood()==4 and footprint(175,125))
        modelFault=nil
        GameAPI.create_model_on_point=createModel
    end
end
function cases.menu()
    if not panel.open then page('list') end
    pressKey('KEY_3')
    check('F7 permits number key 3',view.info.total==3)
    pressKey('SPACE')
    check('F7 permits starting',view.stage=='fight' and #monsters()==3)
    reset()
    page('camera');pressKey('NUM_1')
    check('F8 permits number key 1',view.info.total==1)
    pressKey('SPACE')
    check('F8 permits starting',view.stage=='fight' and #monsters()==1)
    reset();page('camera')
    pressKey('ESCAPE')
    check('ESC dismisses panel',not panel.open)
    pressKey('B');pressKey('Q');right(540,105)
    check('before start B Q right cancels build without movement',not view.build and h.cmd~='move' and not wall.kind())
    changeTime(30)
    button(2)
    check('explicit HUD start enters prep',view.stage=='prep')
    pressKey('Q');pressKey('E')
    check('quick keys ignored outside menu',not wall.kind() and not view.build)
    wx,wy=151,111
    button(4)
    check('HUD B opens just menu',has('建造列表') and not next(ghosts) and view.build=='menu')
    click(W-161*hs,172*hs)
    check('HUD row enters preview with no click-through',view.build=='preview' and h.cmd~='move'
        and ghost(134268084,175,125,90) and grid(175,125,true) and has('建造列表'))
    page('camera');cursor(cn(230,176));place(175,125)
    check('unswallowed panel click cannot land construction',view.build=='preview' and h.cmd~='move')
    page('off')
    place(175,125,true)
    check('swallowed field click ignored',view.build=='preview' and h.cmd~='move')
    wx,wy=-260,105;advance(.18)
    check('red under hero',grid(-275,125,false))
    for _,p in ipairs({{-260,105},{940,105},{940,325},{940,-115},{940,545},{940,-335},{3500,105},{-3500,105}}) do
        place(p[1],p[2])
        check(('forbidden footprint %d,%d rejected'):format(table.unpack(p)),wall.wood()==5 and countCells()==0 and view.build=='preview' and h.cmd~='move')
    end
    wx,wy=151,111;advance(.19)
    check('valid grid recovers',grid(175,125,true))
    pressKey('T')
    check('turn rotates model around same grid',ghost(134268084,175,125,0))
    place(151,111)
    check('walk issued after good click',h.cmd=='move')
    advance(2.12)
    check('paid while en route, no build from time alone',wall.count()==0 and countCells()==0 and wall.wood()==4)
    arrive();advance(2.16)
    local n,u=living(520002)
    check('built wall and 9 collisions match preview',n==1 and at(u.pos,175,125) and u.yaw==0 and footprint(175,125) and wall.wood()==4 and view.build=='preview')
    select('wall',325,125);pressKey('T')
    check('fresh wall can be rotated independently',ghost(134268084,325,125,0))
    place(325,125);arrive();advance(2.16)
    check('east continuation follows original axis',wall.count()==2 and footprint(325,125) and countCells()==18)
end
function cases.cancel()
    for _,phase in ipairs({'menu','preview','walk','work'}) do
        for _,input in ipairs({'RIGHT','B','S'}) do
            reset();start(1)
            if phase=='menu' then pressKey('B') else select('wall',175,125) end
            if phase=='walk' or phase=='work' then place(175,125) end
            if phase=='work' then arrive();advance(1.12) end
            check('cost follows accepted click, phase '..phase,wall.wood()==((phase=='menu' or phase=='preview') and 5 or 4))
            local mode,cmd,dest=view.build,h.cmd,h.dest
            pressKey('SPACE')
            check(phase..' can skip countdown without losing work',view.stage=='fight' and #monsters()==1 and view.build==mode and not view.aim and h.cmd==cmd and h.dest==dest)
            pressKey('M')
            check(phase..' only enables M outside approach and work',view.build==mode and view.aim==(phase=='menu' or phase=='preview'))
            if input=='RIGHT' then right(373,862) else pressKey(input) end
            advance(2.25)
            check(phase..' '..input..' cancels without moving or spending',
              h.cmd~='move' and not view.build and not wall.kind() and wall.wood()==5 and not next(ghosts) and countCells()==0)
        end
    end
    for _,errorKind in ipairs({'spawn','collision','drift'}) do
        reset();start(1)
        fault=errorKind;drift=errorKind=='drift' and 'fail' or nil
        select('wall',175,125);place(175,125);arrive();advance(2.28)
        check(errorKind..' failure rolls back partial construction',living(520002)==0 and countCells()==0 and wall.wood()==5 and wall.count()==0 and view.build~='work')
        drift=nil;fault=nil
    end
end
local function before(a,b)
    adjustedDamage=nil
    emit('ET_UNIT_BE_HURT_BEFORE_APPLY',{__damage=a==h and 48 or 18,__source_unit=a,__target_unit=b,__unit_id=b.id})
    return adjustedDamage
end
local function damage(a,b)
    local amount=before(a,b) or (a==h and 48 or 18)
    b.hp=math.max(0,b.hp-amount)
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=amount,__source_unit=a,__target_unit=b,__unit_id=b.id})
    return amount
end
function cases.log5()
    -- 0331 lua_player01_test_account1.log lines 452 through 478. Build the reported
    -- positions, life totals and overlapping attack events on the shipping dispatchers.
    reset();start(3)
    local a,b,c=table.unpack(spawn(3))
    h.pos=P(419,37);a.pos=P(613,66);b.pos=P(556,178);c.pos=P(586,-71)
    pick(a);advance(.06)
    check('round 5 first hit',damage(h,a)==48 and a.hp==114)
    check('two early attacks while locked',damage(a,h)==18 and damage(c,h)==18 and h.hp==284)
    h.casting=true
    local t=now
    pick(b)
    advance(.034)
    check('round 5 selected second and received her hit',h.cmd==b and damage(b,h)==18 and h.hp==266)
    to(t+.167)
    local stale=damage(h,a)
    print('LOG5','05:43:50.433 -> 05:43:50.600','elapsedMs',math.floor((now-t)*1000+.5),'oldHP',a.hp,'damage',stale,'secondHP',b.hp,'targetSecond',h.cmd==b)
    check('stale hit 167 ms after switch cannot reduce first enemy HP',stale==0 and a.hp==114)
    h.casting=false
    for _,dt in ipairs({.234,.4,.634,.767}) do to(t+dt);pick(b) end
    to(t+1.50)
    check('repeated second orders keep it locked and damaging',damage(h,b)==48 and b.hp==114 and h.cmd==b)
    check('late previous damage suppressed beyond one attack period',damage(h,a)==0 and a.hp==114)
    check('other monsters still cause damage',damage(a,h)==18 and h.hp==248)
    advance(.4)
    check('incoming first enemy cannot retake lock',h.cmd==b and before(h,a)==0 and before(h,b)==nil)
    pick(c);ground(613,66);advance(.03)
    check('third takes over irrespective of stale ground pick',h.cmd==c and before(h,a)==0 and before(h,b)==0 and before(h,c)==nil)
    pressKey('S')
    check('stop suppresses all residual hits',before(h,c)==0 and before(h,b)==0 and before(h,a)==0)
end
-- Same opening and same point of contact test, independently moving all pursuers every 40ms.
-- Use data-table speed and range; no native separation or windup. Hit events are generated here.
advance(1.45)
h=units[1]
local results={}
local function run(n,kind)
    reset()
    assert(view.stage=='ready')
    pressKey('KEY_'..n)
    assert(view.info.total==n)
    assert(require('tune').delay()==0)
    advance(35)
    assert(#monsters()==0 and view.stage=='ready')
    if kind~='open' then
        pressKey('B')
        pressKey('Q')
        if kind=='horizontal' then pressKey('T') end
        for i,t in ipairs({0,150,-150,300,-300}) do
            local x=325+(kind=='horizontal' and t or 0)
            local y=(kind=='off' and 925 or 125)+(kind~='horizontal' and t or 0)
            assert(view.build=='preview' and wall.yaw()==(kind=='horizontal' and 0 or 90))
            place(x,y)
            arrive()
            advance(2.25)
            assert(wall.count()==i and wall.wood()==5-i)
        end
        assert(not view.build)
        assert(has('◇ 起点'))
        right(-260,105)
        drive(h,6)
        assert(at(h.pos,-260,105),h.pos:get_x())
    end
    pressKey('S')
    assert(view.stage=='ready' and #monsters()==0)
    local enter=now
    key('SPACE')
    advance(.01)
    local group=monsters()
    assert(#group==n)
    local strikes,paths={},{}
    for i,u in ipairs(group) do paths[i]=0 end
    local first,down
    for step=1,1200 do
        for i,u in ipairs(group) do
            local p=u.cmd=='move' and u.dest or u.cmd==h and h.pos
            if p and h.hp>0 then
                local a=u.pos
                local len=dist(a,p)
                if u.cmd==h and len<=110 then
                    if not strikes[i] or now-strikes[i]>=1.35 then
                        assert(before(u,h)==nil)
                        strikes[i]=now
                        first=first or now
                        hit(u,h)
                        if h.hp<=0 then down=now;die(h) end
                    end
                elseif len>0 then
                    local d=math.min(len,210*.04)
                    local q=P(a:get_x()+(p:get_x()-a:get_x())*d/len,a:get_y()+(p:get_y()-a:get_y())*d/len)
                    assert(wall.lineClear(a,q),'wall crossing')
                    paths[i]=paths[i]+d
                    u.pos=d==len and p or q
                end
            end
        end
        advance(.04)
        if h.hp<=0 then break end
    end
    assert(first and view.stage=='lose' and #strikes==n)
    print(('TRIAL n=%d mode=%s first=%.2f down=%.2f lengths=%s'):format(n,kind,first-enter,down-enter,table.concat(paths,',')))
    assert(has('首次受击') and has('累计回血'))
    return {first=first-enter,down=down-enter}
end
for _,n in ipairs({1,2,3,4,5}) do
    local open=run(n,'open')
    local off=run(n,'off')
    local v=run(n,'vertical')
    local a=run(n,'horizontal')
    assert(math.abs(off.first-open.first)<.2)
    assert(v.first>open.first+.3 and v.first>a.first+.1)
    if n<=3 then assert(v.down>open.down+.2) end
end
assert(#errors==0 and bad==0)
print('PASS twenty matched encounters; no player movement after return; 210cm/s; synthetic contact damage only')


