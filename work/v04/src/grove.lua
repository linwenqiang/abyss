-- 手采与自动采集共用库存、再生时钟和入账路径。
local meme=require 'meme'
local B = require 'buildings'
local wall = require 'wall'

local M = { nodes = {} }
local owner, hero, notify, labels = nil, nil, nil, {}
local treeScale = B.wood.scale
local woodCfg = B.wood

local function point(x, y) return y3.point.create(x, y) end
local function dist(a, b)
    return ((a:get_x() - b:get_x()) ^ 2 + (a:get_y() - b:get_y()) ^ 2) ^ .5
end
local function live(u) return u and u:is_exist() and u:is_alive() end

local function drawLabel(i, p, text, dy, c, font)
    if not owner or not y3.ui or not y3.game.world_pos_to_camera_pos then return end
    local v = labels[i]
    local w, h = y3.ui.get_window_width(), y3.ui.get_window_height()
    local x, y = y3.game.world_pos_to_camera_pos(p)
    if not x or not y or not h or h <= 0 or x < 0 or x > w or y < .14 * h or y > .95 * h then
        if v then v:set_visible(false) end
        return
    end
    if not v then
        local root = y3.ui.get_ui(owner, 'CommandHUD')
        if not root then return end
        v = root:create_child('文本')
        v:set_intercepts_operations(false)
        v:set_anchor(.5, .5)
        v:set_ui_size(220, 36)
        v:set_text_alignment('中', '中')
        v:set_z_order(15)
        labels[i] = v
    end
    v:set_pos(x * 1080 / h, y * 1080 / h + dy)
    v:set_font_size(font or 17)
    v:set_text_color(c[1], c[2], c[3], 255)
    v:set_text(text)
    v:set_visible(true)
end

local green, amber, dim = { 174, 254, 159 }, { 255, 211, 120 }, { 190, 208, 220 }

function M.isGathering()
    return M.active ~= nil
end

function M.isHarvesting()
    return M.active ~= nil and M.active.started ~= nil
end

function M.stock()
    local left,capacity=0,0
    for _,n in ipairs(M.nodes) do
        left,capacity=left+n.left,capacity+n.capacity
    end
    return left,capacity
end

function M.state()
    local n = M.active or M.nodes[1]
    if not n then return nil end
    return {
        left = n.left,
        capacity = n.capacity,
        active = M.active == n,
        started = n.started,
        empty = n.empty,
        progress = M.progress,
    }
end

function M.sources()
    local pts = {}
    for i, n in ipairs(M.nodes) do pts[i] = n.p end
    return pts
end

function M.draw(t)
    local index = 0
    local function show(...)
        index = index + 1
        drawLabel(index, ...)
    end
    for _, n in ipairs(M.nodes) do
        local s
        local color = green
        local font = 15
        if n.rich then
            local seconds=math.max(0,math.ceil(n.expires-t))
            s,color,font=('富矿 ×2 · %d 份 · %ds'):format(n.left,seconds),amber,17
            if n==M.active and M.progress then s=('富矿 ×2 · %s'):format(M.progress) end
        elseif n.left <= 0 then
            local leftSec = math.ceil(math.max(0, (n.empty or t) + woodCfg.regen - t))
            s = ('再生 %ds'):format(leftSec)
            color = dim
        elseif n == M.active and M.progress then
            s = M.progress
            color = amber
            font = 18
        else
            s = ('活木 %d'):format(n.left)
        end
        if n.devoured and t-n.devoured<.7 then s,color='噬源 -1',amber end
        show(n.p, s, n.rich and 112 or 82, color, font)
        if n.hitAt and t - n.hitAt < .65 then
            show(n.p, '+' .. (n.gain or woodCfg.yield) .. ' 建材', (n.rich and 148 or 114) + (t - n.hitAt) * 80, amber, 22)
        end
    end
    for i, v in pairs(labels) do
        if i > index then v:set_visible(false) end
    end
end

function M.hide()
    for _, v in pairs(labels) do v:set_visible(false) end
end

function M.stop(keepMovement)
    local n = M.active
    if n and not n.started and not keepMovement then
        wall.stop(hero)
        if live(hero) then hero:stop() end
    end
    if n and n.playing and live(hero) and hero.stop_animation then
        pcall(hero.stop_animation, hero, n.playing)
    end
    if n then n.playing, n.swing, n.started, n.best, n.deadline = nil, nil, nil, nil, nil end
    M.active, M.progress = nil, nil
end

local function makeNode(pos,stock,expires)
    local u=y3.unit.create_unit(owner,520020,pos,50)
    if not u then return end
    u:set_name_show_type('无')
    u:set_blood_bar_type('无')
    u:set_alert_range(0)
    u:set_collision_radius(0)
    for _,state in ipairs({'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','无视动态碰撞','AI无视'}) do
        u:add_state(state)
    end
    u:replace_model(woodCfg.model)
    local scale=treeScale*(expires and 1.42 or 1)
    u:set_scale(scale)
    if expires then u:set_outlined_color(255,198,40);u:set_outline_visible(true) end
    if u.handle then
        pcall(function()
            u.handle:api_hide_head_bar(true)
            u.handle:api_set_unit_is_mini_map_show(false)
        end)
    end
    local n={p=pos,u=u,left=stock,capacity=stock,rich=expires~=nil,expires=expires,scale=scale,total=0}
    M.nodes[#M.nodes+1]=n
    return n
end

function M.richPoint()
    for _,v in ipairs({{-1175,175},{-1075,-405},{-1725,225},{-1525,975},{-1875,-575}}) do
        local p=point(v[1],v[2])
        if wall.resourceSpace(p) and (not live(hero) or dist(hero:get_point(),p)>B.sourceHalf) then
            return p
        end
    end
end

function M.openMine(expires)
    local p=M.richPoint()
    if not p then return end
    local n=makeNode(p,48,expires)
    wall.sources(M.sources())
    return n
end

function M.closeMine(n)
    if not n or not n.rich then return end
    if M.active==n then M.stop() end
    if n.u and n.u:is_exist() then n.u:remove() end
    for i,node in ipairs(M.nodes) do if node==n then table.remove(M.nodes,i);break end end
    for _,w in ipairs(wall.structures()) do if w.harvesting==n then w.harvesting=nil end end
    wall.sources(M.sources())
    M.hide()
end

function M.reset(p, h, say)
    M.stop()
    owner, hero, notify = p, h, say or function() end
    for _, n in ipairs(M.nodes) do
        if n.u and n.u:is_exist() then n.u:remove() end
    end
    M.hide()
    M.nodes = {}
    -- 四处近点，十处拓展点。东侧留出来敌通道。
    local points = {
        point(-765,105), point(-490,-405), point(50,-505), point(-380,630),
        point(-1530,-770), point(-935,-780), point(-135,-950), point(630,-895),
        point(1375,-650), point(-1475,-150), point(-1360,555), point(-900,890),
        point(250,850), point(950,795),
    }
    for _,p in ipairs(points) do makeNode(p,woodCfg.stock) end
    wall.sources(M.sources())
end

-- 放置建筑时仅以树干 3×3 占地截获，树冠后方仍可合法建造。
function M.pickBase(p)
    if not p then return end
    for _, n in ipairs(M.nodes) do
        if math.abs(p:get_x() - n.p:get_x()) <= B.sourceHalf
            and math.abs(p:get_y() - n.p:get_y()) <= B.sourceHalf then
            return n
        end
    end
end

function M.pick(p)
    if not p then return end
    for _, n in ipairs(M.nodes) do
        local x, y = n.p:get_x(), n.p:get_y()
        local dx, dy = p:get_x() - x, p:get_y() - y
        if dx * dx + dy * dy <= 132 ^ 2 then return n end
    end
end

local gather

local function face(p, n)
    if hero.set_facing and p.get_angle_with and dist(p, n.p) > 1 then
        hero:set_facing(p:get_angle_with(n.p), 0)
    end
end

function M.devour(p,t,radius)
    for _,n in ipairs(M.nodes) do
        if n.left>0 and dist(p,n.p)<=radius then
            n.left=n.left-1
            if n.left==0 then n.empty=t end
            n.devoured=t
            return true
        end
    end
end

local function collect(n, t, amount, w)
    local count = math.min(n.left, amount)
    if count <= 0 then return end
    n.left = n.left - count
    if n.left == 0 then n.empty = t end
    count=count*(n.rich and 2 or 1)
    n.total=n.total+count
    wall.addWood(count,n.rich and '原质富矿' or w and '自动采集' or '手采',w and w.player_id)
    n.hitAt, n.gain = t, count
    if n.u and n.u:is_exist() then
        n.u:set_scale(n.scale * .9)
        n.restore = t + .12
    end
    if log and log.info then
        log.info(('[Grove] %s +%d left=%d balance=%d'):format(w and 'AUTO' or 'HAND',count,n.left,wall.wood()))
    end
    return count
end

local function automate(w,t)
    local e=meme.enabled(w)
    if not e or not e.gatherRadius then
        w.harvestAt,w.harvesting=nil,nil
        return
    end
    local best=e.gatherRadius^2
    local nearest,second,nextBest=nil,nil,best
    for _,n in ipairs(M.nodes) do
        if n.left>0 then
            local d=(n.p:get_x()-w.x)^2+(n.p:get_y()-w.y)^2
            if n.rich and d<=e.gatherRadius^2 then d=-1 end
            if d<=best then
                second,nextBest=nearest,best
                best,nearest=d,n
            elseif d<=nextBest then second,nextBest=n,d end
        end
    end
    w.harvesting=nearest
    if not nearest then w.harvestAt=nil;return end
    w.harvestAt=w.harvestAt or t+e.gatherEvery
    if t+1e-6>=w.harvestAt then
        local gain=collect(nearest,t,1,w)
        if second and e.loads==2 then
            gain=gain+collect(second,t,1,w)
            local fx=require 'tower_ring'
            fx.arc(point(w.x,w.y),nearest.p,t)
            fx.arc(point(w.x,w.y),second.p,t)
            meme.flash(w,'双采 +'..gain)
            log.info('[Grove] DOUBLE +'..gain)
        else meme.flash(w,'自动采集 +'..gain) end
        -- 以原截止点续期，避免逐次积累轮询误差。跨过整轮则重置，不补发。
        local due=w.harvestAt+e.gatherEvery
        w.harvestAt=due>t and due or t+e.gatherEvery
    end
end

function M.begin(n, t, onAccepted)
    if not n then return false end
    if n.left <= 0 then
        notify('活木已采空 · 再生中')
        return false
    end
    if M.active == n then return true end
    local p=hero:get_point()
    local dest=wall.harvestPoint(p,n.p)
    if not dest then
        notify('无可达采集点')
        return false
    end
    if onAccepted then onAccepted() end
    M.stop()
    wall.stop(hero)
    hero:stop()
    M.active, M.progress = n, '前往活木'
    n.deadline, n.started, n.best = t + 5, nil, math.huge
    if wall.canGather(p,n.p) then
        gather(n, t)
    elseif not wall.move(hero,dest) then
        hero:move_to_pos(dest,0)
    end
    return true
end

gather = function(n, t)
    if not live(hero) then M.stop(); return end
    local p = hero:get_point()
    local d = dist(p, n.p)
    if not wall.canGather(p,n.p) then
        if d < (n.best or math.huge) - 10 then
            n.best, n.deadline = d, t + 4
        end
        if t > (n.deadline or t) or n.started then
            notify('采集中断')
            M.stop()
        end
        return
    end
    if not n.started then
        wall.stop(hero)
        hero:stop()
        face(p, n)
        n.started,n.lastWork,n.work = t,t,0
    elseif hero:is_moving() then
        M.stop()
        return
    end
    local seconds = woodCfg.seconds
    meme.hero.workAt=t
    local e=meme.effects(meme.hero)
    n.work=n.work+(t-n.lastWork)*meme.rate()*(e.handRate or 1)
    n.lastWork=t
    if n.work + 1e-6 >= seconds then
        collect(n,t,woodCfg.yield*(e.handYield or 1))
        n.started,n.work = t,0
        if n.left <= 0 then
            M.stop()
            return
        end
    end
    if M.active then
        local elapsed = n.work
        local pct = math.min(99, math.floor(elapsed / seconds * 100))
        M.progress = ('手采 %d%% · 剩 %d/%d'):format(pct, n.left, n.capacity)
    end
end

function M.step(t,structures)
    for _, n in ipairs(M.nodes) do
        if n.restore and t >= n.restore then
            if n.u and n.u:is_exist() then n.u:set_scale(n.scale) end
            n.restore = nil
        end
        if not n.rich and n.left == 0 and n.empty and t + 1e-6 >= n.empty + woodCfg.regen then
            n.left, n.capacity, n.empty = woodCfg.stock, woodCfg.stock, nil
            if log and log.info then
                log.info('[AbyssV01Grove] REGEN stock=' .. n.left)
            end
        end
    end
    if M.active then gather(M.active, t) end
    for _,w in ipairs(structures or {}) do automate(w,t) end
    if M.active and M.active.left<=0 then M.stop() end
end

return M
