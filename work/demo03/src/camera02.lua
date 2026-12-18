-- 镜头 9999 负责朝向。全程只平移，不对角色下指令。
local M={}
local store=require 'camera_store'
local panel=require 'camera_panel'
local player,getHero,bounds,anchor,focus,solo
local profiles,active,previous,settings
local held,tracking,interrupted,panelBuilt,centerEnd
local lastTick,measure,report,readback=0,nil,nil,0
local status='调节自动切到 B，采用后重进保留'
local LIMIT=3500

local function now() return y3.game.current_game_run_time() end
local function trace(fmt,...)
    if log and log.info then log.info('[AbyssCam] '..fmt:format(...)) end
end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
local function window()
    if not y3.ui or not y3.ui.get_window_width then return 0,0 end
    return y3.ui.get_window_width() or 0,y3.ui.get_window_height() or 0
end
local function mouse()
    local x,y
    if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
        x,y=GameAPI.get_local_role_ui_x_per(),GameAPI.get_local_role_ui_y_per()
    elseif player.get_mouse_ui_x_percent and y3.config.sync.mouse then
        x,y=player:get_mouse_ui_x_percent(),player:get_mouse_ui_y_percent()
    end
    if type(x)~='number' or type(y)~='number' then return end
    if x>2 or y>2 then x,y=x/100,y/100 end
    return x,y
end
local function attr(name)
    if not solo or not y3.camera.get_attr_integer then return 0 end
    local ok,v=pcall(y3.camera.get_attr_integer,name)
    return ok and type(v)=='number' and v or 0
end
local function observe(tag)
    if not solo or not log then return end
    local q=focus()
    if not q then return end
    local function angle(k)
        if y3.camera.get_attr_real then
            local ok,v=pcall(y3.camera.get_attr_real,k)
            if ok and type(v)=='number' then return ('%.3f'):format(v) end
        end
        return '?'
    end
    trace('%s x=%.1f y=%.1f yaw=%s pitch=%s distance=%d',tag,q:get_x(),q:get_y(),
        angle('yaw'),angle('pitch'),attr('focus_distance'))
end
local function paint()
    if panel.open then panel.paint(active,settings,readback,status) end
end
local function edges()
    y3.camera.set_moving_with_mouse(player,not anchor and settings.edge==1 and settings.speed==0)
end
local function interrupt()
    tracking=false
    interrupted=held~=nil
end
local function apply()
    local low,high=attr('min_focus_dist'),attr('max_focus_dist')
    low=clamp(low,100,4200)
    if high<low then high=4200 end
    settings=profiles[active]
    settings.distance=clamp(settings.distance,low,math.min(high,4200))
    if settings.follow==0 then interrupt() end
    measure=nil
    edges()
    y3.camera.set_distance(player,settings.distance,0)
    readback=attr('focus_distance')
    paint()
end

function M.blocked()
    if not solo or not panelBuilt then return false end
    local mx,my=mouse()
    return panel.blocked(mx,my,window())
end

local function look(x,y,time)
    y3.camera.linear_move_by_time(player,
        y3.point.create(clamp(x,-LIMIT,LIMIT),clamp(y,-LIMIT,LIMIT)),time or 0,0)
end
local function stopDrag()
    if not anchor then return end
    anchor=nil
    edges()
    report='DRAG'
end
local function heroPoint()
    local hero=getHero()
    if hero and hero:is_exist() and (not hero.is_alive or hero:is_alive()) then
        return hero:get_point()
    end
end
function M.panTo(p)
    if not player or not p then return end
    interrupt()
    stopDrag()
    look(p:get_x(),p:get_y())
    report='MINIMAP'
end
function M.center()
    if not player then return end
    stopDrag()
    local p=heroPoint()
    if p then
        look(p:get_x(),p:get_y(),settings.center_ms/1000)
        if y3.timer then centerEnd=now()+settings.center_ms/1000 end
    end
end
function M.down()
    if held then return false end
    held=now()
    interrupted=anchor~=nil or settings.follow~=1
    return true
end
function M.up()
    if tracking then report='RELEASE' end
    held,tracking,interrupted=nil,false,false
end
function M.reset()
    if not player then return end
    M.up()
    centerEnd=nil
    anchor=nil
    y3.camera.cancel_camera_follow_unit(player)
    y3.camera.enable_camera_move(player)
    y3.camera.limit_in_rectangle_area(player,bounds)
    y3.camera.set_max_distance(player,4200)
    apply()
    local p=heroPoint()
    if p then look(p:get_x(),p:get_y()) end
    report='RESET'
end

local function adopt(target)
    local a=profiles.A
    profiles.A,profiles.B=store.copy(target),store.copy(a)
    previous=store.copy(a)
    active='A'
    apply()
    local w,h=window()
    local ok,seq=store.save(profiles.A,profiles.B,w,h,readback)
    status=ok and ('已保存  ·  第 %d 次采用'):format(seq) or '保存失败，仅本局生效'
    trace('ADOPT saved=%s seq=%s distance=%d edge=%d speed=%d center_ms=%d follow=%d',
        tostring(ok),ok and tostring(seq) or '-',settings.distance,settings.edge,
        settings.speed,settings.center_ms,settings.follow)
    paint()
end

local function action(key)
    if key=='close' then panel.show(false); return end
    if key=='adopt' then adopt(profiles.B); return end
    if key=='undo' then
        if previous then adopt(previous) else status='尚无可撤销的采用'; paint() end
        return
    end
    if key=='A' or key=='B' then active=key
    else
        if active=='A' then profiles.B=store.copy(profiles.A) end
        active='B'
        local b=profiles.B
        local d=key:sub(-1)=='+' and 1 or -1
        if key=='edge' or key=='follow' then b[key]=1-b[key]
        elseif key:find('distance') then b.distance=clamp(b.distance+150*d,100,4200)
        elseif key:find('speed') then b.speed=clamp(b.speed+d,0,3)
        elseif key:find('center_ms') then b.center_ms=clamp(b.center_ms+50*d,0,600) end
        status='B 试调中  ·  采用后下次继续用'
    end
    apply()
end
function M.toggle()
    if not solo then return end
    if not panelBuilt then
        local ok,err=pcall(panel.build,player,action)
        if not ok then trace('PANEL_ERROR %s',tostring(err)); return end
        panelBuilt=true
    end
    panel.show(not panel.open)
    paint()
end

-- 引擎无推边速度读回。原生档完全交回引擎，其余三档将屏幕位移反投影到地面。
local speeds={.28,.5,.8}
local function edgeStep(dx,dy,t,dt)
    local q=focus()
    local w,h=window()
    if not q or w<=0 or h<=0 then return end
    local project=y3.game.world_pos_to_camera_pos
    local x,y=q:get_x(),q:get_y()
    local u,v=project(y3.point.create(x,y))
    if not measure or measure.dx~=dx or measure.dy~=dy then
        measure={dx=dx,dy=dy,t=t,p=y3.point.create(x,y),x=u,y=v}
        observe('EDGE_START')
    elseif not measure.done then
        local a,b=project(measure.p)
        if math.abs(a-measure.x)>=w/2 or math.abs(b-measure.y)>=h/2 then
            trace('HALF_SCREEN speed=%d elapsed=%.3f width=%d height=%d',settings.speed,t-measure.t,w,h)
            measure.done=true
        end
    end
    if settings.speed==0 then return end
    local ax,ay=project(y3.point.create(x+100,y))
    local bx,by=project(y3.point.create(x,y+100))
    ax,ay,bx,by=ax-u,ay-v,bx-u,by-v
    local det=ax*by-ay*bx
    if math.abs(det)<.001 then return end
    local step=100*speeds[settings.speed]*dt/math.sqrt(dx*dx+dy*dy)
    look(x+step*(dx*w*by-dy*h*bx)/det,y+step*(dy*h*ax-dx*w*ay)/det)
end
local function tick()
    local t=now()
    local dt=clamp(t-lastTick,0,.08)
    lastTick=t
    if report then observe(report); report=nil end
    if centerEnd and t>=centerEnd then observe('CENTER'); centerEnd=nil end
    if panel.open then
        local d=attr('focus_distance')
        if d~=readback then readback=d; paint() end
    end
    if held and player.is_key_pressed and t-held>.08 then
        if not player:is_key_pressed('F1') or player:is_key_pressed('LALT')
            or player:is_key_pressed('R_ALT') or player:is_key_pressed('LWIN')
            or player:is_key_pressed('RWIN') then M.up() end
    end
    local x,y=mouse()
    if x and (x<0 or y<0 or x>1 or y>1) then
        M.up()
        stopDrag()
        measure=nil
        return
    end
    local function edge(v) return v<.008 and -1 or v>.992 and 1 or 0 end
    local dx,dy=x and edge(x) or 0,y and edge(y) or 0
    if not anchor and settings.edge==1 and (dx~=0 or dy~=0) then
        interrupt()
        edgeStep(dx,dy,t,dt)
    elseif measure then
        observe('EDGE_END')
        measure=nil
    end
    if held and not interrupted and settings.follow==1 and t-held>=.40 then
        local p=heroPoint()
        if not p then M.up(); return end
        if not tracking then trace('FOLLOW'); tracking=true end
        look(p:get_x(),p:get_y())
    end
end

function M.init(owner,heroGetter)
    if player then return end
    player,getHero=owner,heroGetter
    bounds=y3.area.create_rectangle_area(y3.point.create(0,0),LIMIT*2,LIMIT*2)
    solo=y3.sync.isSingleMode()
    profiles=solo and store.load() or {A=store.default(),B=store.default(),seq=0}
    if profiles.seq>0 then
        previous=store.copy(profiles.B)
        status=('已恢复  ·  第 %d 次采用'):format(profiles.seq)
    end
    trace('LOAD seq=%d',profiles.seq)
    active,settings='A',profiles.A
    local function mine(d) return d.player and d.player:get_id()==player:get_id() end
    local localFocus=solo and GameAPI.get_local_player_camera_focus
    local prefix=localFocus and '本地-' or ''
    if not localFocus then y3.config.sync.camera=true end
    focus=function()
        if not localFocus then return y3.camera.get_camera_center_raycast(player) end
        local pos=localFocus()
        if pos then return y3.point.get_by_handle(pos) end
    end
    y3.game:event(prefix..'鼠标-按下','MIDDLE',function(_,d)
        if not mine(d) or d.is_click_swallowed_by_ui or M.blocked() or not d.pointing_world_pos then return end
        interrupt()
        anchor=d.pointing_world_pos
        edges()
    end)
    y3.game:event(prefix..'鼠标-移动',function(_,d)
        if not anchor or not mine(d) or not d.pointing_world_pos then return end
        local p,q=d.pointing_world_pos,focus()
        if q then look(q:get_x()+anchor:get_x()-p:get_x(),q:get_y()+anchor:get_y()-p:get_y()) end
    end)
    y3.game:event(prefix..'鼠标-抬起','MIDDLE',function(_,d)
        if mine(d) then stopDrag() end
    end)
    y3.game:event('玩家-点击小地图','鼠标左键',function(_,d)
        if mine(d) then M.panTo(d.mini_map_touched_world_pos) end
    end)
    if solo and y3.timer then y3.timer.loop(.032,tick,'Abyss camera') end
end

return M
