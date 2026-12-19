-- C 沙盒。确认及追加时预占木料与格子，施工逐项复核，完工才写入地面阻挡。
local B=require 'buildings'
local ring=require 'range_ring'
local M={}
local LIMIT, STEP = B.limit,.05
local draft, routeTimer
local wall={parts={}}
local sources,queuedLabels={},{}
local seconds=B.wall.seconds
local enemies,entries={},{}
local shownEntries=0
local paths, labels, built = {}, {}, {}
local wood=B.initialWood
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
    if draft and entries[1] then draft.spawn,draft.test=entries[1],nil end
end
local function primaryEntry()
    return entries[1] or at(940,105)
end
function M.count(kind)
    local parts=built[kind or 'wall']
    return parts and #parts or 0
end
function M.list(kind) return built[kind or 'wall'] or {} end
function M.queueCount() return draft and #draft.jobs or 0 end
function M.sources(points) sources=points or {} end
function M.addWood(delta)
    wood=math.max(0,wood+delta)
    return wood
end
function M.wood() return wood end
function M.seconds() return seconds end
function M.setSeconds(value)
    value=tonumber(value)
    if not value or value~=value then return seconds end
    seconds=math.max(.5,math.min(5,math.floor(value*2+.5)/2))
    for _,spec in pairs(B) do
        if type(spec)=='table' and spec.seconds then spec.seconds=seconds end
    end
    return seconds
end
function M.yaw() return draft and draft.yaw end
function M.kind() return draft and draft.kind or nil end
function M.status() return draft and draft.status or nil end
function M.previewing() return draft and (#draft.jobs==0 or draft.shift) end
function M.inspect(p)
    if not p then return end
    local x,y=xy(p)
    local best,margin=nil,15
    local function consider(w)
        local dx,dy=x-w.x,y-w.y
        local g=math.max(math.abs(dx)-w.hx,math.abs(dy)-w.hy)
        -- 地格优先。上半部只补拾取，不改寻路、射程或碰撞。
        if g>0 and margin>=0 and g<600 then
            local s=w.spec
            local ox,oy=B.topOffset(w.mx,w.my,s.sizeCm[3]*(s.height or s.scale))
            local f=math.max(0,math.min(1,(dx*ox+dy*oy)/math.max(1,ox*ox+oy*oy)))
            -- 上沿按实际缩放后的包围盒拾取。薄墙旋转后窄边也需随之交换。
            local hx,hy=s.sizeCm[1]*s.scale/2,s.sizeCm[2]*(s.depth or s.scale)/2
            if w.yaw==90 then hx,hy=hy,hx end
            local side=math.max(math.abs(dx-ox*f)-hx,math.abs(dy-oy*f)-hy)
            g=math.min(g,math.max(1,side))
        end
        if g<=margin then best,margin=w,g end
    end
    if draft then for _,w in ipairs(draft.jobs) do consider(w) end end
    for _,parts in pairs(built) do
        for _,w in ipairs(parts) do if live(w.unit) then consider(w) end end
    end
    return best
end
function M.details(w)
    if w and draft then
        for i,job in ipairs(draft.jobs) do
            if w==job then
                return {kind=w.kind,spec=w.spec,working=true,valid=true,
                    progress=i==1 and draft.progress or nil,
                    status=i==1 and draft.status or ('排队第 %d 项'):format(i)}
            end
        end
    end
    if w and live(w.unit) then
        for _,part in ipairs(M.list(w.kind)) do
            if w==part then
                return {kind=w.kind,spec=w.spec,working=false,valid=true,status='已完工'}
            end
        end
    end
    return {valid=false,working=false,status=''}
end
local selected,selectionTimer
local function refreshSelection()
    if M.previewing() then return end
    if selected and not M.details(selected).valid then M.highlight(nil);return end
    if selected then ring.show(selected.player,selected,'selected') else ring.clear() end
end
function M.highlight(w)
    if w and not M.details(w).valid then w=nil end
    if selected==w then return end
    selected=w
    if selectionTimer then selectionTimer:remove();selectionTimer=nil end
    refreshSelection()
    if w and w.spec.radius>0 then
        selectionTimer=y3.timer.loop(STEP,refreshSelection,'Abyss selected range')
    end
end
function M.nearCore(hero)
    if not live(hero) then return false end
    for _,core in ipairs(M.list('core')) do
        if distance(hero:get_point(),core.center)<=core.spec.radius then return true end
    end
    return false
end
local function price(spec) return B.free and 0 or spec.cost end
function M.canBuild(kind)
    kind=kind or 'wall'
    local spec=B[kind]
    if type(spec)~='table' or not spec.cols then return false,'请选择建筑' end
    local n=M.count(kind)+(draft and draft.kind==kind and #draft.jobs or 0)
    if n>=spec.max then return false,spec.name..'已建满' end
    if kind=='station' and n>=#sources then return false,'没有空闲活木' end
    if wood<price(spec) then return false,('还差 %g 木'):format(price(spec)-wood) end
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
-- 线段与轴对齐矩形的三个分离轴。端点每条线只读一次，避免建造预览反复调用引擎。
local abs,max,min=math.abs,math.max,math.min
local function intersects(w,ax,ay,bx,by,pad)
    local hx,hy=w.hx+pad,w.hy+pad
    local x,y=ax-w.x,ay-w.y
    if (x>hx and bx>w.x+hx) or (x< -hx and bx<w.x-hx)
    or (y>hy and by>w.y+hy) or (y< -hy and by<w.y-hy) then return false end
    local dx,dy=bx-ax,by-ay
    return abs(x*dy-y*dx)<=hx*abs(dy)+hy*abs(dx)
end
local function crosses(w,a,b,pad)
    return intersects(w,a:get_x(),a:get_y(),b:get_x(),b:get_y(),pad)
end
local function clearance(w,x,y)
    return max(abs(x-w.x)-w.hx,abs(y-w.y)-w.hy)
end
local function clear(layout,a,b,pad,fixed)
    local ax,ay=xy(a)
    local bx,by=xy(b)
    for _,w in ipairs(layout.parts) do
        local radius=pad
        if pad>0 and not fixed then
            -- 保留贴墙单位的离开路径，攻击结算线不额外膨胀。
            radius=max(0,min(pad,clearance(w,ax,ay)-1,clearance(w,bx,by)-1))
        end
        if intersects(w,ax,ay,bx,by,radius) then return false end
    end
    return true
end
function M.lineClear(a,b) return clear(wall,a,b,0) end
local function room(layout,p)
    local x,y=xy(p)
    local value=math.huge
    for _,w in ipairs(layout.parts) do value=min(value,clearance(w,x,y)) end
    return value
end

-- 墙、塔、站共享绕行图。每档余量仅在实际需要绕行时建立。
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
                nodes[#nodes+1]={p=p,edges={}}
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
        if not node.linked then
            for j,other in ipairs(nodes) do
                if j~=k and not other.linked and clear(layout,node.p,other.p,pad+TURN_RANGE,true) then
                    local length=distance(node.p,other.p)
                    node.edges[j],other.edges[k]=length,length
                end
            end
            node.linked=true
        end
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
    if clear(layout,a,b,10) then return true end
    -- 选址只需证明连通，找到一处可用拐点便停止；多折路线沿用实际移动搜索。
    for _,node in ipairs(network(layout,10)) do
        if clear(layout,a,node.p,10) and clear(layout,node.p,b,10+TURN_RANGE)
            and distance(a,node.p)>TURN_RANGE then return true end
    end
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

local function overlap(w,other)
    return math.abs(w.x-other.x)<w.hx+other.hx and math.abs(w.y-other.y)<w.hy+other.hy
end
-- 预览选择最近的未接管活木，确认后绑定同一棵，等待期间不偷偷改源。
local function chooseSource(w,job)
    local used={}
    for _,part in ipairs(M.list('station')) do used[part.source]=true end
    for _,part in ipairs(draft.jobs) do if part~=job then used[part.source]=true end end
    local best=math.huge
    for i,p in ipairs(sources) do
        if not used[i] and (not job or job.source==i) then
            local dist=distance(w.center,p)
            if dist<=w.spec.radius and dist<best then w.source,best=i,dist end
        end
    end
    return w.source
end
local function candidate(point,yaw,job,walking)
    local d=draft
    if not point or not d or not live(d.hero) then return nil,'请指向地面' end
    local x,y=xy(point)
    if not (math.abs(x)<math.huge and math.abs(y)<math.huge) then return nil,'超出场地' end
    local w=B.pose(d.kind,x,y,yaw or d.yaw)
    w.center=at(w.x,w.y)
    if math.abs(w.x)+w.hx>LIMIT or math.abs(w.y)+w.hy>LIMIT then return w,'超出场地' end
    for _,parts in pairs(built) do for _,part in ipairs(parts) do
        if overlap(w,part) then return w,'与'..part.spec.name..'重叠' end
    end end
    for _,part in ipairs(d.jobs) do
        if part~=job and overlap(w,part) then return w,'工地已预留' end
    end
    for _,p in ipairs(sources) do
        if gap(w,p)<B.sourceHalf then return w,'与活木重叠' end
    end
    if d.kind=='station' and not chooseSource(w,job) then
        return w,('距空闲活木须≤%g'):format(w.spec.radius)
    end
    local hero=d.hero:get_point()
    if not walking and gap(w,hero)<B.actorGap then return w,'离角色太近' end
    if w.spec.blocks then
        for i,p in ipairs(entries) do
            if gap(w,p)<B.entryGap then
                return w,i>shownEntries and '来敌预留区，请换个位置' or '挡住了出生点'
            end
        end
        if gap(w,d.spawn)<B.entryGap then return w,'挡住了出生点' end
    end
    for _,u in ipairs(enemies) do
        if live(u) and gap(w,u:get_point())<B.actorGap then return w,'敌人占用工地' end
    end
    for _,p in ipairs(w.cells) do
        if blocked(p) then return w,'地面有阻挡' end
    end
    local layout=wall
    if w.spec.blocks then
        -- 追加时考虑所有已承诺的未来路障。开工及完工只看当下的实际阻挡，
        -- 下一项的临时站位可在本项完工后重新选择。
        if job or not d.test or d.test.x~=w.x or d.test.y~=w.y or d.test.yaw~=w.yaw then
            local parts={table.unpack(wall.parts)}
            if not job then for _,part in ipairs(d.jobs) do parts[#parts+1]=part end end
            parts[#parts+1]=w
            layout={parts=parts,x=w.x,y=w.y,yaw=w.yaw}
            if not job then d.test=layout end
        else layout=d.test end
        if not walking and not reachable(layout,d.spawn,hero) then return w,'会封住退路' end
        for _,p in ipairs(entries) do
            if p~=d.spawn and not reachable(layout,d.spawn,p) then return w,'会封住入口' end
        end
        for _,p in ipairs(sources) do
            if not reachable(layout,d.spawn,p) then return w,'会封住活木' end
        end
        for _,u in ipairs(enemies) do
            if live(u) and not reachable(layout,d.spawn,u:get_point()) then return w,'会困住敌人' end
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
function M.nextWaypoint(u)
    local path=paths[u]
    if not path or path.stalled then return nil end
    return path.via or path.dest or (live(path.target) and path.target:get_point() or nil)
end
function M.busy(u) return paths[u]~=nil and paths[u].via~=nil end


-- 同版场景模型接口在部分客户端缺控制器。沿用实测的 520020 零碰撞载体，
-- 预览、蓝图和实体独立于敌人表，永远不参与索敌、受击、原生占格。
local function removeUnit(holder)
    local u=holder.unit
    holder.unit=nil
    if u and u:is_exist() then u:remove() end
end
local function model(holder,w,player,tint)
    local u=holder.unit
    local origin=at(w.mx,w.my)
    if not u or not u:is_exist() then
        u=assert(y3.unit.create_unit(player,B.carrier,origin,w.yaw),'载体创建失败')
        holder.unit=u
        -- 520020 默认显示小地图。仅完工实体保留图标，预览转工地复用同一隐藏载体。
        if holder~=w and u.handle and u.handle.api_set_unit_is_mini_map_show then
            u.handle:api_set_unit_is_mini_map_show(false)
        end
        u:set_name_show_type('无')
        u:set_alert_range(0)
        u:set_collision_radius(0)
        for _,state in ipairs({'禁止普攻','禁止移动','AI无视','无敌','无法被选中','无法被攻击','无视动态碰撞'}) do
            u:add_state(state)
        end
        if u.handle and u.handle.api_hide_head_bar then u.handle:api_hide_head_bar(true) end
        u:replace_model(w.spec.model)
        local s=w.spec
        if (s.depth or s.height) and u.set_unit_scale then
            u:set_unit_scale(s.scale,s.depth or s.scale,s.height or s.scale)
        else u:set_scale(s.scale) end
        holder.angle,holder.tint=w.yaw,nil
    end
    if holder.angle~=w.yaw then u:set_facing(w.yaw,0);holder.angle=w.yaw end
    if distance(u:get_point(),origin)>1 then
        u:set_point(origin,false)
        assert(distance(u:get_point(),origin)<=1,'载体偏离占地')
    end
    if tint and holder.tint~=tint then
        local r,g,b=84,241,151
        if tint=='bad' then r,g,b=255,79,70
        elseif tint=='job' then r,g,b=255,203,110 end
        local ok=pcall(y3.game.set_object_color,u,r,g,b,40,.48)
        if not ok and u.set_outlined_color then u:set_outlined_color(r,g,b) end
        holder.tint=tint
    end
end
local function ghost(holder,w,player,tint)
    if not w or math.abs(w.mx)>LIMIT or math.abs(w.my)>LIMIT then
        removeUnit(holder)
        return
    end
    if holder.broken then return end
    if holder.unit and holder.x0==w.mx and holder.y0==w.my and holder.angle==w.yaw and holder.tint==tint then return end
    local ok,err=pcall(model,holder,w,player,tint)
    if not ok then
        removeUnit(holder)
        holder.broken=true
        trace('GHOST_ERROR kind=%s error=%s',w.kind,tostring(err))
    end
    holder.x0,holder.y0=w.mx,w.my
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
            n:set_ui_size(320,50)
            n:set_z_order(base)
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


local function draw(d,w,reason,hint)
    ring.show(d.player,w,reason and 'bad' or 'good')
    local mark=projector(labels,d.player,42)
    hide(labels)
    if d.spec.blocks then
        mark(1,d.spawn,'▼ 来敌',20,255,156,97)
        for i,p in ipairs(entries) do
            if i<=shownEntries and p~=d.spawn then mark(39+i,p,'▼',16,255,156,97) end
        end
    end
    if not w then return end
    local r,g,b=reason and 255 or 84,reason and 79 or 241,reason and 70 or 151
    for i,p in ipairs(w.cells) do mark(3+i,p,'■',15,r,g,b,0,155) end
    mark(14,w.center,hint,17,r,g,b,42)
    if not reason and w.stand then mark(15,w.stand,'◇ 施工',15,255,222,160) end
end
local function drawJobs(d)
    hide(queuedLabels)
    local mark=projector(queuedLabels,d.player,40)
    for i,w in ipairs(d.jobs) do
        if i==1 then
            mark(1,w.center,d.status,17,255,220,151,50)
            if d.progress then
                local n=math.floor(d.progress*10)
                mark(2,w.center,string.rep('■',n)..string.rep('□',10-n),14,255,218,151,30)
            end
        else
            mark(i+1,w.center,tostring(i),17,255,222,160,28)
        end
    end
end
local function preview(d,point)
    local w,reason=candidate(point)
    local ok,why=M.canBuild(d.kind)
    if not ok then reason=why end
    ghost(d.ghost,w,d.player,reason and 'bad' or 'good')
    local hint
    if reason then hint=reason
    elseif d.kind=='wall' then
        hint=(w.yaw==90 and '纵向' or '横向')..(crosses(w,d.hero:get_point(),d.spawn,0) and ' · 拦路' or '')
    elseif d.kind=='station' then hint='接管活木 · 范围 '..w.spec.radius
    else hint='范围 '..w.spec.radius end
    hint=reason or (#d.jobs>0 and '可追加 · ' or '可建 · ')..hint
    if #d.jobs==0 then d.status=hint end
    draw(d,w,reason,hint)
end
local function dismantle(w)
    removeUnit(w)
    for i=1,w.sealed or 0 do y3.ground.set_collision(w.cells[i],false,true,false) end
    w.sealed=nil
end
local function build(w,d)
    model(w,w,d.player)
    if w.spec.blocks then
        for i,p in ipairs(w.cells) do
            w.sealed=i
            y3.ground.set_collision(p,true,true,false)
        end
    end
end
local function refreshLayout(w)
    if not w.spec.blocks then return end
    local parts=wall.parts
    parts[#parts+1]=w
    wall={parts=parts}
    for u,path in pairs(paths) do
        path.via,path.stalled,path.pad=nil,nil,nil
        advance(u,path)
    end
    if not routeTimer then
        local active=paths
        routeTimer=y3.timer.loop(STEP,function()
            if paths~=active then return end
            for u,path in pairs(paths) do advance(u,path) end
        end,'Abyss wall route')
    end
end
-- 费用按下单时的开关和单价锁定。调试中途切换免费不会二次扣款或多退。
local function commit(d,w)
    if M.count(d.kind)>=d.spec.max then return false,d.spec.name..'已建满' end
    local part,reason=candidate(w.center,w.yaw,w)
    if reason then return false,reason end
    if part.x~=w.x or part.y~=w.y or part.hx~=w.hx or part.hy~=w.hy or part.yaw~=w.yaw then
        return false,'工地已变化'
    end
    if not B.instant and blocked(w.stand) then return false,'施工点有阻挡' end
    local spec={}
    for k,v in pairs(d.spec) do
        if type(v)=='table' then
            spec[k]={}
            for key,value in pairs(v) do spec[k][key]=value end
        else spec[k]=v end
    end
    spec.cost,spec.seconds=w.quotedCost,w.duration
    w.spec=spec
    local ok,err=pcall(build,w,d)
    if not ok then
        dismantle(w)
        trace('BUILD_ERROR kind=%s error=%s',d.kind,tostring(err))
        return false,'建造失败'
    end
    local parts=built[d.kind] or {}
    parts[#parts+1]=w
    built[d.kind]=parts
    w.paid=nil
    removeUnit(w.ghost)
    w.ghost=nil
    refreshLayout(w)
    return true,d.spec.name..'已完工'
end
-- 英雄 520010 已配置 attack1。仅播模型动作，不下攻击指令或另起计时器。
local function startWork(d,w)
    local h=d.hero
    local p=h:get_point()
    if h.set_facing and p.get_angle_with then h:set_facing(p:get_angle_with(w.center),0) end
    if h.play_animation and h.stop_animation then
        h:play_animation('attack1',1,0,-1,true,true,0)
        d.playing=true
    end
end
local function stopWork(d)
    if not d.playing then return end
    d.playing=nil
    if d.hero:is_exist() then d.hero:stop_animation('attack1') end
end
function M.cancel()
    local d=draft
    if not d then return end
    draft=nil
    stopWork(d)
    refreshSelection()
    if d.timer then d.timer:remove() end
    removeUnit(d.ghost)
    hide(labels)
    hide(queuedLabels)
    if #d.jobs>0 then
        M.stop(d.hero)
        if live(d.hero) then d.hero:stop() end
    end
    for _,w in ipairs(d.jobs) do
        removeUnit(w.ghost)
        if w.paid then
            wood=wood+w.paid
            trace('REFUND kind=%s amount=%g wood=%g',d.kind,w.paid,wood)
            w.paid=nil
        end
    end
end
local function finish(d,ok,reason)
    M.cancel()
    trace('FINISH kind=%s ok=%s wood=%g reason=%s',d.kind,tostring(ok),wood,reason)
    if d.done then d.done(ok,reason) end
end
local function start(d,w)
    M.stop(d.hero)
    d.nearest,d.stall,d.age=math.huge,0,0
    d.startTime,d.progress=nil,nil
    d.skipWalk=B.instant
    d.status=d.skipWalk and '立即施工' or '走近工地'
    if not d.skipWalk and not M.move(d.hero,w.stand) then d.hero:move_to_pos(w.stand,0) end
end
local function complete(d,w)
    stopWork(d)
    local ok,reason=commit(d,w)
    if not ok then finish(d,false,reason);return end
    table.remove(d.jobs,1)
    d.test=nil
    local nextJob=d.jobs[1]
    if not nextJob then finish(d,true,reason);return end
    local part,why=candidate(nextJob.center,nextJob.yaw,nextJob,not B.instant)
    if why then finish(d,false,why);return end
    nextJob.stand=part.stand
    start(d,nextJob)
end
local function follow(d)
    local ok,p=pcall(d.player.get_mouse_pos,d.player)
    preview(d,ok and p or nil)
end
local function tick(d)
    if draft~=d then return end
    if not live(d.hero) then finish(d,false,'角色无法施工');return end
    local w=d.jobs[1]
    if not w then follow(d);return end
    if d.skipWalk or B.instant then
        M.stop(d.hero)
        d.hero:stop()
        complete(d,w)
        return
    end
    local dist=distance(d.hero:get_point(),w.stand)
    if not d.startTime then
        if dist<=B.arriveRange then
            M.stop(d.hero)
            d.hero:stop()
            d.startTime=now()
            startWork(d,w)
        else
            if dist<d.nearest-5 then d.nearest,d.stall=dist,0 end
            d.stall,d.age=d.stall+1,d.age+1
            if d.age>=1200 or d.stall>=80 and not M.busy(d.hero) then
                finish(d,false,'无法到达工地')
                return
            end
        end
    elseif dist>B.interruptRange then
        finish(d,false,'施工已中断')
        return
    end
    if d.startTime then
        d.progress=math.min(1,(now()-d.startTime+.00001)/math.max(STEP,w.duration))
        if d.progress>=1 then complete(d,w);return end
        d.status=('施工 %d%%'):format(math.floor(100*d.progress))
        if #d.jobs>1 then d.status=d.status..' · 待建 '..(#d.jobs-1) end
    end
    drawJobs(d)
    if d.shift then follow(d) end
end
function M.begin(player,hero,kind,yaw)
    if not live(hero) then return false,'角色无法施工' end
    if draft then return false,'正在建造' end
    kind=kind or 'wall'
    local ok,why=M.canBuild(kind)
    if not ok then return false,why end
    local spec=B[kind]
    local d={player=player,hero=hero,spawn=primaryEntry(),kind=kind,spec=spec,
        yaw=spec.rotate and yaw or spec.yaw,jobs={},ghost={}}
    draft=d
    trace('PREVIEW kind=%s wood=%g',kind,wood)
    follow(d)
    d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss wall site')
    return true
end
function M.shift(held)
    local d=draft
    if not d or d.shift==held then return end
    d.shift=held
    if #d.jobs==0 then return end
    if held then follow(d) else removeUnit(d.ghost);hide(labels);refreshSelection() end
end
function M.rotate()
    local d=draft
    if not d or #d.jobs>0 and not d.shift or not d.spec.rotate then return false,'仅墙体预览可旋转' end
    d.yaw=d.yaw==90 and 0 or 90
    d.test=nil
    follow(d)
    return true
end
local function reserve(d,point,yaw)
    local allowed,why=M.canBuild(d.kind)
    if not allowed then return false,why end
    d.test=nil
    local w,reason=candidate(point,yaw)
    if reason then
        if #d.jobs==0 or d.shift then preview(d,point) end
        return false,reason
    end
    w.player=d.player
    w.quotedCost,w.duration=d.spec.cost,d.spec.seconds
    w.paid=price(d.spec)
    w.spent=w.paid
    wood=wood-w.paid
    w.ghost=d.ghost
    d.ghost={}
    ghost(w.ghost,w,d.player,'job')
    d.jobs[#d.jobs+1]=w
    d.yaw,d.test=w.yaw,nil
    hide(labels)
    ring.clear()
    if #d.jobs==1 then start(d,w) end
    if not d.shift then refreshSelection() end
    drawJobs(d)
    trace('RESERVE kind=%s x=%g y=%g yaw=%g paid=%g wood=%g queue=%d',d.kind,w.x,w.y,w.yaw,w.paid,wood,#d.jobs)
    return true
end
function M.place(point,onDone)
    local d=draft
    if not d then return false,'请先选择建筑' end
    if #d.jobs>0 then return false,'正在施工' end
    local ok,why=reserve(d,point,d.yaw)
    if ok then d.done=onDone end
    return ok,why
end
function M.enqueue(point,yaw)
    local d=draft
    if not d or #d.jobs==0 then return false,'请先放置首座建筑' end
    return reserve(d,point,yaw or d.yaw)
end
function M.reset()
    M.cancel()
    M.highlight(nil)
    if routeTimer then routeTimer:remove();routeTimer=nil end
    paths={}
    for _,parts in pairs(built) do for _,part in ipairs(parts) do dismantle(part) end end
    wall,built,wood={parts={}},{},B.initialWood
    enemies,entries,sources={},{},{}
end
return M
