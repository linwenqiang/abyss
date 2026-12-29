-- 基础构筑共用预约、实例和通行图。落位预扣，全部部件与阻挡成功后才发布实例。
local B=require 'buildings'
local M={}
local clock=require 'attack_clock'
local meme=require 'meme'
local tide=require 'tide'
local effects=require 'tower_ring'
local fx=require 'combat_fx'
local tower=require 'tower'
local depth=require 'depth'
local health=require 'structure_health'
local LIMIT, STEP = B.limit,.05
local players=require 'players'
local explorer=players.primary
local input=explorer.input
local routeTimer
local receipts={}
local wall={parts={}}
local spill, unsupported = {}, {}
local rules=B.rules
local enemies,entries={},{}
local shownEntries=0
local paths, labels, built = {}, {}, {}
local sourcePoints={}
local nextOrderId=0
local round,instances,byPart=0,{},{}
local birth,owner,builder
local prune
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
    local dx=math.max(0,math.abs(p:get_x()-w.x)-w.hx)
    local dy=math.max(0,math.abs(p:get_y()-w.y)-w.hy)
    return (dx*dx+dy*dy)^.5
end
function M.valid(w)
    if not w or w.round~=round or instances[w.id]~=w or w.hp<=0 then return false end
    for _,u in ipairs(w.parts) do if not live(u) then return false end end
    return true
end
function M.resolve(unit)
    local w=byPart[unit]
    if M.valid(w) then return w end
end
local function slot(player_id)
    return player_id and players.get(player_id) or explorer
end
function M.select(w,player_id)
    local who=slot(player_id)
    local state=who.input
    if w and (w.player_id~=who.player_id or not M.valid(w)) then w=nil end
    if state.quote and state.quote.target~=w then state.quote=nil end
    if state.structure and live(state.structure.unit) then
        local old=state.structure
        if old.form then old.unit:set_outlined_color(table.unpack(require('research').colors[old.form])) end
        old.unit:set_outline_visible(old.form~=nil)
    end
    state.structure=w
    if w and w.unit then
        w.unit:set_outlined_color(92,238,231)
        w.unit:set_outline_visible(true)
    end
    return w
end
function M.selection(player_id)
    local state=slot(player_id).input
    if state.structure and not M.valid(state.structure) then M.select(nil,player_id) end
    return state.structure
end
function M.at(p)
    prune()
    if p then for _,w in pairs(instances) do
        if (p:get_x()-w.x)^2+(p:get_y()-w.y)^2<=B.pickRadius^2 then return w end
    end end
end
-- 选择覆盖九格及向上投影的模型，不改变寻路、放置或攻击距离。
function M.pick(p,arming)
    if not p then return end
    local best,score
    for _,w in pairs(instances) do
        if M.valid(w) and gap(w,p)==0 then
            local d=(p:get_x()-w.x)^2+(p:get_y()-w.y)^2
            if not score or d<score then best,score=w,d end
        end
    end
    if best or not y3.sync.isSingleMode() then return best end
    local h=y3.ui.get_window_height()
    local x,y=y3.game.world_pos_to_camera_pos(p)
    if not x or not y or h<=0 then return end
    for _,w in pairs(instances) do
        if M.valid(w) then
            local a,b=y3.game.world_pos_to_camera_pos(at(w.x,w.y))
            if a and b then
                local dx,dy=(x-a)*1080/h,(y-b)*1080/h
                local height=68
                local d=dx*dx+(dy-height*.4)^2
                if math.abs(dx)<=42 and dy>=10 and dy<=height and (not score or d<score) then
                    best,score=w,d
                end
            end
        end
    end
    return best
end
-- 表在本局内继续追加怪物；读实时位置，尸体与已移除单位都不占工地。
function M.configure(units,points,amount,spawn,player,hero)
    birth,owner,builder=spawn or birth or at(-260,105),player or owner,hero or builder
    enemies,entries=units,points
    shownEntries=amount or #points
end
local function primaryEntry()
    for _,p in ipairs(entries) do if p:get_y()==105 then return p end end
    return entries[1] or at(940,105)
end
function M.count(kind)
    prune()
    local parts=built[kind or 'base']
    return parts and #parts or 0
end
-- Cosmetic reads must never invoke prune or change occupancy on a render tick.
function M.breathe(t)
    for _,w in ipairs(built.base or {}) do
        if w.visualScale and w.unit and w.unit:is_exist() then
            local p=.5+.5*math.sin(t*3.54+w.id*2)
            w.breath=.925+.075*p
            fx.structureScale(w,t)
        end
    end
end
function M.structures()
    prune()
    return built.base or {}
end
function M.wood(player_id) return slot(player_id).account.balance end
function M.unlock(w,i,player_id)
    local who=slot(player_id)
    if not w or w.enemy or w.player_id~=who.player_id then return '不可扩槽' end
    if w~=meme.forPlayer(who.player_id).hero and (w.account~=who.account or not M.valid(w)) then return '不可扩槽' end
    if not meme.price[i] or i~=meme.capacityOf(w)+1 then return '请按顺序扩槽' end
    local cost=rules.unlimited and 0 or require('research').price(i)
    if who.account.balance<cost then return ('还差 %d 建材'):format(cost-who.account.balance) end
    who.account.credit(-cost,'扩槽 '..i)
    w.slots[i].open=true
    require('combat_sound').play('slot',nil,now())
    return ('解锁第 %d 槽 (-%d 建材)'):format(i,cost)
end
function M.ledger(player_id) return slot(player_id).account.entries end
function M.addWood(n,reason,player_id)
    local account=slot(player_id).account
    local delta=math.floor(tonumber(n) or 0)
    if delta>0 then account.credit(delta,reason) end
    return account.balance
end
function M.setWood(n,player_id)
    local account=slot(player_id).account
    local value=math.max(0,math.floor(tonumber(n) or 0))
    account.credit(value-account.balance,'调试')
    return account.balance
end
function M.sources(points)
    sourcePoints={}
    if type(points)=='table' then
        for i,p in ipairs(points) do sourcePoints[i]=p end
    end
end
function M.isWorking()
    return input.draft~=nil and input.draft.site~=nil and input.draft.ticks~=nil
end
function M.previewing()
    return input.draft~=nil and input.draft.site==nil
end
function M.unlimited() return rules.unlimited or false end
function M.setUnlimited(value) rules.unlimited=value end
function M.seconds() return rules.instant and 0 or B.runtime.base.seconds*(require('research').level[1]>0 and .6 or 1) end
function M.setSeconds(value)
    B.runtime.base.seconds=value
end
function M.setMaxHp(kind,value)
    B.runtime[kind].maxHp=value
    for _,w in ipairs(built[kind] or {}) do
        local cap=math.floor(value*(meme.effects(w).health or 1)+.5)
        w.maxHp,w.hp=cap,math.min(cap,w.hp)
    end
end
function M.repairAll()
    for _,w in pairs(instances) do
        if M.valid(w) then w.hp=w.maxHp end
    end
end
function M.setInterval(value)
    B.runtime.base.interval=value
    for _,w in ipairs(built.base or {}) do
        if w.lastShot then w.ready=math.max(w.ready or 0,w.lastShot+meme.interval(w,value)) end
    end
end
function M.yaw() return input.draft and input.draft.yaw end
function M.kind() return input.draft and input.draft.kind or nil end
function M.status() return input.draft and input.draft.status or nil end
function M.canBuild(kind)
    local spec=B.runtime[kind or 'base']
    if (kind and kind~='base') or type(spec)~='table' or spec.enabled==false then return false,'暂未开放' end
    if spec.max and M.count(kind)>=spec.max then return false,'已建满' end
    if explorer.account.balance<B.cost(kind or 'base') then return false,'建材不足' end
    return true
end
function M.spawnOffset(hero)
    local x,y=xy(hero:get_point())
    local origin=primaryEntry()
    return origin:get_x()-x,origin:get_y()-y
end

-- Native dynamic ground flags are not consistently visible in get_collision.
-- Share the exact occupied cells with build validation and combat terrain queries.
local footprint=require 'footprint'
local permanent,resources={},{}
function M.blockScenery(x,y)
    footprint.register(permanent,at(x,y))
    wall.terrain=nil
end
function M.reserveResource(node)
    wall.navigation=nil
    resources[node]=true
    node.radius=node.rich and 68 or 52
    footprint.disk(node.p:get_x(),node.p:get_y(),node.radius,function(x,y)
        footprint.register(node,at(x,y))
    end)
    wall.terrain=nil
end
function M.releaseResource(node)
    footprint.remove(node)
    resources[node]=nil
    wall.navigation=nil
    wall.terrain=nil
end
local function blocked(p)
    if footprint.occupied(p) then return true end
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
local function clear(layout,a,b,pad,ignore)
    for _,w in ipairs(layout.parts) do
        if w~=ignore and crosses(w,a,b,0) then return false end
        if pad>0 and crosses(w,a,b,pad) then
            -- 直边与四角圆弧的并集。只容许已贴边单位朝外撤出，不能降低整段净空。
            local ax,ay=xy(a)
            local dx,dy=b:get_x()-ax,b:get_y()-ay
            local function outside(v,r) return v-math.max(-r,math.min(r,v)) end
            local nx,ny=outside(ax-w.x,w.hx),outside(ay-w.y,w.hy)
            if gap(w,a)>=pad or nx*dx+ny*dy<=0 then
                if gap(w,b)<pad or gap(w,a)<pad then return false end
                for _,sx in ipairs({-1,1}) do for _,sy in ipairs({-1,1}) do
                    local x,y=w.x+sx*w.hx-ax,w.y+sy*w.hy-ay
                    local t=math.max(0,math.min(1,(x*dx+y*dy)/math.max(.00001,dx*dx+dy*dy)))
                    if (x-t*dx)^2+(y-t*dy)^2<pad*pad then return false end
                end end
                -- 平行边界相切可走。线段若进入直边区，必穿过扩张矩形的一条边。
                local function strip(hx,hy)
                    return crosses({x=w.x,y=w.y,hx=hx,hy=hy},a,b,0)
                end
                if strip(w.hx+pad-.001,w.hy) or strip(w.hx,w.hy+pad-.001) then return false end
            end
        end
    end
    return true
end
local function room(layout,p)
    local value=math.huge
    for _,w in ipairs(layout.parts) do value=math.min(value,gap(w,p)) end
    return value
end

-- 每次布局变化后，按单位净空缓存可见图。
-- 拐点比通行半径多留停步距离，避免引擎在距目标约 30 cm 处停步后卡住。
local TURN_RANGE=34
local function network(layout,pad)
    if layout[pad] then return layout[pad] end
    local nodes={}
    local reach=pad+TURN_RANGE+1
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
        if cost<best and clear(layout,node.p,b,pad) then result,best=first[k],cost end
        for j,length in pairs(node.edges) do
            if not visited[j] and (not costs[j] or low+length<costs[j]) then
                costs[j],first[j]=low+length,first[k]
            end
        end
    end
    return result
end

local function reachable(layout,a,b,pad)
    return firstLeg(layout,a,b,pad or B.heroClearance)~=nil
end
local function canStand(layout,p,pad)
    local x,y=xy(p)
    return math.abs(x)<=LIMIT and math.abs(y)<=LIMIT and not blocked(p)
        and room(layout,p)>=(pad or B.heroClearance)
end
local function canGather(layout,p,tree)
    return distance(p,tree)<=B.wood.range and canStand(layout,p) and clear(layout,p,tree,0)
end
function M.canGather(p,tree) return canGather(wall,p,tree) end
local navigation
local function harvestPoint(layout,from,tree)
    if canGather(layout,from,tree) then return from end
    -- 采集点落在树干外圈。从英雄所在侧开始试探。
    local angle=math.atan(from:get_y()-tree:get_y(),from:get_x()-tree:get_x())-math.pi/8
    for i=1,16 do
        local r=B.wood.range-12
        local p=at(tree:get_x()+r*math.cos(angle+i*math.pi/8),tree:get_y()+r*math.sin(angle+i*math.pi/8))
        if canGather(layout,p,tree) and room(navigation(),p)>=B.heroClearance
            and reachable(navigation(),from,p) and reachable(navigation(),p,from) then return p end
    end
end
function M.harvestPoint(from,tree) return harvestPoint(wall,from,tree) end

local function workingPosition(w,p)
    return canStand(wall,p) and clear(wall,p,at(w.x,w.y),0,w)
end
local function standPoint(w,hero,layout,spawn,locked)
    local x,y=xy(hero)
    local dx=(x<w.x and -1 or 1)*(w.hx+B.standGap)
    local dy=(y<w.y and -1 or 1)*(w.hy+B.standGap)
    local sides={{dx,0},{0,dy},{0,-dy},{-dx,0}}
    if math.abs(y-w.y)>math.abs(x-w.x) then
        sides={sides[2],sides[1],sides[4],sides[3]}
    end
    for _,offset in ipairs(sides) do
        local p=at(w.x+offset[1],w.y+offset[2])
        if (not locked or distance(locked,p)<.01) and workingPosition(w,p)
            and reachable(wall,hero,p) and reachable(layout,p,spawn) and reachable(layout,spawn,p) then return p end
    end
end

local function candidate(point)
    local d=input.draft
    if not point or not d or not live(d.hero) then return nil,'请指向地面' end
    prune()
    if d.round~=round or d.player~=owner or d.hero~=builder or not d.spec.enabled then return nil,'无建造权限' end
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
    if gap(w,hero)==0 then return w,'距单位过近' end
    for _,u in ipairs(enemies) do
        if live(u) and gap(w,u:get_point())==0 then return w,'距敌过近' end
    end
    for _,p in ipairs(w.cells) do
        if blocked(p) and not spill[p:get_x()*10000+p:get_y()] then return w,'地面阻挡' end
    end
    local layout=wall
    if w.spec.blocks and not rules.remote then
        -- 同一格悬停只缓存静态连线。英雄和活怪的位置每次复查，提交时连线也重算。
        if d.site or not d.test or d.test.x~=w.x or d.test.y~=w.y then
            local parts={table.unpack(wall.parts)}
            parts[#parts+1]=w
            d.test={parts=parts,x=w.x,y=w.y}
        end
        layout=d.test
    end
    w.stand=rules.remote and hero or standPoint(w,hero,layout,birth,d.stand)
    if not w.stand then return w,'施工点有阻挡' end
    return w
end

-- 目标能贴得比追击者更近。此时走到目标身边的可站点，再由原生近战判断距离。
local function approach(a,b,pad)
    local best,cost=nil,math.huge
    for i=1,12 do
        local theta=i*math.pi/6
        local p=at(b:get_x()+80*math.cos(theta),b:get_y()+80*math.sin(theta))
        local d=distance(a,p)
        if d<cost and canStand(wall,p) and room(wall,p)>=pad and clear(wall,p,b,0) then
            local via=firstLeg(wall,a,p,pad)
            if via then best,cost=via,d end
        end
    end
    return best
end

-- 寻路图只加入矿点的底座，仇恨表和可拆目标绝不包含矿点。
navigation=function()
    if not next(resources) then return wall end
    if wall.navigation then return wall.navigation end
    local graph={parts={}}
    for _,w in ipairs(wall.parts) do graph.parts[#graph.parts+1]=w end
    for node in pairs(resources) do
        local x,y=xy(node.p)
        graph.parts[#graph.parts+1]={x=x,y=y,hx=node.radius,hy=node.radius}
    end
    table.sort(graph.parts,function(a,b) return a.x<b.x or a.x==b.x and a.y<b.y end)
    wall.navigation=graph
    return graph
end
local function advance(u,path)
    if not live(u) then paths[u]=nil; return end
    if path.target and not live(path.target) then
        paths[u]=nil
        if path.via then u:stop() end
        return
    end
    if depth.moving(u) or (clock.get(u) or {}).locked then return end
    local a,b=u:get_point(),path.dest or path.target:get_point()
    local pad=path.clearance
    local layout=navigation()
    if path.via and distance(path.aim,b)>=125 then path.via=nil end
    local close=path.target and room(wall,b)<pad
    local inReach=close and distance(a,b)<=160 and clear(layout,a,b,0)
    if not inReach and not clear(layout,a,b,pad) then
        if path.via and distance(a,path.via)>TURN_RANGE and clear(layout,a,path.via,pad) then
            if not u:is_moving() and now()-path.sent>=.3 then
                path.sent=now()
                u:move_to_pos(path.via,0)
            end
            return
        end
        local via=close and approach(a,b,pad) or firstLeg(layout,a,b,pad)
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
        local t=now()
        if distance(a,b)<=require('spacing').nativeReach(u,path.target) and M.lineClear(a,b) then
            if u:is_moving() then u:stop() end
            path.direct=nil
            return
        end
        if path.direct and distance(path.direct,b)<45 and u:is_moving() then return end
        path.via,path.direct,path.sent,path.stalled=nil,b,t,nil
        u:move_to_pos(b,0)
    else
        paths[u]=nil
        u:move_to_pos(b,0)
    end
end

local function command(u,target,dest,clearance)
    prune()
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
-- 脚印格在落成前已验为可走。对照路径忽略这些动态写入及物编溢出的外圈，
-- 真实路径仍由 clear 按实例检查。静态格只在当前布局首次经过时查询引擎。
local function terrainClear(a,b,pad,encountered)
    local cell=B.cell
    local ax,ay=xy(a)
    local bx,by=xy(b)
    if ax>bx then ax,ay,bx,by=bx,by,ax,ay end
    local cache=wall.terrain
    if not cache or cache.read~=y3.ground.get_collision then
        cache={read=y3.ground.get_collision}
        wall.terrain=cache
        for _,part in ipairs(wall.parts) do
            for _,p in ipairs(part.cells) do cache[p:get_x()*10000+p:get_y()]=false end
        end
    end
    -- 按与线段相交的列裁剪纵向范围，再用同一圆角净空精判，包含斜穿格角。
    local function y(x)
        return ay+(by-ay)*math.max(0,math.min(1,(x-ax)/(bx-ax)))
    end
    for i=math.floor((ax-pad)/cell),math.floor((bx+pad)/cell) do
        local y0,y1=ay,by
        if bx>ax then y0,y1=y(i*cell-pad),y((i+1)*cell+pad) end
        local x=(i+.5)*cell
        for j=math.floor((math.min(y0,y1)-pad)/cell),math.floor((math.max(y0,y1)+pad)/cell) do
            local cy=(j+.5)*cell
            local key=x*10000+cy
            local obstacle=cache[key]
            if obstacle==nil then
                obstacle=not spill[key] and math.abs(x)<LIMIT and math.abs(cy)<LIMIT and blocked(at(x,cy))
                    and {parts={{x=x,y=cy,hx=cell/2,hy=cell/2}}} or false
                cache[key]=obstacle
            end
            if obstacle and not clear(obstacle,a,b,pad) then
                if not encountered then return false end
                encountered[#encountered+1]=obstacle.parts[1]
            end
        end
    end
    return not encountered or #encountered==0
end
function M.lineClear(a,b)
    prune()
    return clear(wall,a,b,0) and terrainClear(a,b,0)
end
local function combatStand(layout,p,pad)
    local x,y=xy(p)
    return math.abs(x)<=LIMIT and math.abs(y)<=LIMIT and room(layout,p)>=pad
        and (room(wall,p)==0 or not blocked(p)) and terrainClear(p,p,pad)
end
function M.enemySpace(a,b,pad)
    pad=pad or 48
    return combatStand(wall,b,pad) and clear(wall,a,b,pad) and terrainClear(a,b,pad)
end
function M.resourceSpace(p)
    local x,y=xy(p)
    local function overlaps(w)
        return math.abs(w.x-x)<w.hx+B.sourceHalf and math.abs(w.y-y)<w.hy+B.sourceHalf
    end
    if input.draft and input.draft.site and overlaps(input.draft.site) then return false end
    for _,w in ipairs(wall.parts) do if overlaps(w) then return false end end
    for _,q in ipairs(sourcePoints) do
        if math.abs(q:get_x()-x)<B.sourceHalf*2 and math.abs(q:get_y()-y)<B.sourceHalf*2 then return false end
    end
    return M.enemySpace(p,p,B.sourceHalf)
end
local scorpion=require 'scorpion'
local brain=scorpion.new{clear=clear,terrain=terrainClear,distance=distance,stand=combatStand,turn=TURN_RANGE,
    network=network,valid=M.valid,trace=trace,engage=function(u,h) M.engage(u,h) end}
M.decision=brain.decision
M.forgetTarget=brain.forget
M.recordDamage=brain.record
local arrived,history,active
-- 一次性配置整批敌人用 wave，运行中追加和移除只改对应单位的时钟与决策。
local arrivals={}
local wildlife=require 'wildlife'
-- 打爆、拆除、原生部件失效和换模共用同一失效通知。只取消指向旧资产的动作，保留出手冷却。
function M.invalidateTarget(w)
    for _,u in ipairs(enemies) do
        local k,a=tide.get(u),clock.get(u)
        local stale=brain.invalidate(u,w)
        if a and a.victim==w then
            clock.cancel(u,false)
            a.victim=nil
            stale=true
        end
        local casting=k and k.cast and k.cast.target==w
        local boss=k and k.encounter
        local charging=boss and boss.target==w
        if casting or charging then
            if casting then
                k.nextCast=math.max(now()+STEP,k.cast.due)
                depth.release(u,k)
            else
                boss.next=math.max(now()+STEP,boss.due)
                require('boss_skills').cancel(boss)
            end
            if k.windup and live(u) then
                if k.windup.rateNow then u:set_animation_speed(1) end
                u:stop_animation(k.clips.attack)
                k.windup,k.untilTime,k.pose=nil,nil,nil
            end
            stale=true
        end
        if stale and k and live(u) then
            brain.forget(u)
            wildlife.release(u,k)
            k.reselect=k.invasion
            k.destination,k.nextSense,k.approach,k.marching=nil,nil,nil,nil
        end
    end
end
function M.arrive(u,t)
    arrived=arrived or t
    arrivals[u]=t
end
function M.depart(u)
    arrivals[u],paths[u]=nil,nil
    clock.cancel(u,true)
    M.releaseSlow(u)
    tower.depart(u)
    brain.forget(u)
end
function M.ready(u,t)
    local kind=tide.get(u)
    if kind and kind.core then return false end
    if kind and kind.home and not kind.invasion and not kind.home.alert then return false end
    local start=arrivals[u] or arrived
    return start and t-start>=1
end
function M.hunt(beast,hero,context)
    if not arrived then return end
    if live(beast) and live(hero) and beast:is_enemy(hero) and M.ready(beast,now()) then
        local k=tide.get(beast)
        if k and (k.planted or tide.charging(beast)) then return end
        if k and k.ai~='CHASE' then require('wildlife').enter(beast,k,'CHASE') end
        if k and k.invasion and not require('combat_debug').monster.frozen then
            local a=beast:get_point()
            local camp=at(-260,105)
            local nearHero=distance(a,hero:get_point())<=480
            local defense=false
            for _,w in ipairs(wall.parts) do
                if distance(a,at(w.x,w.y))<620 then defense=true;break end
            end
            -- 营地是路标，没有可攻击的核心。进入营区后持续追人，不能跨过边界又折返。
            if distance(a,camp)<=360 then k.breached=true end
            -- 无墙时一直把开拓者的真实位置交给原生导航，进可命中范围才交给近战。
            -- 从 480 厘米起改发短分位指令，会让低速首领在交接处停步。
            if not defense and (not nearHero or not brain.canHit(wall,a,scorpion.hero(hero,beast),beast)) then
                local goal=(k.breached or nearHero) and 'hero' or 'camp'
                if k.marching~=goal then
                    brain.forget(beast)
                    k.marching,k.destination,k.nextSense=goal,nil,nil
                end
                if wildlife.chase(beast,k,goal=='hero' and hero:get_point() or camp,now(),.32) and k.boss then
                    trace('MARCH t=%.3f actor=%d goal=%s x=%.1f y=%.1f',now(),beast:get_id(),
                        goal,k.destination:get_x(),k.destination:get_y())
                end
                return
            end
            if k.marching then k.marching,k.destination,k.nextSense=nil,nil,nil end
        end
        if k and k.home and not k.invasion and not require('combat_debug').monster.frozen then
            -- 远处跨菌林时先交给原生导航。进入威胁半径后恢复逐帧选敌、拆墙与近身分位。
            local t=now()
            local a,b=beast:get_point(),hero:get_point()
            local far=distance(a,b)>1050
            if far then
                for _,w in ipairs(wall.parts) do
                    if (w.x-a:get_x())^2+(w.y-a:get_y())^2<1250^2 then far=false;break end
                end
            end
            if far then
                if not k.approach then brain.forget(beast) end
                require('wildlife').follow(beast,k,hero,t)
                k.approach=true
                return
            end
            require('wildlife').release(beast,k)
            k.approach=nil
        end
        return brain.hunt(beast,hero,wall,now(),context)
    end
end
function M.attack(hero,beast) return command(hero,beast,nil,B.heroClearance) end
function M.canMove(hero,dest)
    local layout=navigation()
    return canStand(layout,dest) and reachable(layout,hero:get_point(),dest)
end
function M.move(hero,dest)
    clock.cancel(hero)
    prune()
    paths[hero]=nil
    if #wall.parts==0 and not next(resources) then return false end
    if not M.canMove(hero,dest) then
        hero:stop()
        return true,nil,'落点受阻或无法到达'
    end
    return command(hero,nil,dest,B.heroClearance),dest
end
function M.stop(u) if u then paths[u]=nil; clock.cancel(u) end end
function M.busy(u) return paths[u]~=nil and paths[u].via~=nil end


local function clearModel(d)
    if d.model then
        d.deleteModel(d.model)
        d.model,d.deleteModel=nil,nil
    end
    d.mx,d.my,d.angle=nil,nil,nil
end
local function showModel(d,w)
    -- 物编单位在本客户端无法创建独立预览模型。直接投影实际占地，绝不生成影子碰撞体。
    if d.spec.unit then return end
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
    return function(i,p,text,size,r,g,b,offset,alpha,shift)
        local n=pool[i]
        if not n then
            n=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_ui_size(base==50 and 380 or 286,50)
            n:set_z_order(base+i)
            n:set_text_alignment('中','中')
            pool[i]=n
        end
        local x,y=y3.game.world_pos_to_camera_pos(p)
        if wh<=0 or not x or not y or x<0 or y<0 or x>ww or y>wh then n:set_visible(false); return end
        n:set_pos(x*1080/wh+(shift or 0),y*1080/wh+(offset or 0))
        if n.font~=size then n:set_font_size(size);n.font=size end
        if n.r~=r or n.g~=g or n.b~=b or n.opacity~=alpha then
            n:set_text_color(r,g,b,alpha or 255)
            n.r,n.g,n.b,n.opacity=r,g,b,alpha
        end
        if n.caption~=text then n:set_text(text);n.caption=text end
        n:set_visible(true)
    end

end

-- Reuse the construction projection and grid, never create clickable debug nodes.
local probes={}
function M.diagnostics(player,p,grid,bounds,target,scale)
    if next(probes) then hide(probes) end
    if rules.footprint and input.structure and player then
        local mark=projector(probes,player,4)
        for i,cell in ipairs(input.structure.cells) do mark(100+i,cell,'□',20,90,228,218) end
    end
    if not p then return end
    local mark=projector(probes,player,4)
    if grid then
        local w=B.pose('base',p:get_x(),p:get_y(),0)
        for i,cell in ipairs(w.cells) do mark(i,cell,'□',20,90,228,218) end
    end
    if bounds then
        mark(10,p,'⊹',20,245,225,152)
        if target then
            require('pointer').outline(target,scale,mark)
        end
    end
end

local function draw(d,w,reason)
    local mark=projector(labels,d.player,50)
    hide(labels)
    if not d.site then d.preview,d.reason=w,reason end
    if not d.site and #wall.parts==0 then mark(2,d.middle,'◇',27,255,230,153) end
    if not w then return end
    local r,g,b=reason and 230 or 74,reason and 92 or 214,reason and 82 or 150
    -- 标记直接投影将要写入的格点，中心、站位、范围均从这个落位对象读取。
    for i,p in ipairs(w.cells) do
        mark(3+i,p,reason and '×' or '■',15,r,g,b,0,155)
    end
    local center=at(w.x,w.y)
    if not d.model then
        if d.spec.blocks then
            mark(3,center,reason and '×' or (w.yaw==90 and '┃' or '━━━'),22,r,g,b)
        else
            mark(3,center,reason and '×' or '＋',27,r,g,b)
        end
    end
    if d.action and d.ticks then return end
    if d.ticks then
        local n=math.min(10,math.floor(10*d.ticks/d.duration))
        mark(13,center,string.rep('■',n)..string.rep('□',10-n),14,255,218,151,34)
    end
    local rise=d.ticks and 56 or 52
    mark(14,center,d.status,18,6,17,24,rise-1.5,nil,1)
    mark(16,center,d.status,18,reason and 255 or 155,reason and 168 or 255,reason and 151 or 224,rise)
    if not rules.remote and not reason and (d.stand or w.stand) and not d.ticks then mark(15,d.stand or w.stand,'◇ 施工',15,255,222,160) end
end
local function dismantle(w)
    clearModel(w)
    if w.unit and w.unit:is_exist() then w.unit:remove() end
    footprint.remove(w)
    wall.terrain=nil
    w.sealed=0
end
local function build(w,d)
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
        u:replace_model(w.spec.model)
        u:set_scale(w.spec.scale)
        for _,state in ipairs({'禁止普攻','无法被选中'}) do
            u:add_state(state)
        end
        -- 若引擎另做寻位，校正后再读；仍偏离时不留下错位实体与碰撞。
        if distance(u:get_point(),origin)>1 then
            u:set_point(origin,false)
            assert(distance(u:get_point(),origin)<=1,'unit origin differs from footprint')
        end
    end
    -- 原生部件仅用来结算物理减伤，预留血量避免引擎在读取差值前销毁部件。
    local body=w.unit
    if body then
        -- 普通单位换模后受击仍会自行走位，建筑只允许横弩转向。
        body:add_state('禁止移动')
        body:set_attr('生命恢复',0)
        -- 深渊怪可调至 9999 攻击，承伤部件必须能活过单次测量。
        body:set_attr('最大生命',20000)
        body:set_hp(20000)
        body:set_blood_bar_type('无')
    end
    if w.spec.blocks then
        for i,p in ipairs(w.cells) do
            w.sealed=i
            -- Y3 写入无返回值，get_collision 不反映动态阻挡。通行由实例路网复核。
            footprint.register(w,p)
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
        wall={parts={}}
        for _,w in pairs(instances) do
            if w.blocks then wall.parts[#wall.parts+1]=w end
        end
        -- Only shrink the rendered shell where two 150 cm footprints touch.
        for _,w in ipairs(wall.parts) do
            if w.unit and w.kind=='base' then
                local width=w.spec.scale*75
                for _,other in ipairs(wall.parts) do
                    if other~=w then
                        width=math.min(width,math.max(math.abs(w.x-other.x),math.abs(w.y-other.y)))
                    end
                end
                w.visualScale=math.min(w.spec.scale,width/75)
                fx.structureScale(w,now())
            end
        end
        if input.draft then input.draft.test=nil end
        for u,path in pairs(paths) do
            path.via,path.stalled=nil,nil
            advance(u,path)
        end
    end
    if #wall.parts==0 then
        if routeTimer then routeTimer:remove();routeTimer=nil end
        return
    end
    if not routeTimer then
        local active=paths
        routeTimer=y3.timer.loop(STEP,function()
            if paths~=active then return end
            if #wall.parts>0 then for u,path in pairs(paths) do advance(u,path) end end
        end,'Abyss wall route')
    end
end
prune=function()
    local changed=false
    for _,list in pairs(built) do
        for i=#list,1,-1 do
            local w=list[i]
            if not M.valid(w) then
                M.invalidateTarget(w)
                local who=slot(w.player_id)
                meme.forPlayer(who.player_id).retire(w)
                instances[w.id]=nil
                for _,u in ipairs(w.parts) do byPart[u]=nil end
                if who.input.structure==w then M.select(nil,who.player_id) end
                table.remove(list,i)
                dismantle(w)
                changed=changed or w.blocks
            end
        end
    end
    if changed then refreshLayout(true) end
    if input.draft and input.draft.action and not input.draft.committing and not M.valid(input.draft.site) then
        M.interrupt(input.draft.site,'目标已失效')
    end
end
local function commit(d)
    if input.draft~=d or d.round~=round or d.paid==nil then return false,'订单失效' end
    local part,reason=candidate(at(d.site.x,d.site.y))
    if reason then return false,reason end
    if part.x~=d.site.x or part.y~=d.site.y or part.yaw~=d.site.yaw then return false,'工地已变化' end
    if not rules.remote and not workingPosition(part,d.hero:get_point()) then return false,'施工点有阻挡' end
    local success,err=pcall(build,d.site,d)
    if not success then
        dismantle(d.site)
        trace('WALL_ERROR kind=%s error=%s',d.kind,tostring(err))
        return false,'建造失败'
    end
    local w=d.site
    local who=players.get(d.player:get_id())
    assert(who.account.finish(d.orderId,true))
    w.account,w.player_id=who.account,who.player_id
    w.round,w.id,w.paid=round,d.orderId,d.paid
    w.owner,w.payer,w.issuer,w.builder=d.player,d.player,d.player,d.hero
    w.hp,w.maxHp,w.blocks=d.spec.maxHp,d.spec.maxHp,d.spec.blocks
    w.parts={w.unit}
    w.state='完工'
    require('combat_sound').play('build',nil,now())
    instances[w.id]=w
    for _,u in ipairs(w.parts) do byPart[u]=w end
    local parts=built[d.kind] or {}
    parts[#parts+1]=d.site
    built[d.kind]=parts
    d.paid=nil
    if d.spec.blocks or d.site.marker then refreshLayout(d.spec.blocks) end
    return true,d.spec.name..'已完工'
end

function M.cancel()
    input.quote=nil
    local d=input.draft
    if not d then return end
    input.draft=nil
    if d.action and d.site.job==d then
        d.site.job=nil
        if M.valid(d.site) then d.site.state='完工' end
    end
    if d.paid and explorer.account.finish(d.orderId,false) then
        trace('REFUND order=%d kind=%s amount=%d wood=%d',d.orderId,d.kind,d.paid,explorer.account.balance)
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
    trace('FINISH kind=%s ok=%s wood=%d reason=%s',d.kind,tostring(ok),explorer.account.balance,reason)
    if d.done then d.done(ok,reason) end
end

function M.quote() return input.quote end
function M.action() return input.draft and input.draft.action end
function M.interrupt(w,reason)
    if input.draft and input.draft.action and not input.draft.committing and (input.draft.site==w or input.draft.hero==w) then
        finish(input.draft,false,reason or '受伤中断')
    end
end
local function refund(w)
    return math.floor(w.paid*w.hp/w.maxHp)
end
local function check(w,player,hero)
    if not M.valid(w) then return '目标已失效' end
    if player~=owner or hero~=builder or not live(hero) or w.owner~=player or w.account~=explorer.account then
        return '无操作权限'
    end
    if input.draft or w.job then return '正在'..(M.action() or '建造') end
end
local function price(w,action)
    local spec=w.spec
    if action=='拆除' then return refund(w),spec.demolishSeconds end
    if action=='维修' then
        local cap=math.floor(w.maxHp*spec.repairFraction)
        return math.min(w.maxHp-w.hp,cap),rules.instantRepair and 0 or spec.repairSeconds,
            (rules.freeRepair or rules.unlimited) and 0 or spec.repairCost
    end
end
function M.request(action,player,hero)
    local w=M.selection()
    local why=check(w,player,hero)
    if why then return false,why end
    local amount,seconds,cost=price(w,action)
    if not amount then return false,'该操作未开放' end
    if cost and amount<=0 then return false,'已满血' end
    nextOrderId=nextOrderId+1
    input.quote={target=w,player=player,hero=hero,action=action,orderId=nextOrderId,
        amount=amount,seconds=seconds,cost=cost,hp=w.hp}
    return true
end
local function receipt(w,text,repair)
    receipts[#receipts+1]={x=w.x,y=w.y,text=text,repair=repair,start=now()}
end
local function completeAction(d)
    local w=d.site
    if d.action=='维修' then
        local gain=math.min(d.amount,w.maxHp-w.hp)
        if gain<=0 then return false,'已满耐久，取消维修' end
        if not explorer.account.finish(d.orderId,true) then return false,'订单失效' end
        d.paid=nil
        w.hp=w.hp+gain
        receipt(w,'维修  +'..gain..' 耐久',true)
        return true,w.spec.name..'维修完成 · 恢复 '..gain..' 生命'
    end
    local amount=refund(w)
    if not explorer.account.recover(w,amount) then return false,'订单失效' end
    d.committing=true
    receipt(w,('拆除  +%d 木 · %d 枚回包'):format(amount,meme.count(w)))
    instances[w.id]=nil
    prune()
    trace('RECOVER order=%d asset=%d amount=%d wood=%d',d.orderId,w.id,amount,explorer.account.balance)
    return true,w.spec.name..'已拆除 · 返 '..amount..' 木'
end
local function tick(d,submit)
    if input.draft~=d or d.round~=round then return end
    if not live(d.hero) then finish(d,false,'角色无法施工');return end
    if d.action then
        if not M.valid(d.site) or d.site.job~=d then finish(d,false,'目标已失效');return end
        if d.site.hp<d.hp or d.hero:get_hp()<d.heroHp then finish(d,false,'受伤中断');return end
        d.hp,d.heroHp=d.site.hp,d.hero:get_hp()
    end
    if not d.site then
        local ok,p=pcall(d.player.get_mouse_pos,d.player)
        local w,reason=candidate(ok and p or nil)
        if explorer.account.balance<B.cost(d.kind) then reason='余木 '..explorer.account.balance..'，需 '..B.cost(d.kind) end
        showModel(d,w)
        local hint
        if reason then hint='× '..reason
        elseif d.spec.rotate then
            hint=('%d 木 · '):format(B.cost(d.kind))..(d.yaw==90 and '纵向' or '横向')..(crosses(w,d.hero:get_point(),d.spawn,0) and ' · 拦路' or '')
        else
            hint='✓ '..B.cost(d.kind)..' 木 · 射程 '..d.spec.radius
        end
        d.status=reason and hint or ('可建 · '..hint)
        draw(d,w,reason)
        return
    end
    local remote=not d.action and rules.remote
    if d.remote and not remote then finish(d,false,'远程建造已关闭');return end
    if not d.action then d.duration=math.floor(M.seconds()/STEP+.5)
    elseif d.action=='维修' then d.duration=rules.instantRepair and 0 or math.floor(d.spec.repairSeconds/STEP+.5) end
    local dist=remote and 0 or distance(d.hero:get_point(),d.stand)
    if not remote and (d.ticks or dist<=B.arriveRange) and
        (not workingPosition(d.site,d.stand) or not workingPosition(d.site,d.hero:get_point())) then
        finish(d,false,'施工点有阻挡')
        return
    end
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
    end
    if d.ticks then
        -- 用局内时间核对当前工时。零工时到达当帧走同一条复检与结算路径。
        local rate=d.action=='拆除' and 1 or meme.rate(d.action=='维修')
        local t=now()
        d.work=(d.work or 0)+(t-(d.lastWork or d.startTime))*rate
        d.lastWork=t
        d.ticks=math.floor((d.work+.00001)/STEP)
        if d.work+.00001>=d.duration*STEP then
            if d.action and not submit then
                -- 同帧伤害可能晚于施工回调，下一帧再验身份与受伤。
                d.timer:remove()
                d.timer=y3.timer.wait(.001,function() tick(d,true) end,'Abyss settle work')
                return
            end
            finish(d,(d.action and completeAction or commit)(d))
            return
        elseif submit then
            -- 两次校验间关闭了瞬间维修，恢复正常计时。
            d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss asset work')
        end
        d.status=('%s %d%%'):format(d.action or '施工',math.floor(100*d.ticks/d.duration))
    end
    draw(d,d.site)
end

function M.confirm(q,done)
    if not q or input.quote~=q then return false,'订单失效' end
    input.quote=nil
    local w,hero=q.target,q.hero
    local why=check(w,q.player,hero)
    if why then return false,why end
    local amount,seconds,cost=price(w,q.action)
    if q.hp~=w.hp or q.amount~=amount or q.seconds~=seconds or q.cost~=cost then
        local ok,reason=M.request(q.action,q.player,hero)
        if not ok then return false,reason end
        return false,'报价变化，请重新确认'
    end
    local stand=standPoint(w,hero:get_point(),wall,birth)
    if not stand then return false,'无施工点' end
    if cost then
        if explorer.account.balance<cost then return false,'缺 '..(cost-explorer.account.balance)..' 木' end
        if not explorer.account.reserve(q.orderId,cost) then return false,'订单失效' end
    end
    local d={round=round,orderId=q.orderId,amount=amount,paid=cost,player=q.player,hero=hero,heroHp=hero:get_hp(),
        site=w,kind=w.kind,spec=w.spec,action=q.action,hp=w.hp,spawn=primaryEntry(),
        duration=math.floor(q.seconds/STEP+.5),stand=stand,nearest=math.huge,stall=0,age=0,
        status='走近'..w.spec.name,done=done}
    if q.action=='拆除' then w.disarm=q.orderId end
    input.draft,w.job,w.state=d,d,q.action..'中'
    M.stop(hero)
    hero:stop()
    if not M.move(hero,stand) then hero:move_to_pos(stand,0) end
    d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss asset work')
    return true
end

function M.begin(player,hero,kind,yaw)
    if not live(hero) then return false,'角色无法施工' end
    if input.draft then return false,'正在建造' end
    kind=kind or 'base'
    local ok,why=M.canBuild(kind)
    if not ok and why~='建材不足' then return false,why end
    if not player or (owner and player~=owner) or (builder and hero~=builder) then return false,'无建造权限' end
    owner,builder,birth=player,hero,birth or at(-260,105)
    if yaw and yaw~=0 and yaw~=90 then return false,'方向无效' end
    local spec=B.runtime[kind]
    M.stop(hero)
    local spawn=primaryEntry()
    local d={round=round,player=player,hero=hero,spawn=spawn,middle=at((spawn:get_x()-260)/2,(spawn:get_y()+105)/2),
        kind=kind,spec=spec,yaw=spec.rotate and (yaw~=nil and yaw or spec.yaw) or spec.yaw,
        duration=math.floor(spec.seconds/STEP+.5)}
    input.draft,input.quote=d,nil
    trace('PREVIEW kind=%s wood=%d',kind,explorer.account.balance)
    tick(d)
    d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss wall site')
    return true
end
function M.rotate()
    if not input.draft or input.draft.site or not input.draft.spec.rotate then return false,'仅构筑预览可旋转' end
    input.draft.yaw=input.draft.yaw==90 and 0 or 90
    tick(input.draft)
    return true
end
function M.place(point,onDone)
    local d=input.draft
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
    d.paid=B.cost(d.kind)
    assert(explorer.account.reserve(d.orderId,d.paid))
    d.site,d.done,d.stand=w,onDone,w.stand
    d.nearest,d.stall,d.age=math.huge,0,0
    d.status=rules.remote and '远程建造' or '走近工地'
    trace('PLACE order=%d kind=%s x=%d y=%d yaw=%d model=%s paid=%d wood=%d',d.orderId,d.kind,w.x,w.y,w.yaw,tostring(d.model~=nil),d.paid,explorer.account.balance)
    draw(d,w)
    d.remote=rules.remote
    if not rules.remote and not M.move(d.hero,w.stand) then d.hero:move_to_pos(w.stand,0) end
    return true,nil,d.orderId
end
function M.wave(t)
    brain.reset()
    clock.reset()
    arrived,arrivals=t,{}
end
function M.hits() return history end
function M.authorizedHit(u,part)
    return active and active.source==u and active.part==part
end
local function inContact(u,target)
    return live(u) and live(target) and u:is_enemy(target) and not tide.charging(u)
        and brain.canHit(wall,u:get_point(),scorpion.hero(target,u),u)
        and M.lineClear(target:get_point(),u:get_point())
end
function M.engage(u,target)
    if target~=builder or not M.ready(u,now()) or not require('combat_debug').canAttack()
        or not inContact(u,target) then return end
    local hit=clock.start(u,target,target:get_point(),now(),tide.get(u))
    if hit then
        trace('MELEE_START source=%d seq=%d t=%.3f due=%.3f hp=%.2f raw=%.2f',
            u:get_id(),hit.seq,hit.time,hit.due,target:get_hp(),u:get_attr('物理攻击'))
    end
end
-- 仅在这次同步的 Y3 回调内允许命中指定对象。以实际血差计数，避免扣两次或空挥反伤。
local function deal(u,target,kind,damage)
    local before=target:get_hp()
    active={source=u,part=target}
    local ok,err=pcall(u.damage,u,{target=target,type=kind,damage=damage,no_miss=true})
    active=nil
    if not ok then error(err) end
    local after=live(target) and target:get_hp() or 0
    return math.max(0,before-after),before,after
end
function M.heroImpact(u,target)
    local damage=u:get_attr('物理攻击')*depth.factor(target,u:get_point(),now())
    return deal(u,target,'物理',damage)
end
local function collectMelee(t)
    local combat=require 'combat_debug'
    local pending
    for _,u in ipairs(enemies) do
        local a=clock.get(u)
        if a and a.victim==builder and a.phase=='WINDUP' then
            if not live(builder) or not live(u) or not combat.canAttack() or tide.charging(u) then
                clock.cancel(u)
            elseif clock.impact(u,builder,t) then
                if not combat.hero.god and inContact(u,builder) then
                    pending=pending or {}
                    pending[#pending+1]={source=u,seq=a.seq,due=a.due,damage=meme.reduce(u:get_attr('物理攻击'))}
                else trace('MELEE_MISS source=%d seq=%d t=%.3f',u:get_id(),a.seq,t) end
            end
        end
    end
    return pending
end
local function resolveMelee(t,pending)
    for _,a in ipairs(pending) do
        if not live(builder) then break end
        local actual,before,after=deal(a.source,builder,'物理',a.damage)
        if actual>=50 then require('combat_sound').play('injury',nil,t) end
        a.received=actual>0
        if a.received then fx.hit(a.source,tide.get(a.source),builder:get_point(),t) end
        trace('MELEE_PEAK source=%d seq=%d t=%.3f due=%.3f before=%.2f actual=%.2f after=%.2f',
            a.source:get_id(),a.seq,t,a.due,before,actual,after)
    end
end
function M.canStrike(p,w,u)
    return M.valid(w) and brain.canHit(wall,p,w,u)
end
local function measure(u,w)
    if active or not live(u) or not require("combat_debug").canAttack(u) or not M.canStrike(u:get_point(),w,u) then return nil,'不可命中' end
    local body=w.unit
    if not u:is_enemy(body) then return nil,'友军' end
    if not M.ready(u,now()) or tide.charging(u) then return nil,'未就绪' end
    local hit=clock.impact(u,w,now())
    if not hit then
        local k=tide.get(u)
        if not (clock.get(u) or {}).locked then
            tide.releaseFacing(u)
            clock.start(u,w,at(w.x,w.y),now(),k,w)
        end
        return nil,'起手'
    end
    hit.time=now()
    if tide.get(u) and tide.get(u).ranged then
        -- 液束在实际伤害结算后绘制。
        trace('RANGED source=%d target=%d gap=%.1f',u:get_id(),w.id,gap(w,u:get_point()))
    end
    hit.source,hit.target,hit.round=u:get_id(),w.id,round
    if rules.invincible then hit.actual=0;return hit end
    local hp
    hit.actual,hp=deal(u,body,'物理',u:get_attr('物理攻击')*((tide.get(u) or {}).siege or 1))
    if live(body) then body:set_hp(hp) end
    return hit
end
local function apply(w,hit)
    hit.before=w.hp
    hit.actual=math.min(w.hp,require('research').absorb(w,hit.actual))
    w.hp=w.hp-hit.actual
    depth.save(w)
    hit.after,hit.lethal=w.hp,w.hp==0 and hit.before>0
    history[#history+1]=hit
    trace('HIT round=%d t=%.3f source=%d seq=%d target=%d before=%g actual=%g after=%g lethal=%s interval=%g',
        round,hit.time,hit.source,hit.seq,w.id,hit.before,hit.actual,w.hp,tostring(hit.lethal),hit.interval)
    if hit.lethal then
        w.state='已摧毁'
        require('combat_sound').play('breakwall',nil,now())
    end
end

local function afterHit(w,u,hit)
    local k=tide.get(u)
    fx.hit(u,k,at(w.x,w.y),hit.time,w)
    depth.direct(w,u,hit.time,enemies,k and (k.boss or k.id=='ram'))
    local e=k and meme.effects(k)
    if e and e.splash then
        for _,v in ipairs(built.base or {}) do
            if v~=w and v.hp>0 and (v.x-w.x)^2+(v.y-w.y)^2<=e.splashRadius^2 then
                local arc={round=hit.round,source=hit.source,seq=hit.seq,target=v.id,
                    time=hit.time,interval=hit.interval,actual=e.splash}
                apply(v,arc)
                effects.arc(at(w.x,w.y),at(v.x,v.y),now(),true)
                M.interrupt(v)
                meme.flash(v,'链弧 -'..arc.actual)
            end
        end
    end
    if w.form==1 and hit.time>=(w.shockAt or 0) then
        w.shockAt=hit.time+1
        for _,v in ipairs(enemies) do
            if live(v) and distance(v:get_point(),at(w.x,w.y))<=340 then
                w.unit:damage{target=v,type='物理',damage=24,no_miss=true}
            end
        end
        effects.field(w.x,w.y,340,'heal')
    end
    meme.reflect(w,u,w.unit)
end
function M.strike(u,w)
    local hit,why=measure(u,w)
    if not hit then return nil,why end
    apply(w,hit)
    if hit.actual>0 then afterHit(w,u,hit) end
    if hit.actual>0 then M.interrupt(w);prune() end
    return hit
end

-- 同一轮先验证全部近战、读取引擎实扣，待同刻塔箭发出后再统一注销死亡。
local resolving=false
function M.resolving() return resolving end
local tags,shadows={},{}
local function drawSockets(t)
    if not owner then return end
    local shade=projector(shadows,owner,21)
    local mark=projector(tags,owner,22)
    local i=0
    local function pop(p,label,offset,shift,heal,gold)
        local left,bottom=health.float(p,offset,shift,math.min(286,math.max(88,utf8.len(label)*22+8)),32)
        if not left then return end
        i=i+1
        shade(i,p,label,21,14,19,25,bottom-1.5,nil,left)
        mark(i,p,label,21,heal and 117 or gold and 255 or 68,heal and 255 or gold and 201 or 243,heal and 154 or gold and 86 or 255,bottom,nil,left)
    end
    depth.warnings(t,pop)
    for j=#receipts,1,-1 do
        local r=receipts[j]
        local age=t-r.start
        if age>=1.1 then table.remove(receipts,j)
        else pop(at(r.x,r.y),r.text,138+age*30,0,r.repair,true) end
    end
    local function tag(w,p,offset)
        if not w.flash or t>=w.expires then return end
        local label=w.flash
        pop(p,label,offset+14*(1-(w.expires-t)/.48),w.kind=='base' and 46 or 0,
            label:find('修复') or label:find('生机'),meme.effects(w).reflect)
    end
    for _,u in ipairs(enemies) do
        local k=tide.get(u)
        local label=k and live(u) and depth.label(k,t)
        if label then pop(u:get_point(),label,k.barOffset+112,0,false,true) end
    end
    if live(builder) then tag(meme.hero,builder:get_point(),134) end
    for _,w in ipairs(wall.parts) do
        tag(w,at(w.x,w.y),130)
    end
    for n=i+1,#tags do tags[n]:set_visible(false);shadows[n]:set_visible(false) end
end
function M.front(u,trigger)
    if not live(u) or not live(builder) then return end
    local p,h=u:get_point(),builder:get_point()
    local d=brain.decision(u)
    if d and d.target~=0 then
        local target=instances[d.target]
        if M.valid(target) and gap(target,p)<=trigger then return target end
    end
    local nearest,r={x=h:get_x(),y=h:get_y()},distance(p,h)
    for _,w in ipairs(wall.parts) do
        if M.valid(w) and gap(w,p)<r then nearest,r=w,gap(w,p) end
    end
    if r<=trigger then return nearest end
end
function M.smash(u,area)
    local n=0
    if area.shape=='line' then
        local guard,d=nil,math.huge
        for _,w in ipairs(wall.parts) do
            if M.valid(w) and tide.inside(area,w.x,w.y) and meme.effects(w).reflect then
                local r=(w.x-area.x)^2+(w.y-area.y)^2
                if r<d then guard,d=w,r end
            end
        end
        depth.push(u,area.fx,area.fy,math.min(area.length,math.sqrt(d)))
        if guard then
            fx.shake(guard,now(),owner)
            depth.direct(guard,u,now(),enemies,true)
            depth.parry(u,guard,now())
            return
        end
    end
    fx.burst(area,now())
    -- 蓄力段已播放，峰值落击。
    for _,w in ipairs(wall.parts) do
        if M.valid(w) and not rules.invincible and tide.inside(area,w.x,w.y) then
            fx.shake(w,now())
            fx.number(at(w.x,w.y),math.min(w.hp,area.skill.structure),false,now())
            apply(w,{source=u:get_id(),target=w.id,seq=0,time=now(),interval=area.skill.cooldown+area.skill.windup,actual=area.skill.structure})
            M.interrupt(w)
            meme.reflect(w,u,w.unit)
            n=n+1
        end
    end
    if live(builder) and not require('combat_debug').hero.god then
        local p=builder:get_point()
        if tide.inside(area,p:get_x(),p:get_y()) then
            if area.shape=='fan' then depth.push(builder,area.fx,area.fy,280) end
            local hp=builder:get_hp()-meme.reduce(area.skill.hero)
            fx.number(p,builder:get_hp()-math.max(0,hp),false,now())
            if builder:get_hp()-hp>=50 then require('combat_sound').play('injury',nil,now()) end
            if hp<=0 then builder:kill_by(u) else builder:set_hp(hp) end
            M.interrupt(builder)
            meme.reflect(meme.hero,u,builder)
            n=n+1
        end
    end
    trace('SMASH targets=%d',n)
    prune()
end

local slows=setmetatable({},{__mode='k'})
local function restore(u,carrier,amount)
    local hp=u:get_hp()
    local gain=math.min(amount,u:get_attr('最大生命')-hp)
    if gain>0 then
        u:set_hp(hp+gain)
        meme.flash(carrier,'生机 +'..math.floor(gain))
    end
end
local function sustain(t,fight)
    local function selfHeal(u,carrier)
        if not carrier or not live(u) then return end
        local e=meme.effects(carrier)
        if e.heal and t>=(carrier.healAt or 0) then
            restore(u,carrier,e.heal)
            carrier.healAt=t+e.healEvery
        end
    end
    if fight then for _,u in ipairs(enemies) do selfHeal(u,tide.get(u)) end end
    selfHeal(builder,meme.hero)
    for _,w in ipairs(built.base or {}) do
        local e=meme.enabled(w)
        if e and e.heal then
            local r=e.healRadius
            if t>=(w.healAt or 0) then
                depth.store(w,e)
                w.healAt=t+e.healEvery
                if live(builder) and distance(at(w.x,w.y),builder:get_point())<=r then restore(builder,meme.hero,e.heal) end
                for _,v in ipairs(built.base) do
                    if v.hp>0 and (v.x-w.x)^2+(v.y-w.y)^2<=r*r then
                        local gain=math.min(e.heal,v.maxHp-v.hp)
                        if gain>0 then
                            v.hp=v.hp+gain
                            meme.flash(v,'修复 +'..gain)
                            trace('HEAL id=%d gain=%g',v.id,gain)
                        end
                    end
                end
            end
            effects.field(w.x,w.y,r*(1-.16*(w.healAt-t)/e.healEvery),'heal')
        end
    end
end

-- 减速只占用自己写入的属性差额。与潮汐固定增量正交，改基础值前先撤回。
function M.releaseSlow(u)
    local slow=slows[u]
    if not slow then return end
    if live(u) then
        u:add_attr('移动速度',slow.speed,'增益')
        u:add_attr('攻击速度',slow.rate,'增益')
    end
    slows[u]=nil
    return slow
end
function M.applySlow(u,e,untilTime)
    local slow=slows[u]
    if slow and (slow.stats.moveLoss~=e.moveLoss or slow.stats.attackLoss~=e.attackLoss) then
        M.releaseSlow(u)
        slow=nil
    end
    if not slow then
        local k=tide.get(u)
        local speed,rate=u:get_attr('移动速度','基础'),u:get_attr('攻击速度','基础')
        slow={speed=(speed-(k and k.surge or 0))*(e.moveLoss or 0),rate=rate*(e.attackLoss or 0),stats=e}
        slows[u]=slow
        u:add_attr('移动速度',-slow.speed,'增益')
        u:add_attr('攻击速度',-slow.rate,'增益')
    end
    slow.untilTime=math.max(slow.untilTime or 0,untilTime)
end
local function aura(t,fight)
    local heroStats=meme.effects(meme.hero)
    local pulse=fight and live(builder) and heroStats.shockRadius
    local origin=pulse and builder:get_point()
    local fields={}
    if fight then
        for _,w in ipairs(built.base or {}) do
            local e=meme.enabled(w)
            if e and e.pulseRadius then
                effects.field(w.x,w.y,e.pulseRadius)
                fields[#fields+1]={x=w.x,y=w.y,stats=e}
            end
        end
    end
    local shock,drained=false,nil
    for _,u in ipairs(enemies) do
        if live(u) then
            local k=tide.get(u)
            local p=u:get_point()
            if k then tide.motion(u,t) end
            if fight and k and (not k.home or k.home.alert) and live(builder) then
                local e=meme.effects(k)
                if e.drain then
                    effects.field(p:get_x(),p:get_y(),e.drainRadius,true)
                    if distance(builder:get_point(),p)<=e.drainRadius then drained=math.max(drained or 0,e.drain) end
                end
                if e.devourRadius and t>=(k.nextBite or 0) and depth.guard(wall.parts,p,u,t) then
                    k.nextBite=t+e.biteEvery
                elseif e.devourRadius and t>=(k.nextBite or 0) and require('grove').devour(p,t,e.devourRadius) then
                    k.nextBite=t+e.biteEvery
                    trace('DEVOUR actor=%d',u:get_id())
                end
            end
            local slow=slows[u]
            local hit=pulse and distance(origin,p)<=pulse and t>=(meme.hero.nextPulse or 0)
            local fog=fight and tower.chilled(u,t)
            for _,field in ipairs(fields) do
                if (field.x-p:get_x())^2+(field.y-p:get_y())^2<=field.stats.pulseRadius^2 then
                    fog=field.stats
                    break
                end
            end
            if hit then shock=true end
            if fog or hit then
                M.applySlow(u,hit and heroStats or fog,t+(hit and heroStats.shockSeconds or 0))
            elseif slow and (not fight or not pulse or t>=slow.untilTime) then M.releaseSlow(u) end
        else slows[u]=nil end
    end
    local speed=live(builder) and meme.drain(builder,drained)
    if speed then
        if drained then meme.flash(meme.hero,'感能减速') end
        trace('DRAIN heroSpeed=%g',speed)
    end
    if shock then meme.hero.nextPulse=t+heroStats.shockEvery;meme.flash(meme.hero,'感能震荡') end
    if pulse and (meme.hero.nextPulse or 0)>t+heroStats.shockEvery-.6 then
        effects.field(origin:get_x(),origin:get_y(),pulse*(t+heroStats.shockEvery-meme.hero.nextPulse)/.6)
    end
end
local function special(w,u,amount,heavy,blast)
    if rules.invincible or not M.valid(w) then return end
    local hit={source=u:get_id(),target=w.id,seq=0,time=now(),interval=1,actual=amount}
    apply(w,hit)
    M.interrupt(w)
    if not blast then
        fx.hit(u,tide.get(u),at(w.x,w.y),hit.time,w)
        depth.direct(w,u,hit.time,enemies,heavy)
        meme.reflect(w,u,w.unit)
    end
end
function M.defend(t,fight,attacks,ended,receive)
    prune()
    if not routeTimer and next(resources) then
        for u,path in pairs(paths) do if path.via then advance(u,path) end end
    end
    if fight or (not ended and depth.pending()) then
        resolving=true
        depth.tick(t,wall.parts,enemies,special,M.ready,builder)
        resolving=false
        prune()
    end
    aura(t,fight)
    local pending={}
    if fight and arrived and not attacks then
        attacks=live(builder) and brain.pack(enemies,builder,M.hunt) or {}
    end
    resolving=true
    -- 先取齐同帧攻人和攻墙的有效命中。链弧、反伤和打断不得让已到峰帧的攻击失效。
    local melee=fight and collectMelee(t)
    if fight and attacks then
        for _,a in ipairs(attacks) do
            local hit=measure(a.source,a.target)
            if hit then pending[#pending+1]={target=a.target,hit=hit,source=a.source} end
        end
    end
    if melee then resolveMelee(t,melee) end
    local preview=M.previewing() and input.draft.preview
    for _,w in ipairs(built.base or {}) do
        if w.form==3 then effects.field(w.x,w.y,760,'warm') end
    end
    tower.tick(built.base or {},enemies,t,fight,brain.record,owner,input.structure,preview,preview and input.draft.reason)
    for _,a in ipairs(pending) do apply(a.target,a.hit) end
    if melee and receive then
        for _,a in ipairs(melee) do if a.received then receive(a.source) end end
    end
    for _,a in ipairs(pending) do
        if a.hit.actual>0 then afterHit(a.target,a.source,a.hit) end
    end
    if fight then
        if live(builder) then
            meme.cut(meme.hero,t,enemies,builder,function(p,radius)
                local origin=builder:get_point()
                return distance(origin,p)<=radius and M.lineClear(origin,p)
            end)
        end
    end
    resolving=false
    if #pending>0 then
        prune()
        for _,a in ipairs(pending) do
            if a.hit.actual>0 then M.interrupt(a.target) end
        end
    end
    if not ended and live(builder) then sustain(t,fight) end
    health.draw(owner,wall.parts,live(builder) and builder or nil,t,STEP,enemies)
    drawSockets(t)
    fx.draw(owner,t,enemies,tide)
end

function M.transients()
    local activeSlows=0
    for _ in pairs(slows) do activeSlows=activeSlows+1 end
    return {timers=(input.draft and input.draft.timer and 1 or 0)+(routeTimer and 1 or 0),popup=#receipts,
        slows=activeSlows,paths=next(paths)~=nil,quote=input.quote~=nil,draft=input.draft~=nil}
end
function M.reset()
    receipts={}
    for u in pairs(slows) do M.releaseSlow(u) end
    hide(probes)
    hide(tags)
    hide(shadows)
    health.hide()
    M.wave(nil)
    for n in pairs(resources) do M.releaseResource(n) end
    history,active={},nil
    M.select(nil)
    tower.reset()
    M.cancel()
    if routeTimer then routeTimer:remove(); routeTimer=nil end
    paths={}
    for _,parts in pairs(built) do for _,part in ipairs(parts) do dismantle(part) end end
    wall,built,spill={parts={}},{},{}
    players.resetAccounts()
    enemies,entries,sourcePoints={},{},{}
    nextOrderId=0
    round,instances,byPart=round+1,{},{}
    owner,builder,birth=nil,nil,nil
end
return M
