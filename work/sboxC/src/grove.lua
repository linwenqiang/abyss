-- 西侧资源、完工建筑的生产和战斗表现。失去焦点、重开后不保留旧定时器。
local cfg=require 'sandbox'
local wall=require 'wall'
local M={nodes={},rate=0}
local labels,shots,owner,hero,notify={},{}
local function point(x,y) return y3.point.create(x,y) end
local function dist(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function label(i,p,text,dy,c,font)
    local v=labels[i]
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local x,y=y3.game.world_pos_to_camera_pos(p)
    if not x or not y or h<=0 or x<0 or x>w or y<.16*h or y>.95*h then
        if v then v:set_visible(false) end
        return
    end
    if not v then
        v=y3.ui.get_ui(owner,'CommandHUD'):create_child('文本')
        v:set_intercepts_operations(false)
        v:set_anchor(.5,.5)
        v:set_ui_size(255,44)
        v:set_text_alignment('中','中')
        v:set_z_order(38)
        labels[i]=v
    end
    v:set_pos(x*1080/h,y*1080/h+dy)
    v:set_font_size(font or 18)
    v:set_text_color(c[1],c[2],c[3],255)
    v:set_text(text)
    v:set_visible(true)
end
local green,amber,ice,red={174,254,159},{255,211,120},{131,247,255},{255,130,91}
function M.bolt(a,b,t,dmg,tint)
    if #shots>=32 then table.remove(shots,1) end
    shots[#shots+1]={a=a,b=b,t=t,hit=dmg,color=tint=='spit' and green or tint=='burst' and red or amber}
end
function M.draw(t,enemies,stats,target,hovered)
    local index=0
    local function show(...)
        index=index+1
        label(index,...)
    end
    for _,n in ipairs(M.nodes) do
        local s='活木 '..n.left..'   右键采集'
        if n.station then s=('采集站   %d 秒 +%d木'):format(math.ceil(n.remaining or 0),cfg.wood.auto)
        elseif n.left==0 then s=('再生 %d 秒'):format(math.ceil(math.max(0,n.empty+cfg.wood.regen-t)))
        elseif n==M.active then s=M.progress end
        show(n.p,s,64,n.station and ice or green)
    end
    for _,u in ipairs(enemies) do
        if live(u) then
            local d=stats[u]
            local name=cfg.names[d.id]..' '..d.index
            if u==target then name='◆ '..name end
            show(u:get_point(),name..'  '..math.ceil(u:get_hp()),44*d.values.scale,u==target and amber or u==hovered and red or ice,16)
        end
    end
    for i=#shots,1,-1 do
        local v=shots[i]
        local dt=t-v.t
        if dt>.55 then table.remove(shots,i)
        elseif dt<.22 then
            local f=dt/.22
            local x,y=v.a:get_x(),v.a:get_y()
            show(point(x+(v.b:get_x()-x)*f,y+(v.b:get_y()-y)*f),'●',32*(1-f)+35*math.sin(math.pi*f),v.color,23)
        else show(v.b,'−'..v.hit,36+(dt-.22)*105,v.color,20) end
    end
    for i,v in pairs(labels) do if i>index then v:set_visible(false) end end
end
function M.hide()
    shots={}
    for _,v in pairs(labels) do v:set_visible(false) end
end
function M.stop()
    M.active,M.progress=nil,nil
end
function M.reset(p,h,say)
    owner,hero,notify=p,h,say
    M.stop()
    for _,n in ipairs(M.nodes) do if n.u and n.u:is_exist() then n.u:remove() end end
    M.hide()
    M.nodes,shots,M.rate={},{},0
    local points={point(-765,105),point(-980,680),point(-860,-545)}
    wall.sources(points)
    for i,pos in ipairs(points) do
        local u=y3.unit.create_unit(owner,520020,pos,i*50)
        if u then
            u:set_name_show_type('无')
            u:set_alert_range(0)
            for _,state in ipairs({'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','无视动态碰撞','AI无视'}) do u:add_state(state) end
            u:replace_model(134226312)
            u:set_scale(.24)
            if u.handle then pcall(function() u.handle:api_hide_head_bar(true);u.handle:api_set_unit_is_mini_map_show(false) end) end
        end
        M.nodes[i]={p=pos,u=u,left=cfg.wood.stock}
    end
end
function M.pick(p)
    if not p then return end
    for _,n in ipairs(M.nodes) do if dist(n.p,p)<=132 then return n end end
end
function M.begin(n,t)
    if n.station then notify('采集站已接管此处');return false end
    if n.left<=0 then notify('此处已采空 · 可换另一处活木');return false end
    wall.stop(hero)
    hero:stop()
    M.active,M.progress=n,'前往活木'
    n.deadline,n.started,n.best=t+5,nil,math.huge
    if not wall.move(hero,n.p) then hero:move_to_pos(n.p,0) end
    return true
end
local function gather(n,t)
    local d=dist(hero:get_point(),n.p)
    if d>165 then
        if d<n.best-10 then n.best,n.deadline=d,t+4 end
        if t>n.deadline or n.started then notify('采集中断 · 请检查通路');M.stop() end
        return
    end
    if not n.started then
        wall.stop(hero)
        hero:stop()
        n.started=t
    end
    local progress=math.min(1,(t-n.started)/cfg.wood.seconds)
    M.progress=('采集 %d%% · 剩 %d 木'):format(math.floor(progress*100),n.left)
    if progress>=1 then
        local count=math.min(n.left,cfg.wood.yield)
        n.left=n.left-count
        wall.addWood(count)
        n.started=t
        notify('木材 +'..count..'  ·  右键地面离开')
        log.info(('[Grove] HAND +%d balance=%d'):format(count,wall.wood()))
        if n.left==0 then n.empty=t;M.stop() end
    end
end
local function near(u,w)
    local p=u:get_point()
    return ((p:get_x()-w.x)^2+(p:get_y()-w.y)^2)^.5
end
local function hit(u,dmg,w,t)
    if not live(u) then return end
    local pt=u:get_point()
    local health=u:get_hp()
    if health<=dmg then u:kill_by(w.unit or hero) else u:set_hp(health-dmg) end
    if w.kind~='trap' then M.bolt(point(w.x,w.y),pt,t,dmg,w.kind) end
    log.info(('[Grove] %s target=%d hp=%g damage=%d'):format(w.kind,u:get_id(),health,dmg))
end
function M.step(t,enemies,stats)
    M.rate=0
    for _,w in ipairs(wall.list('station')) do
        local n=M.nodes[w.source]
        if n then
            n.station=w
            if M.active==n then M.stop() end
            local interval=w.spec.interval
            M.rate=M.rate+60*cfg.wood.auto/interval
            w.last=w.last or t
            if t>=w.last+interval then
                wall.addWood(cfg.wood.auto)
                w.last=t
                log.info(('[Grove] AUTO +%d balance=%d'):format(cfg.wood.auto,wall.wood()))
            end
            n.remaining=math.max(0,w.last+interval-t)
        end
    end
    for _,n in ipairs(M.nodes) do
        if n.left==0 and not n.station and t>=n.empty+cfg.wood.regen then n.left=cfg.wood.stock end
    end
    if M.active then gather(M.active,t) end
    for _,kind in ipairs({'tower','burst','trap'}) do
        for _,w in ipairs(wall.list(kind)) do
            local a=w.spec
            if not w.last or t>=w.last+a.interval then
                local target,r=nil,a.radius
                for _,u in ipairs(enemies) do
                    if live(u) and near(u,w)<=r then target,r=u,near(u,w) end
                end
                if target then
                    w.last=t
                    if kind=='tower' then hit(target,a.damage,w,t)
                    else
                        local center=target:get_point()
                        for _,u in ipairs(enemies) do
                            if live(u) and (kind=='trap' and near(u,w)<=a.radius or kind=='burst' and dist(center,u:get_point())<=a.splash) then
                                if kind=='trap' then
                                    stats[u].slowUntil=t+1.25
                                    stats[u].slow=a.slow
                                end
                                hit(u,a.damage,w,t)
                            end
                        end
                    end
                end
            end
        end
    end
end
return M
