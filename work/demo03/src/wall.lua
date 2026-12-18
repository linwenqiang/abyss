-- Demo 03 · 1 份材料放下 1 段藤木墙。模型每节 150 cm，共用一条碰撞带。
local M = {}
local HALF_X, HALF_Y, LIMIT = 75, 375, 3500
local draft, wall, timer, hooked
local paths, labels = {}, {}
local function at(x,y) return y3.point.create(x,y) end
local function xy(p) return p:get_x(), p:get_y() end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function snap(v) return math.floor(v/50)*50+25 end
local function distance(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function gap(w,p)
    return math.max(math.abs(p:get_x()-w.x)-HALF_X, math.abs(p:get_y()-w.y)-HALF_Y)
end

-- 只由角色位置决定刷怪点。贴近地图上下边缘时让连线稍向场内倾斜。
function M.spawnOffset(hero)
    local x,y=xy(hero:get_point())
    return x+820>LIMIT and -820 or 820, y>3100 and -800 or (y< -3100 and 800 or 0)
end

local function candidate(point)
    if not point or not draft or not live(draft.hero) then return nil,'请指向地面' end
    local x,y=xy(point)
    if not (math.abs(x)<math.huge and math.abs(y)<math.huge) then return nil,'超出场地' end
    local w={x=snap(x),y=snap(y),cells={},units={}}
    if math.abs(w.x)+HALF_X>LIMIT or math.abs(w.y)+HALF_Y>LIMIT then return w,'超出场地' end
    if gap(w,draft.hero:get_point())<130 then return w,'离角色太近' end
    if gap(w,draft.spawn)<180 then return w,'挡住了出生点' end
    for i=-1,1 do for j=-7,7 do
        local p=at(w.x+50*i,w.y+50*j)
        local c=y3.ground.get_collision(p)
        if c==1 or c=='1' then return w,'地面有阻挡' end
        w.cells[#w.cells+1]=p
    end end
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
    return slab(ax-w.x,b:get_x()-ax,HALF_X+pad) and slab(ay-w.y,b:get_y()-ay,HALF_Y+pad)
end

-- 单矩形的最短可行绕路只需经过一个角或同侧的两个角。
local function detour(a,b,pad)
    local best,cost=nil,math.huge
    for _,p in ipairs(wall.corners) do
        if not crosses(wall,a,p,pad) then
            local first=distance(a,p)
            for _,q in ipairs(wall.corners) do
                if (first>34 or p~=q) and not crosses(wall,p,q,pad) and not crosses(wall,q,b,pad) then
                    local d=first+distance(p,q)+distance(q,b)
                    -- 精确到达第一角时，p→q 和直接走 q 可能同长。
                    if d<cost then
                        best,cost=p,d
                        if first<=34 and not crosses(wall,a,q,pad) then best=q end
                    end
                end
            end
        end
    end
    return best
end

local function advance(u,path)
    if not live(u) or (path.target and not live(path.target)) then paths[u]=nil; return end
    local a,b=u:get_point(),path.dest or path.target:get_point()
    local pad=math.max(0,math.min(path.clearance,gap(wall,a)-2,gap(wall,b)-2))
    if crosses(wall,a,b,pad) then
        if path.via and distance(a,path.via)>34 and not crosses(wall,a,path.via,pad) then
            if not u:is_moving() then u:move_to_pos(path.via,0) end
            return
        end
        local via=detour(a,b,pad)
        path.via,path.direct=via,nil
        if via then u:move_to_pos(via,0) else u:stop() end
    elseif path.target then
        -- 只在转入追击时发一次普攻，避免反复打断前摇。
        if not path.direct then
            path.via,path.direct=nil,true
            u:attack_target(path.target,0)
        end
    else
        paths[u]=nil
        u:move_to_pos(b,0)
    end
end

local function command(u,target,dest,clearance)
    if not wall then return false end
    local path={target=target,dest=dest,clearance=clearance}
    paths[u]=path
    advance(u,path)
    return true
end
function M.hunt(beast,hero) return command(beast,hero,nil,100) end
function M.attack(hero,beast) return command(hero,beast,nil,65) end
function M.move(hero,dest)
    if not wall then return false end
    if gap(wall,dest)<65 then
        -- 落点在墙上，沿点击线回退到来向最近的可走位置。
        local x,y=xy(hero:get_point())
        local dx,dy=dest:get_x()-x,dest:get_y()-y
        local lo,hi=0,1
        for i=1,12 do
            local t=(lo+hi)/2
            if crosses(wall,hero:get_point(),at(x+dx*t,y+dy*t),65) then hi=t else lo=t end
        end
        dest=at(x+dx*lo,y+dy*lo)
    end
    return command(hero,nil,dest,65),dest
end
function M.stop(u) paths[u]=nil end
function M.busy(u) return paths[u]~=nil and paths[u].via~=nil end

-- 预览只画投影，未落地时不创建单位、不占格。节点随镜头重投影，取消后复用。
local function hide()
    for _,n in ipairs(labels) do n:set_visible(false) end
end
local function preview()
    local point=draft.player:get_mouse_pos()
    local w,reason=candidate(point)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local function mark(i,p,text,size,r,g,b,offset)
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
        n:set_text_color(r,g,b,255)
        n:set_text(text)
        n:set_visible(true)
    end
    if not w then hide() end
    mark(1,draft.spawn,'▼ 来敌',21,255,145,85)
    mark(2,draft.middle,'◇',28,255,230,153)
    if not w then return end
    local r,g,b=reason and 255 or 98,reason and 95 or 255,reason and 81 or 175
    for j=-7,7 do mark(j+10,at(w.x,w.y+j*50),'■',19,r,g,b) end
    local txt=reason or (crosses(w,draft.hero:get_point(),draft.spawn,0) and '可建 · 拦路' or '可建')
    mark(18,at(w.x,w.y),txt,21,r,g,b,35)
end
local function removeTimer()
    if timer then timer:remove(); timer=nil end
end
function M.cancel()
    if not draft then return end
    draft=nil
    removeTimer()
    hide()
end
function M.begin(player,hero)
    if wall or not live(hero) then return false end
    M.cancel()
    local x,y=xy(hero:get_point())
    local dx,dy=M.spawnOffset(hero)
    draft={player=player,hero=hero,spawn=at(x+dx,y+dy),middle=at(x+dx/2,y+dy/2)}
    preview()
    timer=y3.timer.loop(.05,preview,'Abyss wall preview')
    return true
end

local function dismantle(w)
    for _,u in ipairs(w.units) do if u:is_exist() then u:remove() end end
    for i=1,w.sealed or 0 do y3.ground.set_collision(w.cells[i],false,true,false) end
end
local function build(w)
    for j=-2,2 do
        local u=assert(y3.unit.create_unit(draft.player,520002,at(w.x,w.y+150*j),90))
        w.units[#w.units+1]=u
        u:set_name_show_type('无')
        u:set_alert_range(0)
        u:set_collision_radius(0)
        for _,state in ipairs({'禁止普攻','无敌','无法被选中','无法被攻击','无视动态碰撞'}) do
            u:add_state(state)
        end
    end
    for i,p in ipairs(w.cells) do
        y3.ground.set_collision(p,true,true,false)
        w.sealed=i
    end
    w.corners={}
    for _,dy in ipairs({-1,1}) do for _,dx in ipairs({-1,1}) do
        local x=math.min(LIMIT,math.max(-LIMIT,w.x+dx*(HALF_X+160)))
        local y=math.min(LIMIT,math.max(-LIMIT,w.y+dy*(HALF_Y+160)))
        if math.abs(x-w.x)>HALF_X+100 and math.abs(y-w.y)>HALF_Y+100 then
            w.corners[#w.corners+1]=at(x,y)
        end
    end end
end
function M.place(point)
    if not draft then return false,'请先按 B' end
    local w,reason=candidate(point)
    if reason then return false,reason end
    local ok,err=pcall(build,w)
    if not ok then
        dismantle(w)
        log.info('[Abyss03] WALL_ERROR '..tostring(err))
        return false,'建造失败'
    end
    w.hero=draft.hero
    M.cancel()
    wall=w
    if not hooked then
        -- 出手后对方移到墙后，结算帧再挡一次。
        y3.game:event('单位-受到伤害时',function(_,d)
            local src,dst=d.source_unit,d.target_unit or d.unit
            if wall and (src==wall.hero or dst==wall.hero) and live(src) and live(dst)
                and crosses(wall,src:get_point(),dst:get_point(),0) then
                d.damage_instance:set_damage(0)
            end
        end)
        hooked=true
    end
    timer=y3.timer.loop(.05,function()
        for u,path in pairs(paths) do advance(u,path) end
    end,'Abyss wall route')
    return true
end
function M.reset()
    M.cancel()
    removeTimer()
    paths={}
    if wall then dismantle(wall); wall=nil end
end
return M
