-- 一条直墙与可穿行的核心。施工前只占用预览，完工复核后才改变寻路和木料。
local B=require 'buildings'
local M={}
local LIMIT, STEP = B.limit,.05
local draft, wall, routeTimer
local enemies,entries={},{}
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
function M.configure(units,points)
    enemies,entries=units,points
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
function M.kind() return draft and draft.kind or nil end
function M.status() return draft and draft.status or nil end
function M.nearCore(hero)
    local core=built.core and built.core[1]
    return core~=nil and live(hero) and distance(hero:get_point(),at(core.x,core.y))<=B.core.radius
end
function M.canBuild(kind)
    local spec=B[kind or 'wall']
    if type(spec)~='table' then return false,'请选择建筑' end
    if M.count(kind)>=spec.max then return false,spec.name..'已建满' end
    if wood<spec.cost then return false,('还差 %d 木'):format(spec.cost-wood) end
    return true
end
function M.spawnOffset(hero)
    local x,y=xy(hero:get_point())
    local origin=primaryEntry()
    return origin:get_x()-x,origin:get_y()-y
end

local function endpoint(sign)
    if wall.yaw==90 then return at(wall.x,wall.y+sign*(wall.hy+wall.step)) end
    return at(wall.x+sign*(wall.hx+wall.step),wall.y)
end
local function blocked(p)
    local c=y3.ground.get_collision(p)
    if type(c)=='userdata' then c=y3.helper.tonumber(c) end
    return c==1 or c=='1' or c==nil
end
local function standPoint(w,hero)
    -- 优先站在角色所在的一侧。靠近边界或旧墙时，尝试其余三个面。
    local x,y=xy(hero:get_point())
    local dx=(x<w.x and -1 or 1)*(w.hx+B.standGap)
    local dy=(y<w.y and -1 or 1)*(w.hy+B.standGap)
    local offsets={{dx,0},{-dx,0},{0,dy},{0,-dy}}
    if (w.spec.extend and w.yaw==0) or (not w.spec.extend and math.abs(y-w.y)>math.abs(x-w.x)) then
        offsets={offsets[3],offsets[4],offsets[1],offsets[2]}
    end
    for _,o in ipairs(offsets) do
        local a,b=w.x+o[1],w.y+o[2]
        if math.abs(a)<=LIMIT and math.abs(b)<=LIMIT then
            local p=at(a,b)
            if not blocked(p) and (not wall or gap(wall,p)>65) then return p end
        end
    end
end
local function candidate(point)
    if not point or not draft or not live(draft.hero) then return nil,'请指向地面' end
    local x,y=xy(point)
    if not (math.abs(x)<math.huge and math.abs(y)<math.huge) then return nil,'超出场地' end
    local w=B.pose(draft.kind,x,y,draft.yaw)
    if wall and w.spec.extend then
        if gap(wall,point)<0 then return w,'这里已有围墙' end
        local a,b=endpoint(-1),endpoint(1)
        local p=distance(a,point)<distance(b,point) and a or b
        if distance(p,point)>B.snapRange then return w,'请接在围墙两端' end
        w=B.pose(draft.kind,p:get_x(),p:get_y(),wall.yaw)
    end
    if math.abs(w.x)+w.hx>LIMIT or math.abs(w.y)+w.hy>LIMIT then return w,'超出场地' end
    for _,parts in pairs(built) do for _,part in ipairs(parts) do
        if math.abs(w.x-part.x)<w.hx+part.hx and math.abs(w.y-part.y)<w.hy+part.hy then
            return w,'与'..part.spec.name..'重叠'
        end
    end end
    if gap(w,draft.hero:get_point())<B.actorGap then return w,'离角色太近' end
    if w.spec.blocks then
        if gap(w,draft.spawn)<B.entryGap then return w,'挡住了出生点' end
        for _,p in ipairs(entries) do
            if gap(w,p)<B.entryGap then return w,'挡住了出生点' end
        end
    end
    for _,u in ipairs(enemies) do
        if live(u) and gap(w,u:get_point())<B.actorGap then return w,'巨蝎占用工地' end
    end
    for _,p in ipairs(w.cells) do if blocked(p) then return w,'地面有阻挡' end end
    w.stand=standPoint(w,draft.hero)
    if not w.stand then return w,'施工点有阻挡' end
    return w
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
-- 结算帧由主脚本统一判定。攻击线只看真实墙格，不扩张到寻路安全间距。
function M.lineClear(a,b)
    return not wall or not crosses(wall,a,b,0)
end

-- 单矩形的最短可行绕路只需经过一个角或同侧的两个角。
local TURN_RANGE=34
local function detour(a,b,pad)
    local best,cost=nil,math.huge
    for _,p in ipairs(wall.corners) do
        if wall.room[p]>pad+TURN_RANGE and not crosses(wall,a,p,pad) then
            local first=distance(a,p)
            for _,q in ipairs(wall.corners) do
                if wall.room[q]>pad+TURN_RANGE and (first>TURN_RANGE or p~=q)
                    and not crosses(wall,p,q,pad) and not crosses(wall,q,b,pad) then
                    local d=first+distance(p,q)+distance(q,b)
                    -- 精确到达第一角时，p→q 和直接走 q 可能同长。
                    if d<cost then
                        best,cost=p,d
                        if first<=TURN_RANGE and not crosses(wall,a,q,pad) then best=q end
                    end
                end
            end
        end
    end
    return best
end

local function advance(u,path)
    if not live(u) then paths[u]=nil; return end
    if path.target and not live(path.target) then
        paths[u]=nil
        if path.via then u:stop() end
        return
    end
    local a,b=u:get_point(),path.dest or path.target:get_point()
    local pad=wall and math.max(0,math.min(path.tight or path.clearance,gap(wall,a)-2,gap(wall,b)-2))
    if wall and crosses(wall,a,b,pad) then
        -- 继续走当前转角，目标明显移位或续墙才重选，不能每帧重发移动。
        if path.via and distance(a,path.via)>TURN_RANGE and distance(path.aim,b)<125
            and not crosses(wall,a,path.via,pad) then
            if not u:is_moving() and now()-path.sent>=.3 then
                path.sent=now()
                u:move_to_pos(path.via,0)
            end
            return
        end
        local via=detour(a,b,pad)
        -- 在地图边缘先绕宽端。若已站在窄缝内，只在脱离时缩小余量，
        -- 为引擎提前停下的距离留空间，否则到不了下一个转角。
        if not via and wall.edgePad<pad then
            via=detour(a,b,wall.edgePad)
            if via then path.tight=wall.edgePad end
        end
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
    elseif path.target then
        -- 同目标高频巡检只更新路径。转进直追时发一次攻击，远处原地丢令才补发。
        local t=now()
        if path.direct then
            if distance(a,b)<=160 or u:is_moving() or (u.is_casting and u:is_casting()) then
                path.sent=t
                return
            end
            if t-path.sent<.9 then return end
        end
        path.via,path.direct,path.sent,path.stalled,path.tight=nil,true,t,nil,nil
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
    if not wall then return false end
    if gap(wall,dest)<65 then
        -- 落点在墙上，沿点击线回退到来向最近的可走位置。
        local start=hero:get_point()
        local pad=math.max(0,math.min(65,gap(wall,start)-2))
        local x,y=xy(start)
        local dx,dy=dest:get_x()-x,dest:get_y()-y
        local lo,hi=0,1
        for i=1,12 do
            local t=(lo+hi)/2
            if crosses(wall,start,at(x+dx*t,y+dy*t),pad) then hi=t else lo=t end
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
    if not w then clearModel(d); return end
    if d.mx==w.mx and d.my==w.my and d.angle==w.yaw then return end
    clearModel(d)
    if not GameAPI or math.abs(w.mx)>LIMIT or math.abs(w.my)>LIMIT then return end
    d.mx,d.my,d.angle=w.mx,w.my,w.yaw
    local p=at(w.mx,w.my).handle
    -- SDK 261203 分开声明了两对创建/销毁接口，场景版接收定点坐标与定点朝向。
    local ok,m
    if GameAPI.create_model_on_point and GameAPI.delete_model_entity then
        ok,m=pcall(GameAPI.create_model_on_point,w.spec.model,p,w.yaw)
        if ok and m and m~=0 then
            d.model,d.deleteModel=m,GameAPI.delete_model_entity
            return
        end
    end
    if not d.warned then
        trace('MODEL_RETRY kind=%s primary=%s',d.kind,tostring(m))
        d.warned=true
    end
    if GameAPI.create_model_in_scene and GameAPI.destroy_model_in_scene then
        ok,m=pcall(GameAPI.create_model_in_scene,w.spec.model,p,Fix32(w.yaw))
        if ok and m and m~=0 then
            d.model,d.deleteModel=m,GameAPI.destroy_model_in_scene
            return
        end
    end
    if not d.unavailable then
        d.unavailable=true
        trace('MODEL_UNAVAILABLE kind=%s fallback=%s',d.kind,tostring(m))
    end
end

local function hide()
    for _,n in pairs(labels) do n:set_visible(false) end
end
local function draw(d,w,reason)
    showModel(d,w)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local function mark(i,p,text,size,r,g,b,offset,alpha)
        local n=labels[i]
        if not n then
            n=y3.ui.get_ui(draft.player,'CommandHUD'):create_child('文本')
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_ui_size(200,50)
            n:set_z_order(50+i)
            n:set_text_alignment('中','中')
            labels[i]=n
        end
        local x,y=y3.game.world_pos_to_camera_pos(p)
        if wh<=0 or not x or not y or x<0 or y<0 or x>ww or y>wh then n:set_visible(false); return end
        n:set_pos(x*1080/wh,y*1080/wh+(offset or 0))
        n:set_font_size(size)
        n:set_text_color(r,g,b,alpha or 255)
        n:set_text(text)
        n:set_visible(true)
    end

    hide()
    if d.spec.blocks then
        mark(1,d.spawn,'▼ 来敌',20,255,156,97)
        for i,p in ipairs(entries) do
            if p~=d.spawn then mark(39+i,p,'▼',16,255,156,97) end
        end
        if not d.site then
            if wall then
                for i,sign in ipairs({-1,1}) do mark(1+i,endpoint(sign),'＋',25,245,212,144) end
            else
                mark(2,d.middle,'◇',27,255,230,153)
            end
        end
    end
    if not w then return end
    local r,g,b=reason and 255 or 84,reason and 79 or 241,reason and 70 or 151
    -- 标记直接投影将要写入的格点，中心、站位、范围均从这个落位对象读取。
    for i,p in ipairs(w.cells) do
        mark(3+i,p,'■',15,r,g,b,0,125)
    end
    local center=at(w.x,w.y)
    if d.ticks then
        local n=math.floor(10*d.ticks/d.duration)
        mark(13,center,string.rep('■',n)..string.rep('□',10-n),14,255,218,151,34)
    end
    mark(14,center,d.status,18,r,g,b,d.ticks and 56 or 40)
    if not reason and w.stand and not d.ticks then mark(15,w.stand,'◇ 施工',15,255,222,160) end
    if d.spec.radius then
        for i=1,24 do
            local theta=i*math.pi/12
            local p=at(w.x+math.cos(theta)*d.spec.radius,w.y+math.sin(theta)*d.spec.radius)
            mark(15+i,p,'●',10,r,g,b,0,180)
        end
    end
end
local function dismantle(w)
    clearModel(w)
    if w.unit and w.unit:is_exist() then w.unit:remove() end
    for i=1,w.sealed or 0 do y3.ground.set_collision(w.cells[i],false,true,false) end
end
local function build(w,d)
    if w.spec.unit then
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
    else
        -- 可通行建筑直接接管预览模型，不额外创建带原生碰撞的建筑单位。
        w.model=assert(d.model,'model unavailable')
        w.deleteModel,d.model,d.deleteModel=d.deleteModel,nil,nil
    end
    if w.spec.blocks then
        for i,p in ipairs(w.cells) do
            y3.ground.set_collision(p,true,true,false)
            w.sealed=i
        end
    end
end
local function extendWall(part)
    if not wall then
        wall={x=part.x,y=part.y,hx=part.hx,hy=part.hy,
            yaw=part.yaw,step=part.yaw==90 and part.hy or part.hx}
    elseif wall.yaw==90 then
        wall.y=wall.y+(part.y>wall.y and part.hy or -part.hy)
        wall.hy=wall.hy+part.hy
    else
        wall.x=wall.x+(part.x>wall.x and part.hx or -part.hx)
        wall.hx=wall.hx+part.hx
    end
    local w=wall
    w.corners,w.room,w.edgePad={},{},math.huge
    for _,dy in ipairs({-1,1}) do for _,dx in ipairs({-1,1}) do
        local x=math.min(LIMIT,math.max(-LIMIT,w.x+dx*(w.hx+160)))
        local y=math.min(LIMIT,math.max(-LIMIT,w.y+dy*(w.hy+160)))
        -- 贴边也保留实际可用的一侧，具体余量按两端到墙的距离判定。
        if math.abs(x-w.x)>w.hx and math.abs(y-w.y)>w.hy then
            local p=at(x,y)
            local room=math.min(math.abs(x-w.x)-w.hx,math.abs(y-w.y)-w.hy)
            w.corners[#w.corners+1]=p
            w.room[p]=room
            w.edgePad=math.min(w.edgePad,room-TURN_RANGE-1)
        end
    end end
    -- 首墙完工时可能已有三条直追命令；续墙还会让旧转角落入新墙格。
    for u,path in pairs(paths) do
        path.via,path.stalled,path.tight=nil,nil,nil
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
local function commit(d)
    local ok,reason=M.canBuild(d.kind)
    if not ok then return false,reason end
    local part
    part,reason=candidate(at(d.site.x,d.site.y))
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
    wood=wood-d.spec.cost
    if d.spec.extend then extendWall(d.site) end
    return true,d.spec.name..'已完工'
end

function M.cancel()
    local d=draft
    if not d then return end
    draft=nil
    if d.timer then d.timer:remove() end
    clearModel(d)
    hide()
    if d.site then
        M.stop(d.hero)
        if live(d.hero) then d.hero:stop() end
    end
end
local function finish(d,ok,reason)
    trace('FINISH kind=%s ok=%s wood=%d reason=%s',d.kind,tostring(ok),wood,reason)
    M.cancel()
    if d.done then d.done(ok,reason) end
end

local function tick(d)
    if draft~=d then return end
    if not live(d.hero) then finish(d,false,'角色无法施工');return end
    if not d.site then
        local ok,p=pcall(d.player.get_mouse_pos,d.player)
        local w,reason=candidate(ok and p or nil)
        showModel(d,w)
        if not reason and not d.model and not d.spec.unit then reason='核心模型不可用' end
        local hint
        if reason then hint=reason
        elseif d.spec.blocks then
            hint=(d.yaw==90 and '纵向' or '横向')..(crosses(w,d.hero:get_point(),d.spawn,0) and ' · 拦路' or '')
        else
            hint='治疗范围 '..d.spec.radius
        end
        d.status=reason or '可建 · '..hint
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
        -- 引擎按帧分派定时器，用局内时间计满两秒，避免帧率改变工时。
        d.ticks=math.floor((now()-d.startTime+.00001)/STEP)
        if d.ticks>=d.duration then
            finish(d,commit(d))
            return
        end
    end
    if d.ticks then d.status=('施工 %d%%'):format(math.floor(100*d.ticks/d.duration)) end
    draw(d,d.site)
end

function M.begin(player,hero,kind)
    if not live(hero) then return false,'角色无法施工' end
    if draft then return false,'正在建造' end
    kind=kind or 'wall'
    local ok,why=M.canBuild(kind)
    if not ok then return false,why end
    local spec=B[kind]
    M.stop(hero)
    local spawn=primaryEntry()
    local d={player=player,hero=hero,spawn=spawn,middle=at((spawn:get_x()-260)/2,(spawn:get_y()+105)/2),
        kind=kind,spec=spec,yaw=spec.extend and wall and wall.yaw or spec.yaw,
        duration=math.floor(spec.seconds/STEP+.5)}
    draft=d
    trace('PREVIEW kind=%s wood=%d',kind,wood)
    tick(d)
    d.timer=y3.timer.loop(STEP,function() tick(d) end,'Abyss wall site')
    return true
end
function M.rotate()
    if not draft or draft.site or not draft.spec.extend or wall then return false,'仅首节可旋转' end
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
    -- 墙体由独立的建筑单位承载，九格预览可单独落位。核心必须保留可见模型。
    if not reason and not d.model and not d.spec.unit then reason='核心模型不可用' end
    if reason then
        d.status=reason
        trace('REJECT kind=%s reason=%s',d.kind,reason)
        draw(d,w,reason)
        return false,reason
    end
    d.site,d.done,d.stand=w,onDone,w.stand
    d.nearest,d.stall,d.age=math.huge,0,0
    d.status='走近工地'
    trace('PLACE kind=%s x=%d y=%d yaw=%d model=%s',d.kind,w.x,w.y,w.yaw,tostring(d.model~=nil))
    draw(d,w)
    if not M.move(d.hero,w.stand) then d.hero:move_to_pos(w.stand,0) end
    return true
end
function M.reset()
    M.cancel()
    if routeTimer then routeTimer:remove(); routeTimer=nil end
    paths={}
    for _,parts in pairs(built) do for _,part in ipairs(parts) do dismantle(part) end end
    wall,built,wood=nil,{},B.initialWood
    enemies,entries={},{}
end
return M
