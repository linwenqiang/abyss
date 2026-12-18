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
    assert(path==arg[9]..'/abyss_tune_0333_1.json' or path==arg[9]..'/abyss_tune_0333_2.json' or path==arg[9]..'/abyss_checklist_0333_1.txt' or path==arg[9]..'/abyss_checklist_0333_2.txt' or path==arg[9]..'/abyss_camera_1.json' or path==arg[9]..'/abyss_camera_2.json', 'Unexpected file '..path)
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
    page('tune')
end
local function changeTime(t)
    local idx=assert(({[0]=0,[3]=1,[5]=2,[10]=3,[15]=4,[20]=5,[30]=6,[45]=7,[60]=8})[t])
    tunePage();tap(200+41*idx,170);page('off')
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
    check('damage updates locked HP',has('命中1号 114血'))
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
    check('HUD stale hit 167 ms',has("锁定2号 162血") and not has("命中"))
    h.casting=false
    for _,dt in ipairs({.234,.4,.634,.767}) do to(t+dt);pick(b) end
    to(t+1.50)
    check('repeated second orders keep it locked and damaging',damage(h,b)==48 and b.hp==114 and h.cmd==b)
    check('HUD repeated second orders',has("命中2号 114血"))
    check('late previous damage suppressed beyond one attack period',damage(h,a)==0 and a.hp==114)
    check('other monsters still cause damage',damage(a,h)==18 and h.hp==248)
    advance(.4)
    check('incoming first enemy cannot retake lock',h.cmd==b and before(h,a)==0 and before(h,b)==nil)
    pick(c);ground(613,66);advance(.03)
    check('third takes over irrespective of stale ground pick',h.cmd==c and before(h,a)==0 and before(h,b)==0 and before(h,c)==nil)
    check('HUD third takes over',has("锁定3号 162血") and not has("命中"))
    pressKey('S')
    check('stop suppresses all residual hits',before(h,c)==0 and before(h,b)==0 and before(h,a)==0)
end
local function route(u,goal,label)
    local a,b=u.pos,goal.pos
    local ok=drive(u,10,goal)
    local points={}
    for _,issued in ipairs(u.issued) do
        if issued.kind=='walk' then
            table.insert(points,('%.1f,%.1f'):format(issued.dest:get_x(),issued.dest:get_y()))
        end
    end
    print('ROUTE',label,table.concat(points,' / '),'reached',ok,'attacks',u.attacks)
    check(label..' gets around wall and closes to attack',ok and u.cmd==goal and before(u,goal)==nil)
    return ok
end
function cases.walls()
    changeTime(30)
    for _,run in ipairs({{1,1},{3,1},{3,-1}}) do
        local n,sign=table.unpack(run)
        reset();start(n)
        build('wall',175,125)
        select('wall',175,125);place(175,125)
        check('duplicate stays in preview',view.build=='preview' and wall.wood()==4)
        place(325,125)
        check('right-angle extension accepted and paid',view.build=='work' and countCells()==9 and wall.wood()==3)
        pressKey('S')
        build('wall',175,125+150*sign)
        build('wall',175,125+300*sign)
        h.pos=P(-260,105)
        map(1900,-700)
        local group=spawn(n)
        local center
        for _,u in ipairs(group) do
            if u.start:get_y()==105 then center=u end
        end
        assert(center)
        check('pre-hit melee veto both ways across wall',before(h,center)==0 and before(center,h)==0)
        for i,u in ipairs(group) do
            route(u,h,('sign %d group %d monster %d'):format(sign,n,i))
        end
        for _,u in ipairs(group) do u.pos=u.start end
        pick(center);advance(.1)
        route(h,center,('hero versus group %d sign %d'):format(n,sign))
    end
    reset();start(1)
    for _,y in ipairs({125,275,-25,425,-175}) do build('wall',175,y) end
    check('5 segments / 45 unique grid cells / zero wood',countCells()==45 and wall.wood()==0 and wall.count()==5)
    pressKey('B');pressKey('Q');pressKey('E')
    check('zero wood permits browsing but not committing',view.build=='menu' and has('已建满') and has('还差 2 木') and not wall.kind())
end
function cases.core()
    reset();start(1)
    build('core',-75,-75)
    select('wall',-75,-75);place(-75,-75)
    check('nonblocking core still has footprint',view.build=='preview' and countCells()==0 and wall.wood()==3)
    pressKey('B');pressKey('B');pressKey('E')
    check('core limit explained',view.build=='menu' and has('已建满'))
    pressKey('B')
    h.pos=P(-260,105);h.hp=110
    to(started+preparation-.2)
    check('no prep healing',h.hp==110)
    local m=spawn(1)[1]
    check('one heal at 1s',h.hp==114)
    h.pos=P(-75,-426)
    advance(1)
    check('no heal at radius 351',h.hp==114)
    h.pos=P(-75,-425)
    advance(1)
    check('heal at radius 350',h.hp==118)
    h.hp=318;advance(1)
    check('capped at full HP, HUD effective amount',h.hp==320 and has('累计回血 10'))
    hit(m,h);advance(.15)
    check('first hit and live HP',has('首次受击') and h.hp==302 and has('302 / 320'))
    die(m);advance(3)
    check('win freezes healing',view.stage=='win' and h.hp==302)
    reset();start(1)
    check('matching group carries forward first-hit history',view.info.previous~=nil and view.info.previous>0)
    pressKey('SPACE')
    check('previous first hit survives reset',has('上局首次受击'))
end
function cases.pursuit()
    for _,n in ipairs({1,2,3,4,5}) do
        reset();start(n,'NUM_')
        pressKey(n==3 and 'KEY_1' or 'NUM_3');pressKey('KEY_'..n)
        right(-970,-480)
        h.pos=h.dest
        map(3450,-3400)
        page('list')
        local group=spawn(n)
        check('timer and spawn continue while F7 is open',panel.open and #monsters()==n)
        page('off')
        for _,u in ipairs(group) do
            check('each monster proactively targets hero',u.cmd==h and u.attacks>=1)
            check('open field chase can reach hero',drive(u,9,h))
        end
        local first=group[1]
        pressKey('S');hit(first,h);advance(.52)
        check('manual stop respected while hit',h.cmd=='stop')
        right(770,-350);hit(first,h);advance(.4)
        check('move respected while hit',h.cmd=='move' and at(h.dest,770,-350))
        pressKey('M');place(-202,500)
        check('M and left walk',h.cmd=='move' and at(h.dest,-202,500))
        h.pos=h.dest;advance(1.1)
        first.pos=P(-22,500)
        hit(first,h);advance(.28)
        check('idle victim returns fire',h.cmd==first and h.hp==266)
        die(h);advance(.25)
        check('defeat freezes living units',has('倒下') and view.stage~='fight' and first.cmd=='stop')
        check('post-defeat damage blocked',before(first,h)==0)
        pressKey('B');pressKey('SPACE');right(510,410)
        check('no post-defeat building or orders',not view.build and h.cmd~='move')
    end
end
function cases.targets()
    reset();start(3)
    local g=spawn(3)
    local a,b,c=table.unpack(g)
    a.pos=P(130,120);b.pos=P(710,480);c.pos=P(-45,-65)
    local initial=h.attacks
    ground(130,120);pick(b);advance(.12)
    check('native unit wins over conflicting ground event once',h.cmd==b and h.attacks==initial+1)
    check('visible native unit wins over conflicting ground event once',has('锁定2号 162血'))
    pick(a);ground(710,480);advance(.12)
    check('reversed order switches targets once',h.cmd==a and h.attacks==initial+2)
    check('visible reversed order switches targets once',has('锁定1号 162血'))
    pick(b);ground(710,480,true);advance(.12)
    check('swallowed event consumes companion unit report',h.cmd==a and h.attacks==initial+2)
    check('visible swallowed event consumes companion unit report',has('锁定1号 162血'))
    pressKey('SPACE')
    check('space keeps valid target',h.cmd==a)
    right(710,480)
    check('ground body selects second target',h.cmd==b)
    -- Build a projected point from the known raised claw geometry, not pointer.hit.
    c.pos=P(-760,-620)
    local r=math.rad(c.yaw)
    local dx=(225*math.sin(r)+117*math.cos(r))*1.2
    local dy=(225*math.cos(r)-117*math.sin(r)+72*.75)*1.2
    right(-760+dx,-620+dy)
    check('raised claw selects its owner',h.cmd==c)
    right(-1490,-720)
    check('adjacent empty ground means move',h.cmd=='move' and at(h.dest,-1490,-720))
    check('HUD adjacent empty ground means',not has("锁定"))
    pick(c);advance(.12)
    die(c)
    check('target death does not end three-enemy encounter',view.stage=='fight' and has('剩余巨蝎 2 / 3') and #monsters()==2)
    check('HUD target death does not',not has("锁定3号"))
    pressKey('SPACE')
    check('dead target replaced by nearest living enemy',h.cmd==a)
    die(b)
    check('unrelated death leaves last lock active',view.stage=='fight' and h.cmd==a and has('剩余巨蝎 1 / 3'))
    check('HUD unrelated death leaves',has("锁定1号"))
    die(a)
    check('last death wins exactly once',view.stage=='win' and has('胜利') and h.cmd=='stop')
    pressKey('SPACE');pressKey('B');right(105,462)
    check('no post-win movement, construction or respawn',view.stage=='win' and #monsters()==0 and h.cmd=='stop' and not view.build)
    reset();start(1)
    a=spawn(1)[1]
    h.hp=0;die(a)
    check('simultaneous deaths lose',has('倒下') and view.stage~='win')
end
function cases.construction()
    reset();start(3)
    local enemies=spawn(3)
    local a,b=table.unpack(enemies)
    button(4);hit(a,h);advance(.2)
    check('can build while attacked, no invulnerability',view.build=='menu' and h.hp==302 and h.cmd~='move' and h.attacks==0)
    wx,wy=175,125
    click(W-161*hs,172*hs)
    hit(a,h);advance(.2)
    check('preview takes damage without retaliation',view.build=='preview' and h.hp==284 and h.attacks==0)
    place(175,125);hit(a,h);advance(.15)
    check('approach not replaced by retaliation',h.cmd=='move' and view.build=='work')
    arrive();advance(1)
    hit(a,h);advance(.16)
    check('construction not replaced by retaliation',h.cmd=='stop' and h.attacks==0 and view.build=='work')
    b.pos=P(175,125)
    advance(1.21)
    check('enemy walking into site before commit cancels it free',wall.count()==0 and countCells()==0 and wall.wood()==5 and view.build~='work')
    b.pos=b.start
    h.pos=P(-260,105)
    build('wall',175,125)
    h.pos=P(-260,105)
    advance(.25)
    for _,u in ipairs(enemies) do
        if u.start:get_y()==105 then
            check('in-flight chase reroutes after first wall',u.cmd=='move' and before(u,h)==0)
            route(u,h,'active combat new wall')
        end
    end
    reset();start(1)
    local m=spawn(1)[1]
    select('wall',175,125);place(175,125);arrive();advance(.62)
    die(m);advance(3)
    check('victory cancels unfinished construction',wall.count()==0 and countCells()==0 and wall.wood()==5 and not next(ghosts))
end
function cases.reset()
    changeTime(30)
    reset();start(3)
    to(started+preparation-.1);reset();advance(3)
    check('pre-spawn R kills old timer',living()==1 and view.stage=='ready')
    start(3);to(started+preparation+0.23)
    local old=monsters()
    assert(#old==3)
    reset();advance(1.6)
    for _,u in ipairs(old) do check('R removes old unit and pending pursuit',not u.exist and u.attacks==0) end
    start(3);build('wall',175,125);build('core',-325,-175)
    local stale=spawn(3)[1]
    local prior=h
    select('wall',175,275);place(175,275);arrive();advance(.8)
    reset();advance(3)
    emit('ET_UNIT_DIE',{__unit_id=stale.id,__unit=stale})
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=18,__source_unit=stale,__target_unit=prior,__unit_id=prior.id})
    advance(.3)
    check('no delayed construction, healing, death or attack',living()==1 and h.hp==320 and h.attacks==0 and wall.wood()==5 and view.stage=='ready' and countCells()==0 and not next(ghosts))
    for i=1,24 do
        key('R');key('KEY_3');key('SPACE');key('B');key('Q');left(175,125);key('R')
    end
    advance(32)
    check('24 rapid restarts drain old events',living()==1 and view.stage=='ready' and not view.build and wall.wood()==5 and countCells()==0 and not next(ghosts))
    start(1)
    local a=spawn(1)[1]
    check('one fresh attack after repeated restarts',a.attacks==1)
end
local function imageOnce(id)
    local found
    for _,n in ipairs(children) do
        if n.image==id and visible(n) then assert(not found,'duplicate image '..id);found=n end
    end
    return found
end
local function box(n,x,y,w,h)
    if not n or not visible(n) then return false end
    local a,b=bounds(n)
    return math.abs(a-x)<.1 and math.abs(b-y)<.1 and math.abs(n.w-w)<.1 and math.abs(n.h-h)<.1
end
function cases.console()
    local ids=require 'ui_images'
    local hp=ui['CommandHUD.hp_clip']
    local x=W/2-400*hs
    local function near(v,r) return math.abs(v-r)<.1 end
    check('adopted camera profile, 4200 fast and immediate center',distance==4200 and store.load().seq==10 and store.load().speed==3 and store.load().center_ms==0)
    check('borderless startup',windows[1]=='window_mode_full_screen')
    check('deck and status anchored',box(imageOnce(ids.deck),x,0,800*hs,142*hs) and box(imageOnce(ids.top),W/2-362*hs,1080-48*hs,724*hs,48*hs))
    check('minimap is real, deck and restart have margins',
        box(ui['GameHUD.mini_map.mini_map_o.mini_map_1'],0,0,202*hs,202*hs) and
        x>264*hs and x+800*hs<W-254*hs and box(imageOnce(ids.reset),W-254*hs,0,254*hs,91*hs))
    check('portrait and power, empty skills',imageOnce(ids.portrait).parent==ui['CommandHUD.portrait_clip']
        and has('48') and has(h:get_name()) and not ui['CommandHUD.block'].visible and not imageOnce(906203))
    check('health full and clipped',box(hp,x+187*hs,34*hs,356*hs,20*hs) and has('320 / 320') and imageOnce(ids.health_fill).parent==hp)
    page('off')
    map(-6000,5100);advance(.2)
    check('minimap clamp',at(focus,-3500,3500))
    pressKey('F1');pressKey('F1')
    check('double F1',at(focus,-260,105))
    map(1990,-1500);down('F1');advance(.23)
    check('no premature follow',at(focus,1990,-1500))
    advance(.42)
    check('long press to follow',at(focus,-260,105))
    up('F1');map(1223,-1350);advance(.5)
    check('release F1 restores free pan',at(focus,1223,-1350))
    middle('DOWN',0,0);middle('move',75,-100);middle('UP',75,-100)
    check('middle drag',at(focus,1148,-1250))
    map(0,3500);mouseY=.999;advance(.23)
    check('edge badge at boundary',has('镜头已到地图边界') and focus:get_y()==3500)
    mouseY=.001;advance(.13)
    check('reverse edge moves immediately',not has('镜头已到地图边界') and focus:get_y()<3500)
    mouseY=-.08;advance(.28)
    check('outside window disarms edge',cam.edgeReport():find('edge=window_exit'))
    mouseY=.5;advance(.2)
    page('camera')
    check('console at designated position',box(imageOnce(ids.panel),16*cs,1080-544*cs,564*cs,456*cs))
    local slider=press(cn(369,86));advance(.09)
    check('live preview, no writes on drag',distance==2550 and store.load().seq==10 and panel.captured)
    local fx,fy=focus:get_x(),focus:get_y()
    cursor(2,200);ground(310,105);map(1350,10);advance(.12)
    check('saturated drag suppresses move, minimap and edge',distance==900 and at(focus,fx,fy) and h.cmd~='move')
    release(slider)
    check('drag commits once on release',store.load().seq==11 and store.load().distance==900 and not panel.captured)
    tap(52,427)
    check('undo restores 4200',distance==4200 and store.load().seq==12)
    tap(510,139)
    local seq=store.load().seq
    tap(303,189)
    check('disabled speed unavailable',store.load().edge==0 and store.load().seq==seq and imageOnce(ids.rail).alpha==95)
    tap(510,139)
    check('restores fast profile on re-enable',store.load().edge==1 and store.load().speed==3)
    local title=press(cn(180,25));cursor(W,0);advance(.08)
    local ox,oy=bounds(imageOnce(ids.panel))
    check('title drag clamped',near(ox+564*cs,W) and oy>=271.9)
    key('ESCAPE');release(title)
    check('Escape restores panel position',box(imageOnce(ids.panel),16*cs,1080-544*cs,564*cs,456*cs))
    tap(477,25)
    check('collapse retains only title',panel.collapsed and imageOnce(ids.header) and not imageOnce(ids.panel))
    tap(477,25)
    tap(355,427);tap(355,427)
    check('manual window toggle back and forth',windows[2]=='full_screen' and windows[3]=='window_mode_full_screen')
    page('off');start(3)
    local g=spawn(3)
    pressKey('S');page('camera')
    local b=g[2]
    for _,pos in ipairs({{W/2,15},{25*hs,45*hs},{232*hs,44*hs},{W-26,42},{W/2,1060},{66*hs,1080-24*hs},{cn(300,200)}}) do
        cursor(table.unpack(pos));pick(b,true);ground(555,555);pick(b);advance(.04)
        check(('unswallowed UI blocks native + ground %.0f %.0f'):format(table.unpack(pos)),h.cmd=='stop' and h.attacks==0 and not b.outline)
    end
    cursor(100*hs,100*hs);map(1734,1489);advance(.06)
    check('minimap pans with panel open',at(focus,1734,1489))
    cursor(305*hs,38*hs);right(-380,210)
    check('visible field by minimap receives movement',h.cmd=='move' and at(h.dest,-380,210))
    page('off')
    pick(b,true);advance(.13)
    check('left selects, no attack or HP swap',b.outline and h.attacks==0 and has('320 / 320'))
    click(x+89*hs,60*hs)
    check('portrait restores hero, no camera move',not b.outline and at(focus,1734,1489))
    h.hp=160;advance(.18)
    check('half HP reflected',box(hp,x+187*hs,34*hs,178*hs,20*hs) and has('160 / 320'))
    die(h)
    check('zero HP hides bar',not hp.visible and has('0 / 320'))
    local w0,h0=width,height
    width,height=1440,900
    advance(.2)
    local sc=math.min(1080/941,width*1080/height/1672)
    check('post-loss resize keeps deck centered and restart aligned',box(imageOnce(ids.deck),width*540/height-400*sc,0,800*sc,142*sc)
        and box(imageOnce(ids.reset),width*1080/height-254*sc,0,254*sc,91*sc) and not hp.visible)
    width,height=w0,h0;advance(.2)
    button(5)
    check('HUD reset clears roster and restores HP',living()==1 and not h.exist and not b.exist and not imageOnce(906203) and has('320 / 320') and hp.visible)
end
local function disk()
    local seq,marks,body=0,nil,nil
    for i=1,2 do
        local fp=io.open(arg[9]..'/abyss_checklist_0333_'..i..'.txt','rb')
        if fp then
            local raw=fp:read('a');fp:close()
            local n,flags,data,tail=raw:match('^ABYSS0333 (%d+) ([012]+)\n(.-)END (%d+)\n$')
            assert(n and n==tail and #flags==6,raw)
            if tonumber(n)>seq then seq,marks,body=tonumber(n),flags,data end
        end
    end
    return marks,body
end
function cases.feedback()
    if not panel.open or panel.page~='list' then page('list') end
    check('separate 0333 feedback starts all pending',has('0/6') and not disk())
    for i=1,6 do listClick(i,false) end
    local marks,body=disk()
    check('six explicit failures save to 0333',marks=='222222' and has('6/6'))
    assert(body,nodeText())
    print('FEEDBACK',body)
    local rows=0
    for line in body:gmatch('[^\n]+') do
        rows=rows+1
        check('diagnostics '..rows,line:match('round=%d+') and line:match('stage=ready') and line:find('view='..width..'x'..height,1,true)
            and line:find('wood=5') and line:find('live=0') and not line:find('unavailable'))
    end
    check('six diagnostic records',rows==6)
    listClick(2,true);listClick(3,false)
    check('verdict replacement and withdrawal',disk()=='210222' and has('5/6'))
    page('camera')
    tap(515,86);key('KEY_3');key('R');key('B');key('SPACE');key('KEY_1');advance(.16)
    check('numeric entry consumes keys without restart or building',panel.typing() and h.exist and view.stage=='ready' and not view.build)
    key('ESCAPE')
    check('escape cancels numeric entry only',not panel.typing() and distance==4200 and panel.open)
    tap(513,86);key('KEY_3');key('KEY_4');key('KEY_5');key('KEY_3');key('BACKSPACE');key('NUM_6');key('NUM_ENTER')
    check('exact manual distance saved',distance==3456 and store.load().distance==3456)
    tap(515,86);key('KEY_2');key('R')
    check('R blocked while typing',panel.typing() and h.exist)
    button(5)
    check('mouse restart clears typing state',not h.exist and not panel.typing() and store.load().distance==3456)
    reset()
    page('list')
    check('same-version feedback and camera survive R',disk()=='210222' and has('5/6') and distance==3456)
    page('off')
    start(1);page('camera')
    tap(515,86);key('B');key('Q');key('R');key('M');key('SPACE');advance(.15)
    check('numeric edit during prep blocks all gameplay commands',view.stage=='prep' and not view.build and not view.aim and h.exist)
    key('ESCAPE');tap(488,427)
    check('panel restart clears active round',view.stage=='ready' and not h.exist and disk()=='210222')
end
function cases.edge()
    -- Regression: near the upper boundary, native movement may end 30cm short of a waypoint.
    -- Mirror across each axis. Use only live B/Q/T/left inputs and primary pursuit loop.
    for _,sx in ipairs({1,-1}) do for _,sy in ipairs({1,-1}) do
        reset();start(1)
        h.pos=P(1775*sx,3325*sy)
        map(2175*sx,3325*sy)
        build('wall',2175*sx,3325*sy)
        h.pos=P(1999*sx,3341*sy)
        to(started+preparation+0.26)
        local u=assert(monsters()[1])
        u.pos=P(2975*sx,3243*sy)
        to(started+preparation+1.28)
        local via=u.dest
        local reached=false
        for step=1,200 do
            local a=u.pos
            local target=u.cmd=='move' and u.dest or u.cmd==h and h.pos
            if target then
                local len=dist(a,target)
                local stop=u.cmd=='move' and 30 or 105
                if len<=stop+.001 and u.cmd==h then reached=before(u,h)==nil;break end
                if len>stop+.001 then
                    local dx,dy=target:get_x()-a:get_x(),target:get_y()-a:get_y()
                    local k=math.min(18,len-stop)/len
                    for i=1,6 do
                        local p=P(a:get_x()+dx*k*i/6,a:get_y()+dy*k*i/6)
                        assert(y3.ground.get_collision(p)==0,'edge path cut through occupied wall')
                        assert(math.abs(p:get_y())<=3500 and math.abs(p:get_x())<=3500)
                        u.pos=p
                    end
                end
            end
            advance(.05)
        end
        print(('EDGE sx=%d sy=%d first=%.2f,%.2f final=%.2f,%.2f reached=%s'):format(
            sx,sy,via and via:get_x() or 0,via and via:get_y() or 0,u.pos:get_x(),u.pos:get_y(),tostring(reached)))
        check('edge pursuit reaches contact despite early stop',reached)
    end end
end
function cases.detours()
    local function march(group,label)
        local reached={}
        local function step(u,i)
            if reached[i] then return end
            local a=u.pos
            local b=u.cmd=='move' and u.dest or u.cmd==h and h.pos
            if not b then return end
            local len=dist(a,b)
            local margin=u.cmd=='move' and 30 or 105
            if len<=margin+.001 then
                if u.cmd==h and before(u,h)==nil then reached[i]=true end
                return
            end
            local dx,dy=b:get_x()-a:get_x(),b:get_y()-a:get_y()
            local k=math.min(18,len-margin)/len
            for j=1,6 do
                local p=P(a:get_x()+dx*k*j/6,a:get_y()+dy*k*j/6)
                assert(y3.ground.get_collision(p)==0,'foldback crossed an occupied tile')
                u.pos=p
            end
        end
        for frame=1,210 do
            for i,u in ipairs(group) do step(u,i) end
            advance(.05)
            if #reached==#group and reached[1] and (#group==1 or reached[2]) then break end
        end
        for i,u in ipairs(group) do
            local route={}
            for _,order in ipairs(u.issued) do
                if order.kind=='walk' and #route<12 then
                    route[#route+1]=('%.0f,%.0f'):format(order.dest:get_x(),order.dest:get_y())
                end
            end
            print('DETOUR',label,i,table.concat(route,' -> '),'reached',not not reached[i],'orders',#u.issued)
            check('no waypoint oscillation '..label..' '..i,reached[i] and #u.issued<30)
        end
    end
    reset();start(1)
    h.pos=P(-3100,3325);map(-2725,3325)
    build('wall',-2725,3325)
    h.pos=P(-2857,3479)
    to(started+10.2)
    local first=assert(monsters()[1])
    first.pos=P(-2238,3170)
    to(started+11.29)
    march({first},'upper edge')
    reset();changeTime(60);start(3)
    for _,p in ipairs({{175,-175},{175,425},{-25,-325},{425,275},{475,-125}}) do
        h.pos=P(-260,105)
        build('wall',p[1],p[2])
    end
    h.pos=P(-260,105)
    march(spawn(3),'five walls')
end
function cases.restart()
    local flags=table.concat(require('checklist').marks)
    print('REOPEN',flags)
    check('second process restores settings and list',distance==3456 and has('5/6') and flags=='210222')
end
function cases.recover()
    local flags=table.concat(require('checklist').marks)
    print('REOPEN',flags)
    check('damaged latest record falls back to valid previous',distance==3456 and has('6/6') and flags=='212222')
end
function cases.pressure()
    -- Simultaneous motion at editor speed 2.1 m/s without native separation, attack rolls or physics.
    changeTime(30)
    for _,sign in ipairs({-1,1}) do
        reset();start(3)
        build('core',-525,125)
        for i=0,2 do build('wall',175,125+sign*150*i) end
        h.pos=P(-260,105)
        local g=spawn(3)
        local times={}
        for i=1,240 do
            local all=true
            for j,u in ipairs(g) do
                if not times[j] then
                    all=false
                    local a=u.pos
                    local b=u.cmd=='move' and u.dest or u.cmd==h and h.pos
                    if b then
                        local d=dist(a,b)
                        if u.cmd==h and d<=110 then
                            times[j]=now-spawned
                            check('simultaneous arrival open line '..j,before(u,h)==nil and u:get_id()~=h:get_id())
                            hit(u,h)
                        elseif d>0 then
                            local step=math.min(1,8.4/d)
                            local pos=step==1 and b or P(a:get_x()+(b:get_x()-a:get_x())*step,a:get_y()+(b:get_y()-a:get_y())*step)
                            assert(y3.ground.get_collision(pos)==0,'group motion crossed a blocked cell')
                            u.pos=pos
                        end
                    end
                end
            end
            advance(.04)
            if all then break end
        end
        check('all 3 close to 110 cm, no isolated straggler '..sign,times[1] and times[2] and times[3] and h.hp<320 and h.hp>=266)
        print('PARALLEL',sign,'synthetic arrivals seconds',times[1],times[2],times[3],'HP',h.hp)
        check('real telemetry recorded damage and routes',any_log('INCOMING') and any_log('heal_between=') and any_log('PATH round='))
    end
end
function cases.adversarial()
    reset();start(1)
    GameAPI.create_model_on_point=preview
    modelFault='nil'
    select('core',-525,125);place(-525,125)
    check('missing core model still allows nearby construction',view.build=='work' and wall.wood()==3 and tostring(wall.status()):find('施工'))
    pressKey('S')
    local created,removed=0,0
    function GameAPI.create_model_in_scene(key,p,yaw)
        created=created+1
        return createModel(key,p,yaw)
    end
    function GameAPI.destroy_model_in_scene(obj)
        removed=removed+1
        GameAPI.delete_model_entity(obj)
    end
    build('core',-525,125)
    reset()
    check('secondary SDK creation paired with its own destructor',created>0 and created==removed and not next(ghosts))
    modelFault=nil
    GameAPI.create_model_on_point=createModel
    GameAPI.create_model_in_scene=nil
    GameAPI.destroy_model_in_scene=nil
    start(3)
    select('wall',175,125)
    pick(h,true);wx,wy=-425,625;advance(.13)
    check('unit-only mouse event uses initial ground coordinate',h.cmd=='move' and at(h.dest,-60,125))
    pressKey('S')
    select('wall',175,125)
    left(175,125);cursor(W/2,15);wx,wy=675,475;advance(.14)
    check('cursor entering HUD after click does not discard placement',h.cmd=='move' and at(h.dest,-60,125))
    cursor(W/2,540);pressKey('S')
    select('wall',175,125)
    place(175,125);arrive()
    h.pos=P(h.dest:get_x()+65,h.dest:get_y())
    advance(2.15)
    check('displacement cancels active work',view.build~='work' and countCells()==0 and wall.wood()==5)
    if view.build then pressKey('S') end
    h.pos=P(-260,105)
    local g=spawn(3)
    local a=g[1]
    a.cmd='stop';advance(1.46)
    check('restores dropped long-range pursuit',a.cmd==h)
    a.pos=P(-180,105)
    local strikes=a.attacks
    advance(2.2)
    check('does not interrupt close attack with repeated commands',a.attacks==strikes)
    a.pos=a.start
    emit('ET_UNIT_BE_HURT_COMPLETE',{__damage=0,__source_unit=a,__target_unit=h,__unit_id=h.id})
    advance(.3)
    check('zero damage no first-hit, no retaliation',not has('首次受击') and h.attacks==0)
    build('wall',175,125)
    build('wall',175,275)
    build('wall',175,-25)
    h.pos=P(-260,105);advance(.27)
    check('route updated after extending both ends',a.cmd=='move' and (a.dest:get_y()>350 or a.dest:get_y()<-100))
    route(a,h,'active pursuit through two changes')
    h.pos=P(-260,105)
    right(175,125)
    check('wall click moves to reachable side',h.cmd=='move' and h.dest:get_x()<100 and y3.ground.get_collision(h.dest)==0)
    pressKey('S')
    pick(g[2]);advance(.17)
    pressKey('S');advance(.3)
    check('manual stop clears active pursuit route',h.cmd=='stop')
    reset();start(3)
    to(started+preparation-1.2)
    select('wall',175,125);place(175,125);arrive()
    advance(2.23)
    check('prep-to-fight transition preserves construction',view.stage=='fight' and #monsters()==3 and wall.count()==1 and wall.wood()==4)
end
function cases.fieldlog()
    -- Recorded 0330 native exception, hero positions and click coordinates, no in-game commands run.
    local failure="error during Python call: AttributeError: 'BlackBoxClient' object has no attribute 'model_entity_controller'"
    local attempts={0,0}
    GameAPI.create_model_on_point=function() attempts[1]=attempts[1]+1;error(failure) end
    GameAPI.create_model_in_scene=function() attempts[2]=attempts[2]+1;error(failure) end
    GameAPI.destroy_model_in_scene=function()error('nothing created')end
    reset();start(3)
    h.pos=P(-382,-124)
    select('wall',34.7,-570)
    place(34.7,-570)
    check('round 1 first legal wall pays on confirmation',wall.wood()==4 and view.build=='work')
    arrive();advance(2.25)
    check('round 1 first legal wall is solid',footprint(25,-575) and wall.wood()==4 and wall.count()==1)
    h.pos=P(-307,-165)
    select('wall',-210.3,-634)
    pressKey('T')
    place(-210.3,-634)
    print('REPLAY',1,'second wall',view.build,wall.status(),wall.wood())
    check('formerly refused free point accepted and charged',view.build=='work' and wall.wood()==3)
    if view.build=='work' then
        arrive();advance(2.18)
        local n,b=living(520002)
        check('independent wall at expected center and yaw',n==2 and at(b.pos,-225,-625) and b.yaw==0 and footprint(-225,-625))
    end
    reset();start(1)
    select('core',-525,125);place(-525,125)
    print('REPLAY','core',view.build,wall.status(),wall.wood(),'primary',attempts[1],'secondary',attempts[2])
    check('core fallback accepts confirmation for 2 wood',wall.wood()==3 and view.build=='work')
    if view.build=='work' then
        pressKey('S');advance(.3)
        check('core fallback cancellation refunds full 2 wood',wall.wood()==5 and countCells()==0 and wall.count('core')==0)
        select('core',-525,125);place(-525,125)
        arrive();advance(2.25)
        check('fallback core persists with no collision',wall.wood()==3 and wall.count('core')==1 and countCells()==0)
        print('CORE_INDICATOR',nodeText())
        check('fallback core visibly identified',has('治疗') or has('核心') or has('✚') or has('＋') or living()>1)
        h.hp=252
        local m=spawn(1)[1]
        check('fallback core heals 4 HP on first second',h.hp==256 and wall.nearCore(h) and countCells()==0)
        die(m);advance(1.3)
        check('no fallback healing after result',h.hp==256)
    end
    reset()
    check('core and all ephemeral markers removed',wall.count('core')==0 and not has('治疗核心') and living()==1)
end
function cases.hover()
    reset();start(3)
    local g=spawn(3)
    local a,b,c=table.unpack(g)
    a.pos=P(125,125);b.pos=P(575,-425);c.pos=P(-700,-430)
    local function aim(x,y)
        wx,wy=x,y
        cursor(W*.55,510)
        advance(.19)
    end
    local function red(u)
        return u.outline and u.rgb and u.rgb[1]>180 and u.rgb[2]<150 and u.rgb[3]<150
    end
    local function prompt()
        local label,ring,cross
        for _,node in ipairs(children) do
            if visible(node) and node.text and node.red and node.red>180 and not node.intercepts then
                if node.text:gsub(' ',''):find('右键攻击') then label=node end
                if node.text=='○' and node.green<160 then ring=node end
                if node.text=='十' and node.green<160 then cross=node end
            end
        end
        return label and ring and cross and math.abs(ring.x-cross.x)<1 and math.abs(label.y-cross.y)<40
    end
    aim(125,125)
    check('red body hover and noninteractive prompt without command',red(a) and prompt() and h.attacks==0)
    aim(575,-425)
    check('moving hover unhighlights previous body',not red(a) and red(b) and prompt() and h.attacks==0)
    local r=math.rad(c.yaw)
    local dx=(225*math.sin(r)+117*math.cos(r))*1.2
    local dy=(225*math.cos(r)-117*math.sin(r)+72*.75)*1.2
    aim(-700+dx,-430+dy)
    check('projected claw points to third monster',red(c) and prompt() and not red(b))
    right(-700+dx,-430+dy)
    check('hover and click choose same claw target',h.cmd==c)
    pressKey('S')
    aim(1800,1430)
    check('no prompt on empty ground',not prompt())
    aim(575,-425)
    pressKey('M');advance(.18)
    check('explicit movement hides attack affordance',not prompt())
    pressKey('M')
    pressKey('B');advance(.17)
    print('HOVER_MODE','menu',not not prompt(),view.build)
    check('menu explains right attack',has('右键点怪攻击'))
    check('combat menu shows actionable attack prompt',prompt() and red(b) and view.build=='menu')
    pressKey('M');advance(.17)
    check('menu M hides attack prompt',not prompt() and view.aim)
    pressKey('M');pressKey('Q');advance(.17)
    print('HOVER_MODE','preview',not not prompt(),view.build)
    check('preview explains right attack',has('右键点怪攻击'))
    check('wall preview shows actionable attack prompt',prompt() and red(b) and view.build=='preview')
    cursor(W-161*hs,172*hs);advance(.18)
    check('wall list hides attack prompt under cursor',not prompt())
    aim(575,-425)
    pressKey('M');advance(.17)
    check('preview explicit movement hides prompt',not prompt() and view.aim)
    pressKey('M');advance(.17)
    check('cancel M resumes preview hint',prompt() and view.build=='preview')
    pick(b);advance(.16)
    check('preview right attack triggers visibly indicated enemy',not view.build and h.cmd==b and wall.wood()==5)
    check('fight hints target switching',has('右键换怪') and has('锁定2号'))
    pressKey('B');aim(125,125);pick(a);advance(.16)
    check('menu right attack triggers selected enemy',not view.build and h.cmd==a and wall.wood()==5)
    select('wall',-625,125);place(-625,125)
    aim(575,-425)
    check('approach to paid wall hides attack prompt',view.build=='work' and not prompt() and wall.wood()==4)
    arrive();aim(575,-425)
    print('HOVER_MODE','paid',not not prompt(),view.build)
    check('paid construction hides attack prompt',view.build=='work' and not prompt() and wall.wood()==4)
    check('paid construction explains cancellation',has('右键取消退木') and has('B 取消'))
    pressKey('S');page('camera');cursor(cn(235,137));wx,wy=575,-425;advance(.25)
    check('panel under pointer hides attack prompt',not prompt())
    page('off');aim(575,-425)
    check('hover resumes over field',prompt() and red(b))
    local n=h.attacks
    ground(575,-425);pick(a);advance(.11)
    check('native picked unit beats ground/hover once',h.cmd==a and h.attacks==n+1)
    pressKey('S');aim(575,-425);die(b)
    check('dead unit removes hint immediately',not prompt())
    aim(125,125)
    reset();advance(.23)
    check('no hover survives R',not prompt())
end
function cases.tune_restart()
    local T=require 'tune'
    check('fresh process restores both tuning values',T.delay()==45 and T.seconds()==5)
    check('camera preferences independent of tuning',distance==4200 and store.load().seq==10)
end
function cases.tune_recover()
    local T=require 'tune'
    check('damaged timing file falls back to previous 45 / 0.5',T.delay()==45 and T.seconds()==.5)
    check('timing fails independently of camera and F7',distance==4200 and store.load().seq==10 and not disk())
end
function cases.first_restart()
    local T=require 'tune'
    check('first play F7 marks restored only from active session version',disk()=='111111' and has('6 / 6'))
    check('fresh session reopens 1s construction and unchanged zero delay',T.delay()==0 and T.seconds()==1 and h.hp==320 and wall.wood()==5)
    check('prior first session world did not persist',view.stage=='ready' and #monsters()==0 and countCells()==0 and not view.build)
end
function cases.spill()
    reset();start(1)
    nativeEdge=true
    priorBlock={x=75,y=125}
    build('wall',175,125)
    check('simulated native adjacent block exists',y3.ground.get_collision(P(175,225))==1)
    select('wall',25,125)
    h.pos=P(-500,0)
    place(25,125)
    check('pre-existing external terrain blockage cannot be overridden',view.build=='preview' and wall.wood()==4 and countCells()==9)
    pressKey('S')
    build('wall',175,275)
    check('new per-unit edge can be joined despite adjacent blockage',footprint(175,125) and footprint(175,275) and countCells()==18 and wall.count()==2)
    reset()
    check('unit removal drops native spill but preserves prior terrain',y3.ground.get_collision(P(175,225))==0 and y3.ground.get_collision(P(75,125))==1)
end
function cases.reschedule()
    local T=require 'tune'
    reset();changeTime(60);start(3)
    select('wall',175,125);place(175,125);arrive()
    tunePage();tap(196+37*9,264);page('off')
    advance(2.4)
    check('raising duration while working delays completion',view.build=='work' and wall.count()==0 and wall.wood()==4)
    tunePage()
    local slider=press(cn(196,264))
    advance(.14)
    check('drag preview does not shorten job prematurely',T.seconds()==5 and wall.count()==0)
    key('ESCAPE');release(slider)
    check('Esc leaves construction duration and charge alone',T.seconds()==5 and wall.wood()==4 and wall.count()==0)
    tap(196,264);advance(.25)
    check('shortening duration uses existing time and charges once',T.seconds()==.5 and wall.count()==1 and wall.wood()==4)
    tap(200+41*8,170)
    check('changing duration never forced a wave',view.stage=='prep' and #monsters()==0)
    tap(485,322);advance(.28)
    check('immediate button after work starts one correct group',view.stage=='fight' and #monsters()==3)
    tap(200,170);advance(.27)
    check('delay changed during fight cannot duplicate wave',living(520020)==3)
    reset()
    pressKey('SPACE');advance(.17)
    check('next round uses changed zero delay',#monsters()==3 and view.stage=='fight')
end
function cases.tuning()
    local T=require 'tune'
    check('zero preparation, 2s construction by default',T.delay()==0 and T.seconds()==2)
    reset();tunePage()
    pressKey('KEY_2');tap(485,322)
    check('immediate arrival active before start',view.stage=='fight' and #monsters()==2)
    reset();tunePage()
    for i,value in ipairs({0,3,5,10,15,20,30,45,60}) do
        tap(200+41*(i-1),170)
        check('prep setting '..value,T.delay()==value and view.stage=='ready')
    end
    for i=0,9 do
        tap(196+37*i,264)
        check('construction setting '..(i+1)*.5,T.seconds()==(i+1)*.5)
    end
    tap(63,427)
    check('tuning own undo leaves camera intact',T.seconds()==4.5 and distance==4200 and store.load().seq==10)
    tap(493,367)
    check('restore defaults',T.delay()==0 and T.seconds()==2)
    tap(323,170)
    pressKey('KEY_3');pressKey('SPACE')
    advance(3.21)
    local slider=press(cn(200,170));advance(.2)
    check('dragging past time does not release early',view.stage=='prep' and #monsters()==0)
    cursor(cn(200+41,170));advance(.13);release(slider)
    check('chosen total delay already passed triggers immediate wave',view.stage=='fight' and #monsters()==3)
    tap(485,322)
    check('cannot duplicate active wave',#monsters()==3 and living(520020)==3)
    reset();changeTime(60)
    start(1);tunePage();tap(485,322)
    check('one-click arrival acts during prep',view.stage=='fight' and #monsters()==1)
    reset();changeTime(0)
    pressKey('KEY_3');pressKey('SPACE');advance(.18)
    check('zero preparation starts fight immediately',view.stage=='fight' and #monsters()==3)
    reset();changeTime(45)
    tunePage();tap(196,264);page('off')
    check('short work setting retained',T.seconds()==.5)
    start(1);select('wall',175,125);place(175,125);arrive();advance(.26)
    check('half-second construction not instant',wall.count()==0 and wall.wood()==4)
    advance(.38)
    check('half-second timing applies to actual wall',wall.count()==1 and footprint(175,125))
    tunePage();tap(196+37*9,264);page('off')
    select('core',-525,125);place(-525,125);arrive();advance(4.65)
    check('long work not finished early',wall.count('core')==0 and wall.wood()==2)
    advance(.6)
    check('5s applies to core',wall.count('core')==1 and wall.wood()==2)
    reset()
    check('R preserves timings without preserving buildings',T.delay()==45 and T.seconds()==5 and wall.wood()==5)
end
function cases.free()
    reset();changeTime(60);start(3)
    for i,pos in ipairs({{175,125},{525,-375},{325,125},{325,275},{-625,475}}) do
        build('wall',pos[1],pos[2],i%2==0)
        local _,u=living(520002)
        check('independent pose '..i,u.yaw==(i%2==0 and 0 or 90))
    end
    check('all five arbitrary footprints retained',countCells()==45 and wall.count()==5 and wall.wood()==0)
    check('clear gap between distinct walls',wall.lineClear(P(-400,-175),P(780,-175)))
    check('horizontal and vertical strikes intersect their own walls',not wall.lineClear(P(-400,125),P(780,125)) and not wall.lineClear(P(525,-725),P(525,-150)))
    h.pos=P(-260,105)
    local g=spawn(3)
    for i,u in ipairs(g) do route(u,h,'free placement chase '..i) end
    reset();start(1)
    select('wall',175,125);place(175,125)
    check('immediate pay reflected in HUD',wall.wood()==4 and has('4 木'))
    place(175,125)
    check('double-click no repeat charge',wall.wood()==4)
    pressKey('B');pressKey('S');advance(2.4)
    check('cancel never double-refunds',wall.wood()==5 and has('5 木') and wall.count()==0)
end
local function amount(n)
    click(W/2+(115+(n-1)*55)*hs,1080-23*hs)
end
local function countIs(n)
    return view.info.total==n and require('tune').count()==n and has('东侧 '..n..' 只巨蝎')
end
local function stepTime(step)
    click(W-(step==1 and 36 or 286)*hs,315*hs)
end
local function row(kind)
    click(W-161*hs,(kind=='wall' and 172 or 228)*hs)
end
function cases.prebuild()
    local T=require 'tune'
    check('fresh start shows F7 with no wave and zero wait',view.stage=='ready' and T.delay()==0 and panel.open and panel.page=='list' and #monsters()==0)
    pressKey('B')
    check('B opens construction without closing F7',view.build=='menu' and has('建造列表') and has('施工时长 2 秒') and panel.open and panel.page=='list')
    stepTime(-1)
    check('first minus is visible, clickable and one step',T.seconds()==1.5 and has('施工时长 1.5 秒') and view.build=='menu' and h.cmd~='move')
    row('wall')
    check('first wall selection keeps list visible',view.build=='preview' and wall.kind()=='wall' and has('建造列表') and wall.wood()==5)
    cursor(cn(221,193));place(175,125)
    check('opening F7 blocks unswallowed click',view.build=='preview' and wall.wood()==5)
    cursor(W/2,540)
    stepTime(1)
    check('second plus changes value while retaining preview',T.seconds()==2 and view.build=='preview' and wall.wood()==5)
    page('tune')
    check('F8 opens settings directly',panel.page=='tune' and has('施工时长') and has('立即来敌') and has('巨蝎数量') and has('来敌等待'))
    stepTime(-1)
    check('B decrement changes live F8',T.seconds()==1.5 and has('施工时长 1.5 秒') and panel.page=='tune')
    tap(196+37,264)
    check('F8 updates live B',T.seconds()==1 and has('施工时长 1 秒') and view.build=='preview')
    page('off');place(175,125)
    check('pre-start valid wall pays once',view.build=='work' and wall.wood()==4 and h.cmd=='move' and has('建造列表'))
    arrive();advance(.73)
    check('one second wall still working',wall.count()==0 and view.build=='work' and has('已扣 1 木'))
    advance(.45)
    check('one second wall resumes preview',wall.count()==1 and footprint(175,125) and view.build=='preview' and has('建造列表'))
    advance(75.5)
    check('no automatic wave even after max countdown duration',#monsters()==0 and view.stage=='ready' and view.info.elapsed==0 and wall.wood()==4 and view.build=='preview')
    print('PREBUILD','elapsed',now,'stage',view.stage,'walls',wall.count(),'wood',wall.wood(),'monsters',#monsters(),'build',view.build)
    pressKey('B')
    right(-650,-505)
    check('free ground movement before start',not view.build and h.cmd=='move' and at(h.dest,-650,-505))
    h.pos=h.dest;advance(.3)
    check('movement completes before start',view.order=='idle')
    pressKey('B');pressKey('M');place(-260,105)
    check('M plus left moves with menu intact',view.build=='menu' and has('建造列表') and not view.aim and h.cmd=='move' and at(h.dest,-260,105))
    h.pos=h.dest;advance(.2)
    row('wall');pressKey('M');place(-525,525)
    check('M plus left moves while previewing',view.build=='preview' and has('建造列表') and not view.aim and h.cmd=='move' and at(h.dest,-525,525) and wall.wood()==4)
    h.pos=h.dest;advance(.2)
    pressKey('KEY_2');pressKey('SPACE')
    check('space releases 2 immediately with same wall and preview',#monsters()==2 and view.stage=='fight' and wall.count()==1 and view.build=='preview')
    reset()
    check('restart during preview retains count and seconds',countIs(2) and T.seconds()==1 and #monsters()==0)
end
function cases.waves()
    local T=require 'tune'
    reset()
    for _,prefix in ipairs({'KEY_','NUM_'}) do
        for n=1,5 do
            pressKey(prefix..n)
            check('ready selection '..prefix..n,countIs(n))
        end
    end
    for n=1,5 do
        pressKey('KEY_'..(n==3 and 2 or 3))
        amount(n)
        check('HUD overrides previous choice '..n,countIs(n))
        print('HUD_SELECT',n,view.info.total,T.count(),view.stage)
        button(2)
        check('HUD triggers correct immediate wave '..n,view.stage=='fight' and #monsters()==n and living(520020)==n)
        local ys={105,325,-115,545,-335}
        for i,u in ipairs(monsters()) do check('immediate fixed entry '..n..'.'..i,at(u.start,940,ys[i])) end
        pressKey('KEY_'..((n%5)+1))
        check('number keys do not mutate fight roster '..n,T.count()==n and view.info.total==n and #monsters()==n)
        reset()
        check('R retains exact selection '..n,countIs(n))
    end
    pressKey('KEY_3');page('tune')
    for _,i in ipairs({2,1,4,3,5}) do
        tap(290+56*(i-1),78)
        check('F8 choice reflected in full HUD '..i,countIs(i) and has('已选 '..i..' 只'))
    end
    tap(528,170)
    check('selected long delay before release',T.delay()==60 and #monsters()==0)
    check('positive wait explains countdown in HUD and F8',has('空格开始倒计时') and has('空格计时') and has('再按立即开打') and not has('可先建造 · 空格放怪'))
    tap(485,322)
    check('ready F8 immediate bypasses long delay',view.stage=='fight' and #monsters()==5 and T.delay()==60)
    tap(290,78);tap(485,322)
    check('F8 cannot change active wave or duplicate it',#monsters()==5 and living(520020)==5 and T.count()==5)
    reset();pressKey('SPACE');advance(.85)
    check('first space starts long countdown',view.stage=='prep' and #monsters()==0 and T.delay()==60 and view.info.eta>58)
    for n=1,5 do
        pressKey('NUM_'..n)
        check('prep key choice '..n,countIs(n))
        amount(n%5+1)
        check('prep HUD choice '..n,countIs(n%5+1))
    end
    page('tune');tap(346,78)
    check('prep F8 sets 2',countIs(2) and has('已选 2 只'))
    pressKey('SPACE')
    check('second space ends countdown with latest count',view.stage=='fight' and #monsters()==2 and T.delay()==60)
    advance(61)
    check('skipped timer cannot release second wave',#monsters()==2 and living(520020)==2)
    reset();amount(3);pressKey('SPACE');advance(.2);amount(4);button(2)
    check('HUD skip respects changed countdown group',view.stage=='fight' and #monsters()==4)
    reset();changeTime(3);pressKey('SPACE');advance(2.2);amount(2)
    check('last second count change preserves countdown',view.stage=='prep' and view.info.eta<1)
    advance(.85)
    check('natural arrival uses final count',view.stage=='fight' and #monsters()==2)
end
function cases.late()
    reset();pressKey('KEY_3');pressKey('SPACE');advance(1.2)
    local a,b,c=table.unpack(monsters())
    h.pos=P(419,37);a.pos=P(613,66);b.pos=P(556,178);c.pos=P(586,-71)
    pick(a);advance(.12)
    check('pre-switch hit legal',h.cmd==a and before(h,a)==nil)
    pick(b);ground(613,66);advance(.005)
    local mid=before(h,a)
    print('SWITCH_EDGE','5ms','oldDamage',mid or 48,'issuedSecond',h.cmd==b)
    check('input already queued cannot still hurt former target',mid==0)
    advance(.1)
    check('authoritative switch after ground conflict',h.cmd==b and before(h,a)==0 and before(h,b)==nil)
    local expected=h.attacks
    for i=1,5 do pick(b);advance(.115) end
    check('same target reissues do not restart attack',h.cmd==b and h.attacks==expected and before(h,b)==nil)
    pick(a);ground(613,66,true);advance(.08)
    check('swallowed click keeps previous attack',h.cmd==b and before(h,b)==nil and before(h,a)==0)
    pick(a,true);advance(.08)
    check('selection alone cannot swap active hit recipient',h.cmd==b and before(h,a)==0 and before(h,b)==nil)
    pick(c);advance(.04)
    check('third attacker supersedes both previously clicked and selected',h.cmd==c and before(h,c)==nil and before(h,b)==0 and before(h,a)==0)
    die(b);advance(.4)
    check('intervening death does not steal new lock',h.cmd==c and before(h,a)==0 and before(h,c)==nil)
    right(-1600,-1600)
    check('move interrupts all old hits',h.cmd=='move' and before(h,c)==0)
    pick(c);advance(.12)
    pressKey('B');check('building overrides imminent hit',before(h,c)==0)
    pressKey('S');pressKey('R')
    check('reset does not leave queued hit effects',#monsters()==0 and view.stage=='ready')
end
function cases.continuous()
    reset()
    local T=require 'tune'
    button(4);row('wall')
    row('core')
    check('switch to core from preview without closing',view.build=='preview' and wall.kind()=='core' and has('建造列表') and wall.wood()==5)
    pressKey('Q')
    check('Q from core restores wall preview',view.build=='preview' and wall.kind()=='wall' and has('建造列表'))
    pressKey('E');row('wall');pressKey('T')
    check('E then wall row permits rotation without payment',view.build=='preview' and wall.kind()=='wall' and wall.yaw()==0 and wall.wood()==5)
    for i=1,4 do stepTime(-1) end
    check('minimum time clamps in preview',T.seconds()==.5 and wall.wood()==5 and has('施工时长 0.5 秒'))
    for i,coords in ipairs({{175,125},{525,-375},{325,125},{325,275},{-625,475}}) do
        local x,y=table.unpack(coords)
        wx,wy=x,y;advance(.15)
        local expected=i<3 and 0 or 90
        if i==3 then pressKey('T') end
        check('next preview before click '..i,view.build=='preview' and ghost(134268084,x,y,expected) and grid(x,y,true) and has('建造列表'))
        place(x,y)
        check('one click and charge '..i,view.build=='work' and wall.wood()==5-i and has('建造列表'))
        if i==1 then
            row('core');pressKey('E');pressKey('T')
            check('cannot replace paid work',view.build=='work' and wall.kind()=='wall' and wall.wood()==4)
        end
        arrive();advance(.69)
        local n,u=living(520002)
        print('CHAIN',i,'charged',5-wall.wood(),'walls',wall.count(),'mode',view.build,'yaw',u and u.yaw,'cells',countCells())
        check('continuous work committed once '..i,n==i and at(u.pos,x,y) and u.yaw==expected and wall.wood()==5-i and countCells()==9*i)
        if i<5 then
            check('continuous preview repeats orientation '..i,view.build=='preview' and wall.yaw()==expected and has('建造列表'))
            place(x,y)
            check('duplicate rejected without losing preview '..i,view.build=='preview' and wall.wood()==5-i and countCells()==9*i)
        end
    end
    check('exhaustion never offers a ghost sixth wall',view.build~='preview' and wall.count()==5 and wall.wood()==0 and not next(ghosts))
    reset();button(4)
    for i=1,11 do stepTime(1) end
    check('maximum time clamps in menu',T.seconds()==5 and has('施工时长 5 秒'))
    row('wall');place(175,125);arrive();advance(.4)
    for i=1,5 do stepTime(-1) end
    check('B menu changes duration during work with original charge',T.seconds()==2.5 and view.build=='work' and wall.wood()==4 and has('施工时长 2.5 秒'))
    advance(1.62)
    check('shorter time finishes from original start',view.build=='preview' and wall.wood()==4 and wall.count()==1)
    for _,cancel in ipairs({'B','S','RIGHT'}) do
        if not view.build then select('wall',325,125) end
        if cancel=='RIGHT' then right(-900,900) else pressKey(cancel) end
        check('preview cancellation '..cancel,not view.build and wall.count()==1 and wall.wood()==4 and not next(ghosts))
    end
end
function cases.mixed()
    for _,trigger in ipairs({'SPACE','HUD','F8','SKIP'}) do
        reset();amount(2)
        if trigger=='SKIP' then changeTime(45);pressKey('SPACE') end
        select('wall',175,125);place(175,125)
        if trigger=='F8' or trigger=='SPACE' then arrive();advance(.35) end
        local priorCommand,priorDest=h.cmd,h.dest
        if trigger=='F8' then page('tune');tap(485,322);page('off')
        elseif trigger=='HUD' then button(2)
        else pressKey('SPACE') end
        check('release preserves walk/work exactly '..trigger,#monsters()==2 and view.stage=='fight' and view.build=='work' and wall.wood()==4 and h.cmd==priorCommand and h.dest==priorDest)
        local a,b=table.unpack(monsters())
        if h.cmd=='move' then arrive() end
        advance(2.25)
        check('surviving work finalizes and reopens '..trigger,wall.count()==1 and wall.wood()==4 and view.build=='preview' and has('建造列表'))
        b.pos=P(-165,-65);a.pos=P(-265,110)
        pick(b);ground(-265,110);advance(.12)
        check('right enemy in continuous preview attacks without spending '..trigger,not view.build and h.cmd==b and before(h,a)==0 and before(h,b)==nil and wall.wood()==4)
        pick(a);advance(.12)
        check('same-frame switching after auto preview '..trigger,h.cmd==a and before(h,b)==0)
        select('wall',525,-375);place(525,-375)
        local n=h.attacks
        pick(b);advance(.13)
        check('right enemy during paid work refunds without attack '..trigger,not view.build and wall.wood()==4 and wall.count()==1 and h.cmd~=b and h.attacks==n)
        if trigger=='SKIP' then changeTime(0) end
    end
end
-- One fresh player session. No helper reset, no direct unit relocation, no timers
-- started by calling game internals. Native movement is integrated only from issued commands.
function cases.first_session()
    local T=require 'tune'
    local function snap(action)
        print('SESSION',action,('t=%.3f stage=%s panel=%s mode=%s walls=%d wood=%d amount=%d live=%d seconds=%g hp=%d'):format(
            now,view.stage,panel.open and panel.page or 'closed',tostring(view.build),wall.count(),wall.wood(),T.count(),#monsters(),T.seconds(),h.hp))
    end
    local function point(x,y)
        local sx,sy=y3.game.world_pos_to_camera_pos(P(x,y))
        sx,sy=sx*1080/height,sy*1080/height
        assert(sx>0 and sy>0 and sx<W and sy<1080 and not locate(sx,sy),'click is not on visible ground')
        wx,wy=x,y;cursor(sx,sy);advance(.135)
        print('SCREEN',x,y,'underlyingUI',locate(sx,sy)~=nil,'px',math.floor(sx*height/1080),math.floor(sy*height/1080))
    end
    local hero=h
    check('first display includes F7 questions and default HUD shortcuts',
        panel.open and panel.page=='list' and has('0 / 6') and has('可先建造') and has('空格放怪') and has('B 建造')
        and has('F8') and has('来敌等待 0 秒') and view.stage=='ready' and #monsters()==0 and not disk())
    for i,id in ipairs({'before','duration','chain','amount','switch','again'}) do
        local row=require('checklist').items[i]
        check('visible question plus expectation '..id,row[1]==id and has(row[2]) and has(row[3]))
    end
    snap('entry')
    pressKey('B');row('wall')
    check('B and wall from initial checklist leave both panels available',has('建造列表') and has('施工时长 2 秒') and view.build=='preview' and wall.kind()=='wall')
    listClick(1,true)
    stepTime(-1)
    check('B minus changes seconds without placing a wall',T.seconds()==1.5 and has('施工时长 1.5 秒') and wall.wood()==5 and view.build=='preview')
    pressKey('F8')
    check('direct F8 shows duration, count and immediate action',panel.open and panel.page=='tune' and has('施工时长') and has('巨蝎数量') and has('立即来敌'))
    tap(233,264)
    check('F8 updates B to one second without spending',T.seconds()==1 and has('施工时长 1 秒') and wall.wood()==5)
    pressKey('F7');listClick(2,true)
    check('return to F7 preserves wall mode',panel.open and panel.page=='list' and view.build=='preview' and has('建造列表'))
    pressKey('T')
    snap('adjusted')
    for i,x in ipairs({75,325}) do
        point(x,-225)
        check('legal preview '..i,grid(x,-225,true) and view.build=='preview' and wall.yaw()==0)
        place(x,-225);snap('placed-'..i)
        check('accepted only one payment '..i,view.build=='work' and wall.wood()==5-i and wall.count()==i-1 and has('建造列表'))
        arrive();advance(.74)
        check('duration affects actual work '..i,view.build=='work' and wall.count()==i-1)
        advance(.52)
        check('auto-continue and solid wall '..i,view.build=='preview' and wall.count()==i and countCells()==i*9 and wall.wood()==5-i and has('建造列表'))
        snap('built-'..i)
    end
    listClick(3,true)
    amount(3);amount(2)
    check('click 2 supersedes 3 with both panels active',countIs(2) and wall.wood()==3 and view.build=='preview' and #monsters()==0)
    snap('click-2')
    key('SPACE')
    check('zero delay: both opponents exist in same command dispatch',view.stage=='fight' and #monsters()==2 and wall.count()==2 and view.build=='preview')
    advance(.18);listClick(4,true)
    local a,b=table.unpack(monsters())
    snap('released')
    check('spawned two correct fixed positions',at(a.start,940,105) and at(b.start,940,325))
    -- Simulate the natives following the directions the game actually requested.
    for frame=1,160 do
        for _,u in ipairs({a,b}) do
            local goal=u.cmd==h and h.pos or u.cmd=='move' and u.dest
            if goal then
                local p=u.pos
                local length=dist(p,goal)
                local stop=u.cmd==h and 145 or 0
                if length>stop+.001 then
                    local k=math.min(8.4,length-stop)/length
                    local q=P(p:get_x()+(goal:get_x()-p:get_x())*k,p:get_y()+(goal:get_y()-p:get_y())*k)
                    assert(y3.ground.get_collision(q)==0,'scorpion crossed a solid cell')
                    u.pos=q
                end
            end
        end
        advance(.04)
        if dist(a.pos,h.pos)<=146 and dist(b.pos,h.pos)<=146 then break end
    end
    check('both pursuers independently reach the hero',dist(a.pos,h.pos)<=146 and dist(b.pos,h.pos)<=146 and a.cmd==h and b.cmd==h)
    point(a.pos:get_x(),a.pos:get_y());pick(a);ground(wx,wy);advance(.11)
    check('right enemy in repeated build exits preview without third wall',h.cmd==a and not view.build and wall.count()==2 and wall.wood()==3 and damage(h,a)==48 and a.hp==114)
    check('enemy hits still legal',damage(a,h)==18 and h.hp==302)
    point(b.pos:get_x(),b.pos:get_y())
    h.casting=true
    local t=now
    ground(wx,wy);pick(b);advance(.005)
    local edge=damage(h,a)
    check('old swing blocked before .01 s merge',edge==0 and a.hp==114)
    to(t+.034);check('second lock and incoming hit',h.cmd==b and damage(b,h)==18 and h.hp==284)
    to(t+.167)
    local late=damage(h,a)
    check('0331 round-5 stale swing cannot steal target',late==0 and a.hp==114 and h.cmd==b)
    h.casting=false
    advance(1.4)
    local real=damage(h,b)
    print('RECIPIENT','at5ms',edge,'at167ms',late,'secondDamage',real,'firstHP',a.hp,'secondHP',b.hp,'lockedSecond',h.cmd==b)
    check('live second takes one 48 hit alone',real==48 and a.hp==114 and b.hp==114 and h.cmd==b)
    listClick(5,true);snap('target-swapped')
    check('same uninterrupted hero and F7 session',hero==h and hero.exist and panel.open and panel.page=='list' and disk()=='111110')
    key('R');advance(.29)
    h=units[#units]
    snap('R')
    check('R cleared bodies and both walls and reset 5 wood',h~=hero and not hero.exist and not a.exist and not b.exist and h.hp==320 and wall.wood()==5 and countCells()==0 and wall.count()==0 and not next(ghosts))
    check('R retained two, 1 second and checklist',countIs(2) and T.seconds()==1 and T.delay()==0 and view.stage=='ready' and not view.build and disk()=='111110' and panel.open and panel.page=='list')
    listClick(6,true);advance(.7)
    check('all six judgements saved only after explicit clicks',disk()=='111111' and has('6 / 6') and #monsters()==0)
    pressKey('SPACE')
    check('replay with preserved count spawns 2',#monsters()==2 and h.hp==320 and wall.wood()==5)
    snap('replay')
end
function cases.markers()
    local function inspect(n,angle,hasModel)
        local destinations={105,325,-115,545,-335}
        local need={}
        for i=1,n do need[destinations[i]]=true end
        local shown,main,direction,cells=0,0,0,0
        local unexpected,ys=false,{}
        local function xy(node)
            return math.floor((node.x*height/1080-width/2)*2+focus:get_x()+.5),math.floor((node.y*height/1080-height/2)*2+focus:get_y()+.5)
        end
        for _,node in ipairs(children) do
            if visible(node) and node.text and not node.intercepts then
                if node.text=='▼ 来敌' or node.text=='▼' then
                    local x,y=xy(node)
                    if node.text=='▼ 来敌' then main=main+1;unexpected=unexpected or y~=105 end
                    unexpected=unexpected or x~=940 or not need[y]
                    need[y]=nil
                    ys[#ys+1]=y
                    shown=shown+1
                elseif node.text=='┃' or node.text=='━━━' then
                    local x,y=xy(node)
                    if x==175 and y==125 and node.text==(angle==0 and '━━━' or '┃') then direction=direction+1 end
                elseif node.text=='■' then cells=cells+1 end
            end
        end
        table.sort(ys)
        local mode=hasModel and 'model' or 'fallback'
        local label=mode..' selected '..n..' yaw '..angle
        print('MARKERS',label,'shown',shown,'y',table.concat(ys,','),'main',main,'direction',direction,'grid',cells)
        check('shown entries exactly match '..label,shown==n and not unexpected and main==1 and not next(need))
        check('model or fallback direction intact '..label,hasModel and direction==0 and ghost(134268084,175,125,angle) or not hasModel and not next(ghosts) and direction==1)
        check('exactly 9 valid preview cells '..label,cells==9 and grid(175,125,true))
    end
    for _,hasModel in ipairs({true,false}) do
        reset()
        if not hasModel then
            local function absent()error("BlackBoxClient has no attribute 'model_entity_controller'") end
            GameAPI.create_model_on_point=absent
            GameAPI.create_model_in_scene=absent
            GameAPI.destroy_model_in_scene=function() error('cannot release missing model') end
        end
        map(550,105);advance(.19)
        amount(2)
        select('wall',175,125)
        inspect(2,90,hasModel)
        amount(5);advance(.17)
        inspect(5,90,hasModel)
        pressKey('T')
        inspect(5,0,hasModel)
        pressKey('NUM_2')
        inspect(2,0,hasModel)
        check('changing counts and rotation never consumes materials',wall.wood()==5 and view.build=='preview' and wall.count()==0 and countCells()==0)
        place(940,545)
        print('RESERVED',wall.status(),view.build,wall.wood())
        check('unselected fourth entrance remains reserved with explanation',view.build=='preview' and wall.wood()==5 and has('预留'))
        place(940,105)
        print('ACTIVE',wall.status(),view.build,wall.wood())
        check('selected entrance remains blocked for active wave',view.build=='preview' and wall.wood()==5 and not has('预留'))
        pressKey('S')
        check('exiting preview removes markers',not has('▼') and not has('┃') and not has('━━━') and not next(ghosts))
    end
end
advance(1.45)
h=units[1]
print('START',scenario,nodeText())
local ok,reason=xpcall(assert(cases[scenario],scenario),debug.traceback)
for _,s in ipairs(logs) do
    print('LOG',s)
    if s:find('_ERROR') and not (scenario=='cancel' and s:find('WALL_ERROR')) then check('no runtime errors '..s,false) end
end
assert(ok,reason)
assert(#errors==0)
print('RESULT',arg[2],width,height,scenario,total-bad,total)
assert(bad==0,'failed assertions '..bad)
