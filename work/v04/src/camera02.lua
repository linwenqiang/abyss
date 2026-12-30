-- 镜头 9999 负责朝向。全程只平移，不对角色下指令。
local M={}
local store=require 'camera_store'
local tune=require 'tune'
local panel=require 'camera_panel'
local player,getHero,bounds,anchor,focus,solo
local settings,mouseSource
local held,tracking,interrupted,panelBuilt,centerEnd
local lastTick,measure,report,readback=0,nil,nil,0
local restart,switchWindow,paused,edgeClock
local vx,vy,outAt=0,0,nil
local status='自动保存'
local saved,preview,historyStack=nil,nil,{}
local minDistance,maxDistance=1800,5500
local LIMIT=require('buildings').limit
local zoom,zoomTarget,overHud

local function now() return y3.game.current_game_run_time() end
local function trace(fmt,...)
    if log and log.info then log.info('[AbyssCam] '..fmt:format(...)) end
end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
local function window()
    if not y3.ui or not y3.ui.get_window_width then return 0,0 end
    return y3.ui.get_window_width() or 0,y3.ui.get_window_height() or 0
end

-- 限位提示只读镜头焦点，不拦截点击。重用同一个节点，换分辨率后重新居中。
local badge,badgeX,visible
local function drawBadge(cx)
    if not badge then
        badge=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
        badge:set_visible(false)
        badge:set_intercepts_operations(false)
        badge:set_anchor(.5,.5)
        badge:set_ui_size(266,46)
        badge:set_z_order(80)
        badge:set_image(134228775)
        badge:set_image_color(101,132,154,245)
        local label=badge:create_child('文本')
        label:set_intercepts_operations(false)
        label:set_anchor(.5,.5)
        label:set_ui_size(252,38)
        label:set_pos(133,23)
        label:set_z_order(1)
        label:set_font_size(23)
        label:set_text_alignment('中','中')
        label:set_text_color(255,223,158,255)
        label:set_text('镜头已到地图边界')
        label:set_visible(true)
    end
    if cx and cx~=badgeX then badge:set_pos(cx,950); badgeX=cx end
    visible=cx~=nil
    badge:set_visible(visible)
end
local function mapHint(cx)
    if badge==false or (not cx and not visible) or (visible and cx==badgeX) then return end
    local ok,err=pcall(drawBadge,cx)
    if not ok then
        badge=false
        trace('EDGE_UI_ERROR %s',tostring(err))
    end
end
local function stopEdge()
    mapHint()
    vx,vy,measure=0,0,nil
end

-- F7 点击时鼠标通常已回到屏内。记录最近推边采样及各类异常的方向和时间。
-- window_exit 仅表示 Y3 报告的鼠标比例超出 [0,1]，不能据此断言系统焦点切换。
local sample,history={},{}
local function recordEdge(kind,t,dx,dy,mx,my,x,y)
    local changed=sample.kind~=kind
    sample.kind,sample.t,sample.dx,sample.dy=kind,t,dx,dy
    sample.mx,sample.my,sample.x,sample.y,sample.speed=mx,my,x,y,settings.speed
    if kind=='moving' or kind=='pending' then return end
    local last=history[kind] or {}
    history[kind]=last
    last.t,last.dx,last.dy=t,dx,dy
    last.mx,last.my,last.x,last.y=mx,my,x,y
    if changed and (not last.logged or t-last.logged>=1.5) then
        last.logged=t
        trace('EDGE_STATE %s',M.edgeReport())
    end
end
function M.edgeReport()
    if not sample.t then return 'edge=none' end
    local t=edgeClock()
    local function age(at) return ('%.0f'):format(math.max(0,t-at)*1000) end
    local function pair(a,b,fmt) return a and fmt:format(a,b) or '-' end
    local function recent(key,kind)
        local r=history[kind]
        if not r then return ','..key..'_ms=-' end
        return (',%s_ms=%s,%s_dir=%d:%d'):format(key,age(r.t),key,r.dx,r.dy)
    end
    local hit,exit=history.map_limit,history.window_exit
    return ('edge=%s,dir=%d:%d,uv=%s,focus=%s,speed=%d,age_ms=%s'):format(
        sample.kind,sample.dx,sample.dy,pair(sample.mx,sample.my,'%.10g:%.10g'),
        pair(sample.x,sample.y,'%.1f:%.1f'),sample.speed,age(sample.t))
        ..recent('map','map_limit')..(hit and ',map_focus='..pair(hit.x,hit.y,'%.1f:%.1f') or '')
        ..recent('window','window_exit')..(exit and ',window_uv='..pair(exit.mx,exit.my,'%.10g:%.10g') or '')
        ..recent('still','focus_still')..recent('lost','no_focus')
end
-- 与 SDK Player:get_mouse_ui_x_percent 一样兼容 Lua 数字和 Fix32/XDouble。
local function number(v)
    if type(v)=='number' then return v end
    if v and y3.helper and y3.helper.tonumber then
        local ok,n=pcall(y3.helper.tonumber,v)
        if ok and type(n)=='number' then return n end
    end
end
local function mouse()
    local x,y
    if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
        local a,b=GameAPI.get_local_role_ui_x_per(),GameAPI.get_local_role_ui_y_per()
        x,y=number(a),number(b)
        if not mouseSource then
            mouseSource=type(a)..'/'..type(b)
            trace('MOUSE types=%s x=%s y=%s',mouseSource,tostring(x),tostring(y))
        end
    end
    if (not x or not y) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
        x,y=player:get_mouse_ui_x_percent(),player:get_mouse_ui_y_percent()
    end
    if type(x)~='number' or type(y)~='number' then return end
    return x,y
end
local function attr(name)
    if not solo or not y3.camera.get_attr_integer then return 0 end
    local ok,v=pcall(y3.camera.get_attr_integer,name)
    if not ok or type(v)~='number' or v<=0 then return 0 end
    -- 03 试玩中 4200/2700 分别读回整数 42/27，取整误差无法还原。
    return v<100 and v*100 or v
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
    if panel.open or panel.collapsed then
        panel.paint(settings,readback,status,saved,minDistance,maxDistance,#historyStack>0)
    end
end
local panelDrag,cancelDrag,panelInput
-- 初始坐标可能长期停在屏幕角。开局和主动回中后必须先回到视口内再推边。
local edgeArmed=false
local function edges()
    y3.camera.set_moving_with_mouse(player,edgeArmed and not panelInput and not panelDrag and not anchor and not preview and settings.edge==1 and settings.speed==0)
end
local function interrupt()
    centerEnd=nil
    tracking=false
    interrupted=held~=nil
end
-- Nominal zoom is the width of the focal plane. The Y3 far plane does
-- not control unit culling. Bound the corner ray separately (16:9).
local lens
local maxEye,pitch=2250,81
local halfTan=math.tan(math.rad(17.5))*5500/maxEye
local widthFactor,nextAspect=1,0
local function resizeLens()
    local w,h=window()
    if w>0 and h>0 then widthFactor=math.min(1,(16/9)*h/w) end
end
local function nominalEye(distance)
    return math.floor(distance*maxEye*widthFactor/5500+.5)
end
local function eye(distance)
    return lens and nominalEye(distance) or distance
end
local function applyDistance()
    local low,high=attr('min_focus_dist'),attr('max_focus_dist')
    low=clamp(low,1800,5500)
    if high<low then high=5500 end
    minDistance,maxDistance=low,math.min(high,5500)
    settings.distance=clamp(settings.distance,minDistance,maxDistance)
    zoom,zoomTarget=settings.distance,settings.distance
    y3.camera.set_distance(player,eye(settings.distance),0)
    readback=attr('focus_distance')
end

function M.blocked()
    if panelDrag then return true end
    if not solo or not panelBuilt then return false end
    local mx,my=mouse()
    return panel.blocked(mx,my,window())
end

-- 滚轮只改本局视距，重开回到设置值。连续输入累加到目标，反向滚动立即制动。
function M.wheel(sign)
    if not zoom or not solo or paused or panelDrag or panel.captured or anchor or preview or M.typing() then return false end
    if panel.open and M.blocked() then panel.scroll(sign);return false end
    if M.blocked() or overHud and overHud() then return false end
    if (zoomTarget-zoom)*sign<0 then zoomTarget=zoom end
    local floor=minDistance
    zoomTarget=clamp(math.floor(zoomTarget+.5)+sign*300,floor,maxDistance)
    return true
end
function M.viewport(aspect)
    if not focus or not zoom then return end
    local p=focus()
    if not p then return end
    -- 以地面上三个纵向点反解透视分式，水平取焦点截线，避免名义视距代替实际镜头。
    local x,y=p:get_x(),p:get_y()
    if y3.game.world_pos_to_camera_pos then
        local function screen(dx,dy)
            return y3.game.world_pos_to_camera_pos(y3.point.create(x+dx,y+dy,0))
        end
        local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        local cx,cy=screen(0,0)
        local r=screen(400,0)
        local _,a=screen(0,400)
        local _,b=screen(0,-400)
        if r and a and b and cx and cy and math.abs(r-cx)>1 and math.abs(a-b)>2 then
            local skew=(2*cy-a-b)/(400*(a-b))
            local scale=(a-cy)*(1+400*skew)/400
            local top=-cy/(scale+cy*skew)
            local bottom=(h-cy)/(scale-(h-cy)*skew)
            if math.abs(top)<6000 and math.abs(bottom)<6000 and math.abs(top-bottom)>100 then
                return x+(w/2-cx)*400/(r-cx),y+(top+bottom)/2,math.abs(200*w/(r-cx)),math.abs(top-bottom)/2
            end
        end
    end
    local half=zoom*widthFactor*math.tan(math.rad(17.5))
    return p:get_x(),p:get_y(),half*aspect,half/math.sin(math.rad(pitch))
end
function M.zoomState() return zoom,zoomTarget end
local function zoomStep(dt)
    if not zoom or zoom==zoomTarget then return end
    local gap=zoomTarget-zoom
    zoom=math.abs(gap)<.75 and zoomTarget or zoom+gap*(1-math.exp(-dt/.072))
    y3.camera.set_distance(player,eye(math.floor(zoom+.5)),0)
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
    edgeArmed=false
    edges()
    stopEdge()
    interrupt()
    stopDrag()
    look(p:get_x(),p:get_y())
    report='MINIMAP'
end
function M.center(resetZoom)
    if not player then return end
    if resetZoom then applyDistance() end
    edgeArmed=false
    edges()
    stopEdge()
    stopDrag()
    local p=heroPoint()
    if p then
        trace('CENTER_START duration_ms=%d',settings.center_ms)
        look(p:get_x(),p:get_y(),settings.center_ms/1000)
        if y3.timer then centerEnd=now()+settings.center_ms/1000 end
    end
end
function M.down()
    if held or preview or panelDrag or M.typing() then return false end
    held=now()
    interrupted=anchor~=nil or settings.follow~=1
    return true
end
function M.up()
    if tracking then report='RELEASE' end
    held,tracking,interrupted=nil,false,false
end
function M.setPanelDrag(active,onCancel)
    if not solo then return end
    panelDrag,cancelDrag=active,active and onCancel or nil
    if active then
        M.up()
        stopDrag()
        stopEdge()
    end
    edges()
end
local function cancelPanelDrag()
    if not panelDrag then return end
    local callback=cancelDrag
    M.setPanelDrag(false)
    if callback then callback() end
end
function M.reset()
    if not player then return end
    edgeArmed=false
    cancelPanelDrag()
    if panelBuilt then panel.cancel() end
    M.up()
    centerEnd=nil
    anchor=nil
    y3.camera.cancel_camera_follow_unit(player)
    y3.camera.enable_camera_move(player)
    y3.camera.limit_in_rectangle_area(player,bounds)
    if y3.camera.create_camera then
        resizeLens()
        local fov=math.deg(2*math.atan(halfTan))
        lens=lens or y3.camera.create_camera(heroPoint() or y3.point.create(0,0),nominalEye(settings.distance),0,360,pitch,fov)
        lens:apply(player,0)
        trace('LENS nominal=%d eye=%d fov=%.3f pitch=%d',settings.distance,nominalEye(settings.distance),fov,pitch)
    end
    y3.camera.set_max_distance(player,5500)
    stopEdge()
    applyDistance()
    edges()
    paint()
    local p=heroPoint()
    if p then look(p:get_x(),p:get_y()) end
    report='RESET'
end

function M.expanded()
    return panelBuilt and panel.open and not panel.collapsed or false
end
function M.close()
    cancelPanelDrag()
    if panelBuilt and panel.open then panel.show(false) end
end
function M.typing()
    return panelBuilt and panel.open and panel.typing() or false
end
function M.escape()
    if not panelBuilt then return false end
    if panel.cancel() then return true end
    if not panel.open then return false end
    panel.show(false)
    return true
end

-- 拖动期仅预览，松开时才追加一次历史并写入双槽存档。撤销保留当前存档序号。
local fields={'distance','edge','speed','center_ms','follow','smooth'}
local function different(p)
    for _,k in ipairs(fields) do if p[k]~=settings[k] then return true end end
    return false
end
local function restore(p)
    local moved=settings.distance~=p.distance
    for _,k in ipairs(fields) do settings[k]=p[k] end
    if moved then applyDistance() end
    if settings.follow==0 then interrupt() end
    stopEdge()
    edges()
end
local function remember(entry)
    if #historyStack>=48 then table.remove(historyStack,1) end
    historyStack[#historyStack+1]=entry
end
local function commitSeconds(index)
    local before=tune.seconds()
    tune.commit('seconds',index)
    if before~=tune.seconds() then remember({construction=true}) end
    paint()
end
local function save(key,old)
    if old and not different(old) then paint();return end
    if old then remember(old) end
    local w,h=window()
    readback=attr('focus_distance')
    local ok,seq=store.save(settings,w,h,readback)
    if ok then settings.seq=seq end
    saved,status=ok,ok and '已保存' or '仅本局生效'
    trace('CHANGE key=%s saved=%s seq=%s distance=%d edge=%d speed=%d center_ms=%d follow=%d',
        key,tostring(ok),ok and tostring(seq) or '-',settings.distance,settings.edge,
        settings.speed,settings.center_ms,settings.follow)
    paint()
    return saved
end
function M.snapshot()
    local result={}
    local current=settings or store.default()
    for _,key in ipairs(fields) do result[key]=current[key] end
    result.display=current.display
    return result
end
function M.limits()
    return minDistance,maxDistance
end
function M.setOption(key,v)
    if not solo or preview or type(v)~='number' or v%1~=0 then return false,false end
    if key=='distance' then
        if v<minDistance or v>maxDistance then return false,false end
    elseif key=='center_ms' then
        if v<0 or v>600 or v%50~=0 then return false,false end
    elseif key=='speed' then
        if v<0 or v>3 then return false,false end
    elseif key=='edge' or key=='follow' or key=='smooth' then
        if v~=0 and v~=1 then return false,false end
    else return false,false end
    if settings[key]==v and saved~=false then
        if key=='distance' and (zoom~=v or zoomTarget~=v) then applyDistance() end
        return true,true
    end
    local old=store.copy(settings)
    local nextValues=M.snapshot()
    nextValues[key]=v
    restore(nextValues)
    if different(old) then save(key,old) else save(key) end
    return true,saved
end
local function setValue(key,v)
    if key=='distance' then
        v=clamp(math.floor(v+.5),minDistance,maxDistance)
        if v~=settings.distance then settings.distance=v; applyDistance() end
    elseif key=='center_ms' then
        settings.center_ms=clamp(math.floor(v/50+.5)*50,0,600)
    elseif key=='speed' and settings.edge==1 then
        settings.speed=clamp(math.floor(v+.5),0,3)
    end
end
local function action(key,value)
    if key=='close' then M.close(); return end
    if key=='restart' then
        M.close()
        if restart then restart() end
        return
    end
    if key=='window' then
        stopEdge()
        if switchWindow then switchWindow() end
        return
    end
    if key=='begin' then
        -- 施工预览留在面板，松开才提交给 tune。共用撤销顺序，按各自存档回退。
        local adjusts=value=='distance' or value=='speed' or value=='center_ms'
        preview={key=value,before=adjusts and store.copy(settings) or nil}
        stopEdge()
        interrupt()
        stopDrag()
        edges()
        return
    elseif preview then
        local drag=preview
        if key=='preview' then
            setValue(drag.key,value)
            paint()
        elseif key=='cancel' or key=='commit' then
            preview=nil
            if drag.key=='seconds' and key=='commit' then edges(); commitSeconds(value)
            elseif not drag.before then edges(); paint()
            elseif key=='cancel' then restore(drag.before); paint()
            else edges(); save(drag.key,drag.before) end
        end
        return
    end
    if key=='seconds' then commitSeconds(value); return end
    if key=='undo' then
        local p=table.remove(historyStack)
        if p and p.construction then
            tune.commit('undo')
            status,saved=tune.feedback()
            paint()
        elseif p then restore(p); save(key) end
        return
    end
    local old=store.copy(settings)
    if key=='follow' then
        settings.follow=1-settings.follow
        if settings.follow==0 then interrupt() end
    elseif key=='edge' then
        settings.edge=1-settings.edge
        stopEdge()
        edges()
    elseif key=='defaults' then
        restore(store.default())
    elseif key=='distance' or key=='center_ms' or key=='speed' then
        setValue(key,value)
        if key=='speed' then stopEdge(); edges() end
    else return end
    save(key,old)
end
local function buildPanel()
    if not panelBuilt then
        local ok,err=pcall(panel.build,player,action,mouse,window,settings.mode,settings.category,
            function(mode,category)
                if mode==settings.mode and category==settings.category then return end
                settings.mode,settings.category=mode,category
                return save('panel')
            end)
        if not ok then trace('PANEL_ERROR %s',tostring(err)); return end
        panelBuilt=true
    end
    return true
end
function M.toggle(page)
    if not solo or (page~='tune' and M.typing()) or not buildPanel() then return end
    if page=='tune' then panel.toggle()
    elseif panel.open and page==panel.page then panel.show(false)
    else panel.show(true,page or 'camera') end
    readback=attr('focus_distance')
    paint()
end

-- 引擎无推边速度读回。原生档完全交回引擎，其余三档将屏幕位移反投影到地面。
local speeds={[0]=.5,.28,.5,.8}
local nextStart=0
local function edgeStep(dx,dy,t,dt,mx,my,keyboard)
    local q=focus()
    local w,h=window()
    local active=(dx~=0 or dy~=0) and not outAt
    if not q or w<=0 or h<=0 then
        mapHint()
        if measure then measure.since=nil end
        if active then recordEdge(not q and 'no_focus' or 'no_view',t,dx,dy,mx,my) end
        return
    end
    local project=y3.game.world_pos_to_camera_pos
    local x,y=q:get_x(),q:get_y()
    local u,v=project(y3.point.create(x,y))
    if dx==0 and dy==0 then
        if measure and measure.logged then observe('EDGE_END') end
        measure=nil
    elseif not measure or measure.dx~=dx or measure.dy~=dy then
        measure={dx=dx,dy=dy,t=t,p=y3.point.create(x,y),x=u,y=v}
        if t>=nextStart then
            nextStart=t+.25
            measure.logged=true
            observe(('EDGE_START speed=%d dx=%d dy=%d'):format(settings.speed,dx,dy))
        end
    elseif not measure.done then
        local a,b=project(measure.p)
        if not measure.sampled and t-measure.t>=.5 then
            trace('EDGE_SAMPLE speed=%d elapsed=%.3f screens_x=%.3f screens_y=%.3f',
                settings.speed,t-measure.t,(measure.x-a)/w,(measure.y-b)/h)
            measure.sampled=true
        end
        if math.abs(a-measure.x)>=w/2 or math.abs(b-measure.y)>=h/2 then
            trace('HALF_SCREEN speed=%d elapsed=%.3f width=%d height=%d',settings.speed,t-measure.t,w,h)
            measure.done=true
        end
    end
    local ax,ay=project(y3.point.create(x+100,y))
    local bx,by=project(y3.point.create(x,y+100))
    ax,ay,bx,by=ax-u,ay-v,bx-u,by-v
    local det=ax*by-ay*bx
    if active then
        local state='pending'
        if math.abs(det)<.001 then
            state='no_projection'
            measure.since=nil
        else
            -- 用当前推向反投影，不能用上帧惯性或只看焦点所在位置。
            -- 接近正交的小分量是投影数值噪声，沿着边横移不触发。
            local a,b=(dx*w*by-dy*h*bx)/det,(dy*h*ax-dx*w*ay)/det
            local eps=.001*math.max(math.abs(a),math.abs(b))
            local function outward(p,d)
                return (p>=LIMIT-.01 and d>eps) or (p<=-LIMIT+.01 and d<-eps)
            end
            if outward(x,a) or outward(y,b) then
                state='map_limit'
                measure.since=nil
            elseif not measure.since then
                measure.since,measure.qx,measure.qy,measure.moved=t,x,y,false
            elseif math.abs(x-measure.qx)>.05 or math.abs(y-measure.qy)>.05 then
                measure.since,measure.qx,measure.qy,measure.moved=t,x,y,true
                state='moving'
            elseif t-measure.since>=.25 then
                state='focus_still'
            elseif measure.moved then
                state='moving'
            end
        end
        mapHint(state=='map_limit' and w*540/h or nil)
        recordEdge(state,t,dx,dy,mx,my,x,y)
    elseif measure then
        measure.since=nil
    end
    if settings.speed==0 and not keyboard then return end
    -- 以屏/秒为单位，在本帧内对速度指数逼近的曲线精确积分。换向和斜推也连续。
    local tau=.035
    local k=1-math.exp(-dt/tau)
    local target=speeds[settings.speed]/math.max(1,math.sqrt(dx*dx+dy*dy))
    local tx,ty=target*dx,target*dy
    if settings.smooth==0 then vx,vy=tx,ty end
    local sx=tx*dt+(vx-tx)*tau*k
    local sy=ty*dt+(vy-ty)*tau*k
    vx,vy=vx+(tx-vx)*k,vy+(ty-vy)*k
    if tx==0 and ty==0 and vx*vx+vy*vy<.0001 then vx,vy=0,0 end
    if math.abs(det)<.001 then return end
    look(x+100*(sx*w*by-sy*h*bx)/det,y+100*(sy*h*ax-sx*w*ay)/det)
end
local function stopInput()
    edgeArmed=false
    edges()
    cancelPanelDrag()
    M.up()
    stopDrag()
    stopEdge()
    if panelBuilt and panel.captured then panel.cancel() end
end
local function arrows()
    if not solo or not player.is_key_pressed then return 0,0 end
    local function key(k) return player:is_key_pressed(k) and 1 or 0 end
    return key('RIGHTARROW')-key('LEFTARROW'),key('UPARROW')-key('DOWNARROW')
end
local function tick()
    if paused then return end
    local t=now()
    local frameTime=edgeClock()
    local dt=frameTime-lastTick
    lastTick=frameTime
    if dt>.2 then stopInput(); return end
    dt=clamp(dt,0,.05)
    if lens and zoom and t>=nextAspect then
        nextAspect=t+.25
        local old=widthFactor
        resizeLens()
        if old~=widthFactor then y3.camera.set_distance(player,eye(zoom),0) end
    end
    if not panel.captured then zoomStep(dt) end
    if report then observe(report); report=nil end
    if centerEnd and t>=centerEnd then observe('CENTER'); centerEnd=nil end
    if panel.open then
        local d=attr('focus_distance')
        if d~=readback then readback=d; paint() end
    end
    local x,y=mouse()
    if not x or x~=x or y~=y then
        if measure then recordEdge('no_mouse',frameTime,measure.dx,measure.dy) end
        stopInput()
        return
    end
    if panelDrag or panel.open or panel.collapsed then
        if (panelDrag or panel.captured) and player.is_key_pressed and
            (player:is_key_pressed('LALT') or player:is_key_pressed('R_ALT') or
            player:is_key_pressed('LWIN') or player:is_key_pressed('RWIN')) then
            stopInput();return
        end
        if panelDrag then
            if x<0 or y<0 or x>1 or y>1 then stopInput() end
            return
        end
        panel.step(x,y,window())
        if preview then return end
    end
    local function edge(v) return v<=.015 and -1 or v>=.985 and 1 or 0 end
    local dx,dy=edge(x),edge(y)
    local kx,ky=arrows()
    local keyboard=not anchor and (kx~=0 or ky~=0)
    -- Y3 UI is bottom-up. A passive HUD hover must not veto the bottom pan strip.
    -- Keep clicks, wheel, panel capture, editing and the F1 transition independent.
    local bottom=y>=0 and y<=.015
    local input=panel.captured or M.typing() or M.blocked() or
        not keyboard and not bottom and not anchor and overHud and overHud() or false
    if not edgeArmed and dx==0 and dy==0 and not panel.captured then edgeArmed=true;edges() end
    if panelInput~=(input or keyboard) then panelInput=input or keyboard; edges() end
    if input or centerEnd then stopEdge();return end
    if keyboard then dx,dy=kx,ky end
    if x<0 or y<0 or x>1 or y>1 then
        -- 仅短暂容忍刚冲过窗口边缘的采样，越出过远即停。
        outAt=outAt or frameTime
        mapHint()
        if not anchor and settings.edge==1 then
            recordEdge('window_exit',frameTime,dx,dy,x,y)
        end
        if anchor or held or x<-.005 or y<-.005 or x>1.005 or y>1.005
            or frameTime-outAt>=.08 then stopInput(); return end
    else
        outAt=nil
    end
    local pushing=keyboard or edgeArmed and not anchor and settings.edge==1 and (dx~=0 or dy~=0)
    if not pushing then dx,dy=0,0 end
    if not pushing then mapHint() end
    if player.is_key_pressed and (held or anchor or pushing or vx~=0 or vy~=0) then
        if player:is_key_pressed('LALT') or player:is_key_pressed('R_ALT')
            or player:is_key_pressed('LWIN') or player:is_key_pressed('RWIN') then
            stopInput(); return
        end
        if held and t-held>.08 and not player:is_key_pressed('F1') then M.up() end
    end
    if pushing then interrupt() end
    if dt>0 and (pushing or measure or vx~=0 or vy~=0) then
        edgeStep(dx,dy,frameTime,dt,x,y,keyboard)
    end
    if held and not interrupted and not centerEnd and settings.follow==1 and t-held>=.40 then
        local p=heroPoint()
        if not p then M.up(); return end
        if not tracking then trace('FOLLOW'); tracking=true end
        look(p:get_x(),p:get_y())
    end
end

function M.init(owner,heroGetter,blockedByChecklist,onRestart,onSwitchWindow)
    if player then return end
    player,getHero,overHud=owner,heroGetter,blockedByChecklist
    restart,switchWindow=onRestart,onSwitchWindow
    bounds=y3.area.create_rectangle_area(y3.point.create(0,0),LIMIT*2,LIMIT*2)
    solo=y3.sync.isSingleMode()
    settings=solo and store.load() or store.default()
    if settings.seq>0 then status='已恢复设置' end
    trace('LOAD seq=%d distance=%d edge=%d speed=%d center_ms=%d follow=%d',
        settings.seq,settings.distance,settings.edge,settings.speed,settings.center_ms,settings.follow)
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
        if blockedByChecklist and blockedByChecklist() then return end
        stopEdge()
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
    -- 唯一点击入口在 field_hud 的不透明地图面板。
    if not solo then return end
    -- Keyboard panning follows the same projection as mouse panning.
    if y3.camera.set_keyboard_move_camera_speed then y3.camera.set_keyboard_move_camera_speed(player,0) end
    require 'camera_debug'(player,M,settings,save)
    if buildPanel() then paint() end
    for _,sign in ipairs({-1,1}) do
        y3.game:event(prefix..'鼠标-滚轮',sign<0 and 0xF3 or 0xF4,function(_,d)
            if mine(d) and (panel.open or not d.is_click_swallowed_by_ui) then M.wheel(sign) end
        end)
    end
    -- 轨道外松开没有控件事件时，由同一路本地鼠标事件收尾。
    y3.game:event(prefix..'鼠标-抬起','LEFT',function(_,d)
        if mine(d) and panel.captured then panel.release() end
    end)
    local function bindKey(key)
        y3.game:event('键盘-按下',key,function(_,d)
            if mine(d) and M.typing() then panel.key(key) end
        end)
    end
    for i=0,9 do bindKey('KEY_'..i); bindKey('NUM_'..i) end
    for _,k in ipairs({'MINUS','NUM_MINUS','PERIOD','NUM_PERIOD','ENTER','NUM_ENTER','BACKSPACE'}) do bindKey(k) end
    -- 客户端定时器用同一只时钟。F1 及回中时长仍使用游戏时间。
    if y3.ctimer and y3.ctimer.loop_frame and os.clock_banned and localFocus then
        edgeClock=os.clock_banned
        lastTick=edgeClock()
        y3.game:event('游戏-暂停',function() paused=true; stopInput() end)
        y3.game:event('游戏-恢复',function() lastTick=edgeClock(); paused=false end)
        y3.ctimer.loop_frame(1,tick)
        trace('EDGE_CLOCK client')
    elseif y3.timer then
        edgeClock=now
        lastTick=now()
        y3.timer.loop(.032,tick,'Abyss camera')
        trace('EDGE_CLOCK logic')
    end
end

return M
