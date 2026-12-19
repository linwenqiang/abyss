-- 西侧资源、完工建筑的生产和战斗表现。失去焦点、重开后不保留旧定时器。
local cfg=require 'sandbox'
local wall=require 'wall'
local B=require 'buildings'
local ring=require 'range_ring'
local treeScale=.32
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
function M.draw(t,enemies,stats,target,hovered,focus)
    -- 预览和选中建筑共用投影层，场上只保留一个含义明确的范围。
    if cfg.showRange~=false and live(focus) and stats[focus] and not wall.previewing() then
        local p=focus:get_point()
        local radius=focus:get_attr('攻击范围')*(stats[focus].unitRange or 1)
        ring.show(owner,{x=p:get_x(),y=p:get_y(),spec={radius=radius}},'enemy')
    else
        ring.clear('enemy')
    end
    local index=0
    local function show(...)
        index=index+1
        label(index,...)
    end
    for _,n in ipairs(M.nodes) do
        local s='活木 '..n.left
        if n.left==0 then s=('再生 %d 秒'):format(math.ceil(math.max(0,n.empty+cfg.wood.regen-t)))
        elseif n.station then s=('采集站   %d 秒 +%d木'):format(math.ceil(n.remaining or 0),math.min(n.left,cfg.wood.auto))
        elseif n==M.active then s=M.progress end
        show(n.p,s,82,n==M.active and amber or n.station and ice or green,n==M.active and 21 or 18)
        if n.hitAt and t-n.hitAt<.55 then
            show(n.p,'+'..n.gain..' 木',118+(t-n.hitAt)*90,amber,25)
        end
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
    ring.clear('enemy')
    shots={}
    for _,v in pairs(labels) do v:set_visible(false) end
end
function M.stop()
    local n=M.active
    if n and n.playing and live(hero) and hero.stop_animation then hero:stop_animation('attack1') end
    if n then n.playing,n.swing,n.started=nil,nil,nil end
    M.active,M.progress=nil,nil
end
function M.reset(p,h,say)
    M.stop()
    owner,hero,notify=p,h,say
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
            u:set_scale(treeScale)
            if u.handle then pcall(function() u.handle:api_hide_head_bar(true);u.handle:api_set_unit_is_mini_map_show(false) end) end
        end
        M.nodes[i]={p=pos,u=u,left=cfg.wood.stock,capacity=cfg.wood.stock}
    end
end
-- 放置时只让树干截获点选。树冠后方可能是合法工地。
function M.pickBase(p)
    if not p then return end
    for _,n in ipairs(M.nodes) do
        if dist(n.p,p)<=B.sourceHalf then return n end
    end
end
function M.pick(p)
    if not p then return end
    for _,n in ipairs(M.nodes) do
        local x,y=n.p:get_x(),n.p:get_y()
        local dx,dy=p:get_x()-x,p:get_y()-y
        if dx*dx+dy*dy<=132^2 then return n end
        -- FernRoot 顶部离地 366.58 厘米，树冠横向约 884 厘米，均按模型比例缩放。
        if dx*dx+dy*dy<=400^2 then
            local ox,oy=B.topOffset(x,y,366.58*treeScale)
            if ((dx-ox)/(442*treeScale+10))^2+((dy-oy)/(361*treeScale+10))^2<=1 then return n end
        end
    end
end
local gather
function M.begin(n,t)
    if n.station then notify('采集站已接管此处');return false end
    if n.left<=0 then notify('此处已采空 · 可换另一处活木');return false end
    if M.active==n then return true end
    M.stop()
    wall.stop(hero)
    hero:stop()
    M.active,M.progress=n,'前往活木'
    n.deadline,n.started,n.best=t+5,nil,math.huge
    if dist(hero:get_point(),n.p)<=165 then gather(n,t)
    elseif not wall.move(hero,n.p) then hero:move_to_pos(n.p,0) end
    return true
end
local function face(p,n)
    if hero.set_facing and p.get_angle_with and dist(p,n.p)>1 then
        hero:set_facing(p:get_angle_with(n.p),0)
    end
end
local function collect(n,t,amount,source)
    local count=math.min(n.left,amount)
    n.left=n.left-count
    if n.left==0 then n.empty=t end
    wall.addWood(count)
    n.hitAt,n.gain=t,count
    if n.u and n.u:is_exist() then
        n.u:set_scale(treeScale*.9)
        n.restore=t+.12
    end
    log.info(('[Grove] %s +%d balance=%d'):format(source,count,wall.wood()))
end
gather=function(n,t)
    if not live(hero) then M.stop();return end
    local p=hero:get_point()
    local d=dist(p,n.p)
    if d>165 then
        if d<n.best-10 then n.best,n.deadline=d,t+4 end
        if t>n.deadline or n.started then notify('采集中断 · 请检查通路');M.stop() end
        return
    end
    if not n.started then
        wall.stop(hero)
        hero:stop()
        face(p,n)
        n.started=t
    elseif hero:is_moving() then
        M.stop()
        return
    end
    -- 520010 的 attack1 前摇 .2、后摇 .5。只播放模型动作，时钟随游戏变速。
    -- 已起手的这一击锁定落点，避免调短用时时跳过挥击、调长时重复播放。
    local seconds=cfg.wood.seconds
    local due=n.swing or n.started+seconds
    if not n.swing and due-t<=math.min(.32,seconds*.28) then
        face(p,n)
        local windup=math.max(.09,due-t)
        n.swing=t+windup
        if hero.play_animation then
            hero:play_animation('attack1',.2/windup,0,-1,false,true,0)
            n.playing=true
        end
    end
    if n.swing and t+1e-6>=n.swing then
        collect(n,t,cfg.wood.yield,'HAND')
        n.started,n.swing=t,nil
        if n.left==0 then
            n.playing=nil -- 最后一击自然收势，非循环动作自行返回待机
            M.stop()
        end
    end
    if M.active then
        local progress=(t-n.started)/((n.swing or n.started+seconds)-n.started)
        M.progress=('%s %d%% · 剩 %d 木'):format(n.swing and '挥斧' or '砍伐',math.min(99,math.floor(progress*100)),n.left)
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
    for _,n in ipairs(M.nodes) do
        if n.restore and t>=n.restore then
            if n.u:is_exist() then n.u:set_scale(treeScale) end
            n.restore=nil
        end
        if n.left==0 and t>=n.empty+cfg.wood.regen then
            n.left,n.capacity,n.empty=cfg.wood.stock,cfg.wood.stock,nil
            if n.station then n.station.last=t end
        end
    end
    for _,w in ipairs(wall.list('station')) do
        local n=M.nodes[w.source]
        if n then
            n.station=w
            if M.active==n then M.stop() end
            local interval=w.spec.interval
            w.last=w.last or t
            if n.left>0 and t>=w.last+interval then
                collect(n,t,cfg.wood.auto,'AUTO')
                w.last=t
            end
            if n.left>0 then
                M.rate=M.rate+60*cfg.wood.auto/interval
                n.remaining=math.max(0,w.last+interval-t)
            else
                n.remaining=math.max(0,n.empty+cfg.wood.regen-t)
            end
        end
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
                w.target=target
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
