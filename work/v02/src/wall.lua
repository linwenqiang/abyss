-- 独立九格墙与可穿行核心。确认时预扣，完工才改变占地、阻挡和追击路线。
local B=require 'buildings'
local M={}
local tower=require 'tower'
local LIMIT, STEP = B.limit,.05
local draft, routeTimer
local wall={parts={}}
local spill, coreLabels, unsupported = {}, {}, {}
local seconds=B.wall.seconds
local enemies,entries={},{}
local shownEntries=0
local paths, labels, built = {}, {}, {}
local wood=B.initialWood
local sourcePoints={}
local nextOrderId,refundedOrders=0,{}
function M.towerAt(p) return tower.pick(built.tower or {},p) end
function M.defend(t,fight) tower.tick(built.tower or {},enemies,t,fight) end
local function trace(msg,...)
    log.info('[AbyssWall] '..string.format(msg,...))
end
local function at(x,y) return y3.point.create(x,y) end
local function xy(p) return p:get_x(), p:get_y() end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function now() return y3.game.current_game_run_time() end
local function distance(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function gap(w,p)
    return math.max(math.abs(p:get_x()-w.x)-w.hx, math.abs(p:get_y()-w.y)-w.hy)
end
-- 表在本局内继续追加怪物；读实时位置，尸体与已移除单位都不占工地。
function M.configure(units,points,amount)
    enemies,entries=units,points
    shownEntries=amount or #points
end
local function primaryEntry()
    for _,p in ipairs(entries) do if p:get_y()==105 then return p end end
    return entries[1] or at(940,105)
end
function M.count(kind)
    local parts=built[kind or 'wall']
    return parts and #parts or 0
end
function M.wood() return wood end
function M.addWood(n)
    local delta=math.floor(tonumber(n) or 0)
    if delta>0 then wood=wood+delta end
    return wood
end
function M.setWood(n)
    local value=math.floor(tonumber(n) or 0)
    wood=math.max(0,value)
    return wood
end
function M.sources(points)
    sourcePoints={}
    if type(points)=='table' then
        for i,p in ipairs(points) do sourcePoints[i]=p end
    end
end
function M.isWorking()
    return draft~=nil and draft.site~=nil and draft.ticks~=nil
end
function M.previewing()
    return draft~=nil and draft.site==nil
end
function M.seconds() return seconds end
function M.setSeconds(value)
    value=tonumber(value)
    if not value or value~=value then return seconds end
    seconds=math.max(.5,math.min(5,math.floor(value*2+.5)/2))
    B.wall.seconds,B.core.seconds,B.tower.seconds=seconds,seconds,seconds
    -- 按已施工的真实时间更新。这里不结算，不改原开工时间和预扣记录。
    if draft then draft.duration=math.floor(seconds/STEP+.5) end
    return seconds
end
function M.yaw() return draft and draft.yaw end
function M.kind() return draft and draft.kind or nil end
function M.status() return draft and draft.status or nil end
function M.nearCore(hero)
    local core=built.core and built.core[1]
    return core~=nil and live(hero) and distance(hero:get_point(),at(core.x,core.y))<=B.core.radius
end
function M.canBuild(kind)
    local spec=B[kind or 'wall']
    if type(spec)~='table' or spec.enabled==false then return false,'暂未开放' end
    if M.count(kind)>=spec.max then return false,spec.name..'已建满' end
    if wood<spec.cost then return false,('建材不足'):format() end
    return true
end
function M.spawnOffset(hero)
    local x,y=xy(hero:get_point())
    local origin=primaryEntry()
    return origin:get_x()-x,origin:get_y()-y
end

local function blocked(p)
    local c=y3.ground.get_collision(p)
    if type(c)=='userdata' then c=y3.helper.tonumber(c) end
    return c==1 or c=='1' or c==nil
end
-- 线段与带余量的轴对齐矩形相交。两端在同一侧或平行时同样适用。
local function crosses(w,a,b,pad)
    local lo,hi=0,1
    local function slab(start,delta,r)
        if math.abs(delta)<.0001 then return math.abs(start)<=r end
        local l,h=(-r-start)/delta,(r-start)/delta
        if l>h then l,h=h,l end
        lo,hi=math.max(lo,l),math.min(hi,h)
        return lo<=hi
    end
    local ax,ay=xy(a)
    return slab(ax-w.x,b:get_x()-ax,w.hx+pad) and slab(ay-w.y,b:get_y()-ay,w.hy+pad)
end
-- 逐节判定，保留分散墙之间的真实通道。攻击结算线不使用寻路余量。
local function clear(layout,a,b,pad,fixed)
    for _,w in ipairs(layout.parts) do
        local radius=pad
        if pad>0 and not fixed then
            -- 已贴近墙的单位能沿墙离开。不能因起点位于安全余量内就判整条线不可走。
            radius=math.max(0,math.min(pad,gap(w,a)-1,gap(w,b)-1))
        end
        if crosses(w,a,b,radius) then return false end
    end
    return true
end
function M.lineClear(a,b) return clear(wall,a,b,0) end
local function room(layout,p)
    local value=math.huge
    for _,w in ipairs(layout.parts) do value=math.min(value,gap(w,p)) end
    return value
end

-- 最多五节墙。每一档余量只建一次可见图，最多二十个拐点。
-- 拐点比通行半径多留停步距离，避免引擎在距目标约 30 cm 处停步后卡住。
local TURN_RANGE=34
local function network(layout,pad)
    if layout[pad] then return layout[pad] end
    local nodes={}
    local reach=pad==100 and 160 or pad+TURN_RANGE+1
    for _,w in ipairs(layout.parts) do
        for _,dx in ipairs({-1,1}) do for _,dy in ipairs({-1,1}) do
            local x=math.max(-LIMIT,math.min(LIMIT,w.x+dx*(w.hx+reach)))
            local y=math.max(-LIMIT,math.min(LIMIT,w.y+dy*(w.hy+reach)))
            local p=at(x,y)
            local side=math.min(math.abs(x-w.x)-w.hx,math.abs(y-w.y)-w.hy)
            if side>pad+TURN_RANGE and room(layout,p)>pad+TURN_RANGE and not blocked(p) then
                local node={p=p,edges={}}
                for j,other in ipairs(nodes) do
                    if clear(layout,p,other.p,pad+TURN_RANGE) then
                        local d=distance(p,other.p)
                        node.edges[j]=d
                        other.edges[#nodes+1]=d
                    end
                end
                nodes[#nodes+1]=node
            end
        end end
    end
    layout[pad]=nodes
    return nodes
end

-- 可见直线优先。否则按总路程搜索，只交给引擎下一段，拐弯时按最新目标重选。
local function firstLeg(layout,a,b,pad)
    if clear(layout,a,b,pad) then return b end
    local nodes=network(layout,pad)
    local costs,first,visited={},{},{}
    for i,node in ipairs(nodes) do
        local d=distance(a,node.p)
        if d>TURN_RANGE and clear(layout,a,node.p,pad) then
            costs[i],first[i]=d,node.p
        end
    end
    local result,best=nil,math.huge
    for _=1,#nodes do
        local k,low=nil,best
        for i=1,#nodes do
            if not visited[i] and costs[i] and costs[i]<low then k,low=i,costs[i] end
        end
        if not k then break end
        visited[k]=true
        local node=nodes[k]
        local cost=low+distance(node.p,b)
        if cost<best and clear(layout,node.p,b,pad+TURN_RANGE) then result,best=first[k],cost end
        for j,length in pairs(node.edges) do
            if not visited[j] and (not costs[j] or low+length<costs[j]) then
                costs[j],first[j]=low+length,first[k]
            end
        end
    end
    return result
end

-- 能从窄口进出才允许建。通常绕开宽端，确有需要才收窄安全余量。
local widths={100,65,35,10}
local function route(layout,a,b,pad)
    for _,width in ipairs(widths) do
        if width<=pad then
            local p=firstLeg(layout,a,b,width)
            if p then return p,width end
        end
    end
end
local function reachable(layout,a,b)
    return firstLeg(layout,a,b,10)~=nil
end

local function standPoint(w,hero,layout,entry)
    local x,y=xy(hero)
    local dx=(x<w.x and -1 or 1)*(w.hx+B.standGap)
    local dy=(y<w.y and -1 or 1)*(w.hy+B.standGap)
    local sides={{dx,0},{-dx,0},{0,dy},{0,-dy}}
    if (w.spec.blocks and w.yaw==0) or (not w.spec.blocks and math.abs(y-w.y)>math.abs(x-w.x)) then
        sides={sides[3],sides[4],sides[1],sides[2]}
    end
    for _,offset in ipairs(sides) do
        local a,b=w.x+offset[1],w.y+offset[2]
        if math.abs(a)<=LIMIT and math.abs(b)<=LIMIT then
            local p=at(a,b)
            if not blocked(p) and room(wall,p)>65 and reachable(wall,hero,p)
                and (not w.spec.blocks or reachable(layout,entry,p)) then return p end
        end
    end
end

local function candidate(point)
    local d=draft
    if not point or not d or not live(d.hero) then return nil,'请指向地面' end
    local x,y=xy(point)
    if not (math.abs(x)<math.huge and math.abs(y)<math.huge) then return nil,'超出场地' end
    local w=B.pose(d.kind,x,y,d.yaw)
    if math.abs(w.x)+w.hx>LIMIT or math.abs(w.y)+w.hy>LIMIT then return w,'超出场地' end
    for _,parts in pairs(built) do for _,part in ipairs(parts) do
        if math.abs(w.x-part.x)<w.hx+part.hx and math.abs(w.y-part.y)<w.hy+part.hy then
            return w,'重叠'
        end
    end end
    for _,sp in ipairs(sourcePoints) do
        local sx,sy=xy(sp)
        if math.abs(w.x-sx)<w.hx+B.sourceHalf and math.abs(w.y-sy)<w.hy+B.sourceHalf then
            return w,'重叠'
        end
    end
    local hero=d.hero:get_point()
    if gap(w,hero)<B.actorGap then return w,'距单位过近' end
    if w.spec.blocks then
        -- 保护区可能重叠。仍保护全部入口，提示按落格后最近的入口判断。
        local closest,best=nil,math.huge
        for i,p in ipairs(entries) do
            if gap(w,p)<B.entryGap then
                local dist2=(w.x-p:get_x())^2+(w.y-p:get_y())^2
                if dist2<best then closest,best=i,dist2 end
            end
        end
        if closest and closest>shownEntries then return w,'距敌过近' end
        if closest or gap(w,d.spawn)<B.entryGap then return w,'距敌过近' end
    end
    for _,u in ipairs(enemies) do
        if live(u) and gap(w,u:get_point())<B.actorGap then return w,'距敌过近' end
    end
    for _,p in ipairs(w.cells) do
        if blocked(p) and not spill[p:get_x()*10000+p:get_y()] then return w,'地面阻挡' end
    end
    local layout=wall
    if w.spec.blocks then
        -- 同一格悬停只缓存静态连线。英雄和活怪的位置每次复查，提交时连线也重算。
        if d.site or not d.test or d.test.x~=w.x or d.test.y~=w.y then
            local parts={table.unpack(wall.parts)}
            parts[#parts+1]=w
            d.test={parts=parts,x=w.x,y=w.y}
        end
        layout=d.test
        if not reachable(layout,d.spawn,hero) then return w,'堵路' end
        for _,p in ipairs(entries) do
            if p~=d.spawn and not reachable(layout,d.spawn,p) then return w,'堵路' end
        end
        for _,u in ipairs(enemies) do
            if live(u) and not reachable(layout,d.spawn,u:get_point()) then return w,'堵路' end
        end
    end
    w.stand=standPoint(w,hero,layout,d.spawn)
    if not w.stand then return w,'施工点有阻挡' end
    return w
end

local function advance(u,path)
    if not live(u) then paths[u]=nil; return end
    if path.target and not live(path.target) then
        paths[u]=nil
        if path.via then u:stop() end
        return
    end
    local a,b=u:get_point(),path.dest or path.target:get_point()
    local pad=path.pad or path.clearance
    if path.via and distance(path.aim,b)>=125 then
        path.via,path.pad=nil,nil
        pad=path.clearance
    end
    if not clear(wall,a,b,pad) then
        if path.via and distance(a,path.via)>TURN_RANGE and clear(wall,a,path.via,pad) then
            if not u:is_moving() and now()-path.sent>=.3 then
                path.sent=now()
                u:move_to_pos(path.via,0)
            end
            return
        end
        local via,width=route(wall,a,b,pad)
        path.pad=width
        if via~=b then
            path.aim,path.direct=b,nil
            if via~=path.via or not path.stalled and not via
                or via and now()-path.sent>=.3 and not u:is_moving() then
                path.stalled=not via
                path.via,path.sent=via,now()
                if via then
                    u:move_to_pos(via,0)
                    trace('VIA t=%.2f actor=%s x=%.0f y=%.0f',path.sent,tostring(u:get_id()),xy(via))
                else
                    u:stop()
                    trace('NO_ROUTE t=%.2f actor=%s',path.sent,tostring(u:get_id()))
                end
            end
            return
        end
    end
    if path.target then
        -- 同目标高频巡检只更新路径。转进直追时发一次攻击，远处原地丢令才补发。
        local t=now()
        if path.direct then
            if distance(a,b)<=160 or u:is_moving() or (u.is_casting and u:is_casting()) then
                path.sent=t
                return
            end
            if t-path.sent<.9 then return end
        end
        path.via,path.direct,path.sent,path.stalled=nil,true,t,nil
        u:attack_target(path.target,0)
        trace('DIRECT t=%.2f actor=%s target=%s',t,tostring(u:get_id()),tostring(path.target:get_id()))
    else
        paths[u]=nil
        u:move_to_pos(b,0)
    end
end

local function command(u,target,dest,clearance)
    if not live(u) or (target and not live(target)) then
        if u then paths[u]=nil end
        return false
    end
    local path=paths[u]
    if not path or not target or path.target~=target then
        path={target=target,dest=dest,clearance=clearance}
        paths[u]=path
    end
    advance(u,path)
    return true
end
function M.hunt(beast,hero) return command(beast,hero,nil,100) end
function M.attack(hero,beast) return command(hero,beast,nil,65) end
function M.move(hero,dest)
    paths[hero]=nil
    if #wall.parts==0 then return false end
    if room(wall,dest)<65 or not reachable(wall,hero:get_point(),dest) then
        -- 落点在墙上，沿点击线回退到来向最近的可走位置。
        local start=hero:get_point()
        local pad=math.max(0,math.min(65,room(wall,start)-2))
        local x,y=xy(start)
        local dx,dy=dest:get_x()-x,dest:get_y()-y
        local lo,hi=0,1
        for i=1,12 do
            local t=(lo+hi)/2
            if not clear(wall,start,at(x+dx*t,y+dy*t),pad,true) then hi=t else lo=t end
        end
        dest=at(x+dx*lo,y+dy*lo)
    end
    return command(hero,nil,dest,65),dest
end
function M.stop(u) if u then paths[u]=nil end end
function M.busy(u) return paths[u]~=nil and paths[u].via~=nil end


local function clearModel(d)
    if d.model then
        d.deleteModel(d.model)
        d.model,d.deleteModel=nil,nil
    end
    d.mx,d.my,d.angle=nil,nil,nil
end
local function showModel(d,w)
    if d.kind=='tower' then return end
    if not w then clearModel(d); return end
    if d.mx==w.mx and d.my==w.my and d.angle==w.yaw then return end
    clearModel(d)
    if not GameAPI or math.abs(w.mx)>LIMIT or math.abs(w.my)>LIMIT then return end
    d.mx,d.my,d.angle=w.mx,w.my,w.yaw
    local p=at(w.mx,w.my).handle
    -- SDK 261203 分开声明了两对创建/销毁接口，场景版接收定点坐标与定点朝向。
    local ok,m
    if not unsupported.primary and not d.skipPrimary and GameAPI.create_model_on_point and GameAPI.delete_model_entity then
        ok,m=pcall(GameAPI.create_model_on_point,w.spec.model,p,w.yaw)
        if ok and m and m~=0 then
            d.model,d.deleteModel=m,GameAPI.delete_model_entity
            return
        end
        -- 实机 BlackBoxClient 缺该控制器，整局及 R 后都不会随鼠标逐格重试。
        d.skipPrimary=true
        unsupported.primary=not ok and tostring(m):find('model_entity_controller',1,true)~=nil
        trace('MODEL_RETRY kind=%s primary=%s',d.kind,tostring(m))
    end
    if not unsupported.scene and not d.skipScene and GameAPI.create_model_in_scene and GameAPI.destroy_model_in_scene then
        ok,m=pcall(GameAPI.create_model_in_scene,w.spec.model,p,Fix32(w.yaw))
        if ok and m and m~=0 then
            d.model,d.deleteModel=m,GameAPI.destroy_model_in_scene
            return
        end
        d.skipScene=true
        unsupported.scene=not ok and tostring(m):find('model_entity_controller',1,true)~=nil
        trace('MODEL_UNAVAILABLE kind=%s fallback=%s',d.kind,tostring(m))
    end
end

local function hide(pool)
    for _,n in pairs(pool) do n:set_visible(false) end
end
local function projector(pool,player,base)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    return function(i,p,text,size,r,g,b,offset,alpha)
        local n=pool[i]
        if not n then
            n=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_ui_size(200,50)
            n:set_z_order(base+i)
            n:set_text_alignment('中','中')
            pool[i]=n
        end
        local x,y=y3.game.world_pos_to_camera_pos(p)
        if wh<=0 or not x or not y or x<0 or y<0 or x>ww or y>wh then n:set_visible(false); return end
        n:set_pos(x*1080/wh,y*1080/wh+(offset or 0))
        n:set_font_size(size)
        n:set_text_color(r,g,b,alpha or 255)
        n:set_text(text)
        n:set_visible(true)
    end

end

-- Reuse the construction projection and grid, never create clickable debug nodes.
local probes={}
function M.diagnostics(player,p,grid,bounds,target,scale)
    if next(probes) then hide(probes) end
    if not p then return end
    local mark=projector(probes,player,4)
    if grid then
        local w=B.pose('wall',p:get_x(),p:get_y(),0)
        for i,cell in ipairs(w.cells) do mark(i,cell,'□',20,90,228,218) end
    end
    if bounds then
        mark(10,p,'⊹',20,245,225,152)
        if target then
            require('pointer').outline(target,scale,mark)
        end
    end
end

-- 无展示模型时使用独立的世界投影。完工后随镜头更新，不随新工地隐藏。
local function updateCore()
    local core=built.core and built.core[1]
    if not core or not core.marker then return end
    local mark=projector(coreLabels,core.marker,22)
    mark(1,core.center,'＋',32,105,251,163,0)
    mark(2,core.center,'治疗核心',17,178,255,207,26)
    for i,p in ipairs(core.ring) do mark(2+i,p,'●',9,113,238,163,0,150) end
end
local function draw(d,w,reason)
    local mark=projector(labels,d.player,50)
    hide(labels)
    if d.spec.blocks then
        mark(1,d.spawn,'▼ 来敌',20,255,156,97)
        for i,p in ipairs(entries) do
            if i<=shownEntries and p~=d.spawn then mark(39+i,p,'▼',16,255,156,97) end
        end
        if not d.site and #wall.parts==0 then mark(2,d.middle,'◇',27,255,230,153) end
    end
    if d.kind=='tower' then
        if not d.site then
            -- 射击塔预览的格、投影、标签由 tower_art 同步定位，施工后再显示进度。
            tower.preview(w,reason,d.player)
            return
        end
        tower.preview(nil)
    end
    if not w then return end
    local r,g,b=reason and 230 or 74,reason and 92 or 214,reason and 82 or 150
    -- 标记直接投影将要写入的格点，中心、站位、范围均从这个落位对象读取。
    for i,p in ipairs(w.cells) do
        mark(3+i,p,reason and '×' or '■',15,r,g,b,0,155)
    end
    local center=at(w.x,w.y)
    if not d.model and d.kind~='tower' then
        if d.spec.blocks then
            mark(3,center,reason and '×' or (w.yaw==90 and '┃' or '━━━'),22,r,g,b)
        else
            mark(3,center,reason and '×' or '＋',27,r,g,b)
        end
    end
    if d.ticks then
        local n=math.min(10,math.floor(10*d.ticks/d.duration))
        mark(13,center,string.rep('■',n)..string.rep('□',10-n),14,255,218,151,34)
    end
    mark(14,center,d.status,18,r,g,b,d.ticks and 56 or 40)
    if not reason and w.stand and not d.ticks then mark(15,w.stand,'◇ 施工',15,255,222,160) end
    if d.kind=='tower' then return end
    if d.spec.radius then
        for i=1,24 do
            local theta=i*math.pi/12
            local p=at(w.x+math.cos(theta)*d.spec.radius,w.y+math.sin(theta)*d.spec.radius)
            mark(15+i,p,'●',10,r,g,b,0,180)
        end
    end
end
local function dismantle(w)
    if w.kind=='tower' then tower.destroy(w);return end
    clearModel(w)
    if w.unit and w.unit:is_exist() then w.unit:remove() end
    for i=1,w.sealed or 0 do y3.ground.set_collision(w.cells[i],false,true,false) end
end
local function build(w,d)
    if w.kind=='tower' then tower.create(w,d.player);return end
    local adjacent={}
    if w.spec.unit then
        -- 物编建筑可能额外占用相邻一排。只标记本次创建前可走、创建后立即
        -- 发生变化的外圈格，不改地图原有阻挡，也不对其他位置放宽判定。
        for dx=-2,2 do for dy=-2,2 do
            if math.abs(dx)==2 or math.abs(dy)==2 then
                local p=at(w.x+dx*B.cell,w.y+dy*B.cell)
                if math.abs(p:get_x())<LIMIT and math.abs(p:get_y())<LIMIT and not blocked(p) then
                    adjacent[#adjacent+1]=p
                end
            end
        end end
        local origin=at(w.mx,w.my)
        local u=assert(y3.unit.create_unit(d.player,w.spec.unit,origin,w.yaw))
        w.unit=u
        u:set_name_show_type('无')
        u:set_alert_range(0)
        u:set_collision_radius(0)
        u:set_scale(w.spec.scale)
        for _,state in ipairs({'禁止普攻','无敌','无法被选中','无法被攻击','无视动态碰撞'}) do
            u:add_state(state)
        end
        -- 若引擎另做寻位，校正后再读；仍偏离时不留下错位实体与碰撞。
        if distance(u:get_point(),origin)>1 then
            u:set_point(origin,false)
            assert(distance(u:get_point(),origin)<=1,'unit origin differs from footprint')
        end
    elseif d.model then
        w.model,w.deleteModel=d.model,d.deleteModel
        d.model,d.deleteModel=nil,nil
    else
        w.marker,w.center,w.ring=d.player,at(w.x,w.y),{}
        for i=1,20 do
            local angle=i*math.pi/10
            w.ring[i]=at(w.x+math.cos(angle)*w.spec.radius,w.y+math.sin(angle)*w.spec.radius)
        end
    end
    if w.spec.blocks then
        for i,p in ipairs(w.cells) do
            y3.ground.set_collision(p,true,true,false)
            w.sealed=i
        end
        for _,p in ipairs(adjacent) do
            if blocked(p) then
                spill[p:get_x()*10000+p:get_y()]=true
                trace('NATIVE_EDGE x=%d y=%d',xy(p))
            end
        end
    end
end

local function refreshLayout(changed)
    if changed then
        wall={parts=built.wall}
        for u,path in pairs(paths) do
            path.via,path.stalled,path.pad=nil,nil,nil
            advance(u,path)
        end
    end
    updateCore()
    if not routeTimer then
        local active=paths
        routeTimer=y3.timer.loop(STEP,function()
            if paths~=active then return end
            if #wall.parts>0 then for u,path in pairs(paths) do advance(u,path) end end
            updateCore()
        end,'Abyss wall route')
    end
end
local function commit(d)
    if M.count(d.kind)>=d.spec.max then return false,d.spec.name..'已建满' end
    if d.paid~=d.spec.cost then return false,'建造费用已变化' end
    local part,reason=candidate(at(d.site.x,d.site.y))
    if reason then return false,reason end
    if part.x~=d.site.x or part.y~=d.site.y or part.yaw~=d.site.yaw then return false,'工地已变化' end
    if blocked(d.stand) then return false,'施工点有阻挡' end
    local success,err=pcall(build,d.site,d)
    if not success then
        dismantle(d.site)
        trace('WALL_ERROR kind=%s error=%s',d.kind,tostring(err))
        return false,'建造失败'
    end
    local parts=built[d.kind] or {}
    parts[#parts+1]=d.site
    built[d.kind]=parts
    d.paid=nil
    if d.spec.blocks or d.site.marker then refreshLayout(d.spec.blocks) end
    return true,d.spec.name..'已完工'
end

function M.cancel()
    local d=draft
    if not d then return end
    draft=nil
    tower.preview(nil)
    if d.paid and d.orderId and not refundedOrders[d.orderId] then
        refundedOrders[d.orderId]=true
        wood=wood+d.paid
        trace('REFUND order=%d kind=%s amount=%d wood=%d',d.orderId,d.kind,d.paid,wood)
        d.paid=nil
    end
    if d.timer then d.timer:remove() end
    clearModel(d)
    hide(labels)
    if d.site then
        M.stop(d.hero)
        if live(d.hero) then d.hero:stop() end
    end
end
local function finish(d,ok,reason)
    M.cancel()
    trace('FINISH kind=%s ok=%s wood=%d reason=%s',d.kind,tostring(ok),wood,reason)
    if d.done then d.done(ok,reason) end
end

local function tick(d)
    if draft~=d then return end
    if not live(d.hero) then finish(d,false,'角色无法施工');return end
    if not d.site then
        local ok,p=pcall(d.player.get_mouse_pos,d.player)
        local w,reason=candidate(ok and p or nil)
        if d.kind=='tower' and wood<d.spec.cost then reason='余木 '..wood..'，需 '..d.spec.cost end
        showModel(d,w)
        local hint
        if reason then hint='× '..reason
        elseif d.spec.blocks then
            hint='✓ '..(d.yaw==90 and '纵向' or '横向')..(crosses(w,d.hero:get_point(),d.spawn,0) and ' · 拦路' or '')
        else
            hint='✓ '..d.spec.cost..' 木 · 射程 '..d.spec.radius
        end
        d.status=reason and hint or ('可建 · '..hint)
        draw(d,w,reason)
        return
    end
    local dist=distance(d.hero:get_point(),d.stand)
    if not d.ticks then
        if dist<=B.arriveRange then
            M.stop(d.hero)
            d.hero:stop()
            d.ticks,d.startTime=0,now()
        else
            if dist<d.nearest-5 then d.nearest,d.stall=dist,0 end
            d.stall=d.stall+1
            if d.stall>=80 and not M.busy(d.hero) then finish(d,false,'无法到达工地');return end
            d.age=d.age+1
            if d.age>=1200 then finish(d,false,'无法到达工地');return end
        end
    elseif dist>B.interruptRange then
        finish(d,false,'施工已中断')
        return
    else
        -- 引擎按帧分派定时器，用局内时间核对当前工时，避免帧率改变实际时长。
        d.ticks=math.floor((now()-d.startTime+.00001)/STEP)
        if d.ticks>=d.duration then
            finish(d,commit(d))
            return
        end
    end
    if d.ticks then d.status=('施工 %d%%'):format(math.floor(100*d.ticks/d.duration)) end
    draw(d,d.site)
end

function M.begin(player,hero,kind,yaw)
    if not live(hero) then return false,'角色无法施工' end
    if draft then return false,'正在建造' end
    kind=kind or 'wall'
    local ok,why=M.canBuild(kind)
    if not ok and not (kind=='tower' and why=='建材不足') then return false,why end
    local spec=B[kind]
    M.stop(hero)
    local spawn=primaryEntry()
    local d={player=player,hero=hero,spawn=spawn,middle=at((spawn:get_x()-260)/2,(spawn:get_y()+105)/2),
        kind=kind,spec=spec,yaw=spec.rotate and (yaw~=nil and yaw or spec.yaw) or spec.yaw,
        duration=math.floor(spec.seconds/STEP+.5)}
    draft=d
    trace('PREVIEW kind=%s wood=%d',kind,wood)
    tick(d)
    d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss wall site')
    return true
end
function M.rotate()
    if not draft or draft.site or not draft.spec.rotate then return false,'仅墙体预览可旋转' end
    draft.yaw=draft.yaw==90 and 0 or 90
    tick(draft)
    return true
end
function M.place(point,onDone)
    local d=draft
    if not d then return false,'请先选择建筑' end
    if d.site then return false,'正在施工' end
    local w,reason=candidate(point)
    showModel(d,w)
    local allowed,why=M.canBuild(d.kind)
    if not allowed then reason=why end
    if reason then
        d.status=reason
        trace('REJECT kind=%s reason=%s',d.kind,reason)
        draw(d,w,reason)
        return false,reason
    end
    nextOrderId=nextOrderId+1
    d.orderId=nextOrderId
    d.paid=d.spec.cost
    wood=wood-d.paid
    d.site,d.done,d.stand=w,onDone,w.stand
    d.nearest,d.stall,d.age=math.huge,0,0
    d.status='走近工地'
    trace('PLACE order=%d kind=%s x=%d y=%d yaw=%d model=%s paid=%d wood=%d',d.orderId,d.kind,w.x,w.y,w.yaw,tostring(d.model~=nil),d.paid,wood)
    draw(d,w)
    if not M.move(d.hero,w.stand) then d.hero:move_to_pos(w.stand,0) end
    return true,nil,d.orderId
end
function M.reset()
    tower.reset()
    M.cancel()
    if routeTimer then routeTimer:remove(); routeTimer=nil end
    paths={}
    for _,parts in pairs(built) do for _,part in ipairs(parts) do dismantle(part) end end
    hide(coreLabels)
    wall,built,wood,spill={parts={}},{},B.initialWood,{}
    enemies,entries,sourcePoints={},{},{}
    nextOrderId,refundedOrders=0,{}
end
return M
