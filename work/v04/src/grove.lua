-- 手采与自动采集共用库存、再生时钟和入账路径。
local meme=require 'meme'
local B = require 'buildings'
local wall = require 'wall'

local M = { nodes = {} }
local players=require 'players'
local owner, labels = nil, {}
local treeScale = B.wood.scale
local woodCfg = B.wood
local health = require 'structure_health'
local tags = require 'world_tags'

local function point(x, y) return y3.point.create(x, y) end
local function dist(a, b)
    return ((a:get_x() - b:get_x()) ^ 2 + (a:get_y() - b:get_y()) ^ 2) ^ .5
end
local function live(u) return u and u:is_exist() and u:is_alive() end

local function drawLabel(i, p, text, dy, c, font,key)
    if not owner or not y3.ui or not y3.game.world_pos_to_camera_pos then return end
    local v = labels[i]
    local w, h = y3.ui.get_window_width(), y3.ui.get_window_height()
    local x, y = y3.game.world_pos_to_camera_pos(p)
    if not x or not y or not h or h <= 0 or x < 0 or x > w or y < .14 * h or y > .95 * h then
        if v then v:set_visible(false) end
        return
    end
    -- 活木名允许在拥挤处暂隐，采集收益和限时富矿优先保留。
    local size=font or 17
    local width=math.min(220,math.max(74,utf8.len(text)*size))
    local cx,cy=health.label(x*1080/h,y*1080/h+dy,width,size+8,size==15 and 70 or nil,key)
    if not cx then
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
    if v.cx~=cx or v.cy~=cy then v:set_pos(cx,cy);v.cx,v.cy=cx,cy end
    if v.font~=size then v:set_font_size(size);v.font=size end
    if v.rgb~=c then v:set_text_color(c[1],c[2],c[3],255);v.rgb=c end
    if v.caption~=text then v:set_text(text);v.caption=text end
    v:set_visible(true)
end

-- Choose rows once in world space. Camera motion never swaps their order.
local function row(n)
    local dy=n.rich and 94 or 64
    for _,other in ipairs(M.nodes) do
        if other==n then break end
        if other.row and math.abs(n.p:get_y()-other.p:get_y())<70 and
           math.abs(n.p:get_x()-other.p:get_x())<(n.rich and 550 or 240) and other.row==dy then
            dy=dy+25
        end
    end
    return dy
end

local green, amber, dim = { 174, 254, 159 }, { 255, 211, 120 }, { 190, 208, 220 }

local function playerSlot(id)
    return id and players.get(id) or players.primary
end
function M.isGathering(id) return playerSlot(id).input.gather~=nil end
function M.isHarvesting(id)
    local hand=playerSlot(id).input.gather
    return hand~=nil and hand.started~=nil
end

function M.stock()
    local left,capacity=0,0
    for _,n in ipairs(M.nodes) do
        if not n.rich then left,capacity=left+n.left,capacity+n.capacity end
    end
    return left,capacity
end

function M.state(id)
    local hand=playerSlot(id).input.gather
    local n=hand and hand.node or M.nodes[1]
    if not n then return end
    return {left=n.left,capacity=n.capacity,active=hand~=nil,empty=n.empty,
        started=hand and hand.started,progress=hand and hand.progress}
end

function M.sources()
    local pts = {}
    for i, n in ipairs(M.nodes) do pts[i] = n.p end
    return pts
end

function M.draw(t)
    local gameWidth,gameHeight
    if y3.scene_ui then gameWidth,gameHeight=y3.ui.get_window_width(),y3.ui.get_window_height() end
    local hand=players.primary.input.gather
    local active,progress=hand and hand.node,hand and hand.progress
    local index = 0
    local function show(...)
        index = index + 1
        drawLabel(index, ...)
    end
    for _, n in ipairs(M.nodes) do
        local s
        local color = green
        local font = 15
        if n.group and n.rich then
            s,color,font=('%s · 晶髓 %d'):format(n.group.name,n.left),amber,17
        elseif n.rich then
            local seconds=math.max(0,math.ceil(n.expires-t))
            s,color,font=('富矿 ×2 · %d 份 · %ds'):format(n.left,seconds),amber,17
            if n==active and progress then s=('富矿 ×2 · %s'):format(progress) end
        elseif n.left <= 0 then
            local leftSec = math.ceil(math.max(0, (n.empty or t) + woodCfg.regen - t))
            s = ('再生 %ds'):format(leftSec)
            color = dim
        elseif n==active and progress then
            s=progress
            color = amber
            font = 18
        else
            s = ('活木 %d'):format(n.left)
        end
        if n.devoured and t-n.devoured<.7 then s,color='噬源 -1',amber end
        if y3.scene_ui then
            if not live(n.u) or n.rich and n.left<=0 then
                tags.close(n.tag)
                n.tag=nil
            else
                n.tag=n.tag or tags.open(owner,n.p)
                n.row=n.row or row(n)
                tags.caption(n.tag,s,n.row,font,color)
                -- Sample occlusion only. The engine owns translation.
                if health.layout then
                    local x,y=y3.game.world_pos_to_camera_pos(n.p)
                    local h=gameHeight
                    local margin=n.tag.visible==false and 12 or 0
                    local visible=x and y and h>0 and x>0 and x<gameWidth and y>0 and y<h
                        and health.label(x*1080/h,y*1080/h+n.row,math.max(68,utf8.len(s)*font)+margin,
                        font+6+margin,.25)~=nil or false
                    if n.tag.visible~=visible then n.tag.text:set_visible(visible);n.tag.visible=visible end
                end
            end
        else
            show(n.p,s,n.rich and 94 or 64,color,font)
        end
        if n.hitAt and t - n.hitAt < .65 then
            show(n.p, '+' .. (n.gain or woodCfg.yield) .. (n.rich and n.group and ' 晶髓' or ' 活木'), (n.rich and 148 or 114) + (t - n.hitAt) * 80, amber, 22,n)
        end
    end
    for i, v in pairs(labels) do
        if i > index then v:set_visible(false) end
    end
end

function M.hide()
    for _,n in ipairs(M.nodes) do tags.close(n.tag);n.tag=nil end
    for _, v in pairs(labels) do v:set_visible(false) end
end

function M.stop(keepMovement,id)
    local slot=playerSlot(id)
    local hero,hand=slot.hero,slot.input.gather
    if hand and not hand.started and not keepMovement and live(hero) then
        wall.stop(hero)
        hero:stop()
    end
    slot.input.gather=nil
end

local function makeNode(pos,stock,expires,group)
    local rich=expires or group and group.index~=1 and group.name~="菌林"
    local u=y3.unit.create_unit(owner,rich and 520028 or 520027,pos,50)
    if not u then return end
    u:set_name_show_type('无')
    u:set_blood_bar_type('无')
    u:set_alert_range(0)
    for _,state in ipairs({'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','AI无视'}) do
        u:add_state(state)
    end
    -- Choose once in world space. Keep model lifetime and collision on the resource unit.
    local x,y=pos:get_x(),pos:get_y()
    local zone=1
    if x>1590+125*math.sin(y/540) then zone=3
    elseif y< -960+110*math.sin(x/410) and x> -1820+145*math.cos(y/600) then zone=2 end
    local skin=rich and 134293115+zone or (zone==1 and woodCfg.model or 134293117+zone)
    u:replace_model(skin)
    local scale=treeScale*(rich and 1.42 or 1)
    u:set_scale(scale)
    if u.handle then
        pcall(function()
            u.handle:api_hide_head_bar(true)
            u.handle:api_set_unit_is_mini_map_show(false)
        end)
    end
    local n={p=pos,u=u,skin=skin,left=stock,capacity=stock,group=group,rich=not not rich,expires=expires,scale=scale,total=0}
    wall.reserveResource(n)
    M.nodes[#M.nodes+1]=n
    return n
end

local function available(p)
    for _,slot in players.each() do
        if live(slot.hero) and dist(slot.hero:get_point(),p)<=B.sourceHalf then return false end
    end
    return wall.resourceSpace(p)
end
function M.richPoint(preferred)
    if preferred then
        if available(preferred) then return preferred end
        -- 提前赶到矿圈时优先就近避让，保持附近采集站可用。
        for _,d in ipairs({{150,0},{-150,0},{0,150},{0,-150}}) do
            local p=point(preferred:get_x()+d[1],preferred:get_y()+d[2])
            if available(p) then return p end
        end
    end
    for _,v in ipairs({{-1175,175},{-1075,-405},{-1725,225},{-1525,975},{-1875,-575}}) do
        local p=point(v[1],v[2])
        if available(p) then return p end
    end
end

function M.openMine(expires,preferred)
    local p=M.richPoint(preferred)
    if not p then return end
    local n=makeNode(p,48,expires)
    wall.sources(M.sources())
    return n
end

function M.closeMine(n)
    if not n or not n.rich then return end
    for _,slot in players.each() do
        if slot.input.gather and slot.input.gather.node==n then M.stop(false,slot.player_id) end
    end
    tags.close(n.tag);n.tag=nil
    wall.releaseResource(n)
    if n.u and n.u:is_exist() then n.u:remove() end
    for i,node in ipairs(M.nodes) do if node==n then table.remove(M.nodes,i);break end end
    for _,w in ipairs(wall.structures()) do if w.harvesting==n then w.harvesting=nil end end
    wall.sources(M.sources())
    for _,v in pairs(labels) do v:set_visible(false) end
end

function M.reset(p, h, say, world)
    for _,slot in players.each() do M.stop(false,slot.player_id) end
    local slot=players.bind(p)
    owner,slot.hero,slot.notify=p,h,say
    for _, n in ipairs(M.nodes) do
        wall.releaseResource(n)
        if n.u and n.u:is_exist() then n.u:remove() end
    end
    M.hide()
    M.nodes = {}
    if world then
        for _,v in ipairs(world.camp) do makeNode(point(v.x,v.y),woodCfg.stock) end
        for _,g in ipairs(world.groups) do
            for _,v in ipairs(g.resources) do
                v.node=assert(makeNode(point(v.x,v.y),g.index==1 and 60 or g.name=='菌林' and 18 or 36,nil,g))
            end
        end
        wall.sources(M.sources())
        return
    end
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

local function face(hero,p,n)
    if hero.set_facing and p.get_angle_with and dist(p, n.p) > 1 then
        hero:set_facing(p:get_angle_with(n.p), 0)
    end
end

function M.devour(p,t,radius)
    for _,n in ipairs(M.nodes) do
        if n.left>0 and dist(p,n.p)<=radius then
            n.left=n.left-1
            if n.left==0 then n.empty=t; n.u:replace_model(134293121) end
            n.devoured=t
            return true
        end
    end
end

local function collect(n,t,amount,w,player_id)
    player_id=w and w.player_id or player_id
    local count = math.min(n.left, amount)
    if count <= 0 then return end
    n.left = n.left - count
    if n.left == 0 then n.empty = t; n.u:replace_model(134293121) end
    local ore=n.rich and n.group
    local tech=require 'research'
    count=count*(ore and tech.yield() or n.rich and 2 or 1)
    n.total=n.total+count
    if ore then
        tech.collect(count)
        log.info(('[Crystal] %s +%d balance=%d'):format(w and 'AUTO' or 'HAND',count,tech.ore))
    else wall.addWood(count,n.rich and '原质富矿' or w and '自动采集' or '手采',player_id) end
    require('combat_sound').play(n.rich and 'ore' or 'wood',nil,t)
    n.hitAt, n.gain = t, count
    if not ore and log and log.info then
        log.info(('[Grove] %s +%d left=%d balance=%d'):format(w and 'AUTO' or 'HAND',count,n.left,wall.wood(player_id)))
    end
    return count
end

local function automate(w,t)
    local e=meme.enabled(w)
    if not e or not e.gatherRadius then
        w.harvestAt,w.harvesting=nil,nil
        return
    end
    local function nearest(skip)
        local picked,best=nil,e.gatherRadius^2
        for _,n in ipairs(M.nodes) do
            if n.left>0 and not (skip and skip[n]) then
                local d=(n.p:get_x()-w.x)^2+(n.p:get_y()-w.y)^2
                if d<=best then
                    if n.rich then return n end
                    best,picked=d,n
                elseif n.rich and d<=e.gatherRadius^2 then return n end
            end
        end
        return picked
    end
    local first=nearest()
    w.harvesting=first
    if not first then w.harvestAt=nil;return end
    w.harvestAt=w.harvestAt or t+e.gatherEvery
    if t+1e-6>=w.harvestAt then
        local gain,count=collect(first,t,1,w),1
        if e.loads>1 then
            local skip,fx={[first]=true},require 'tower_ring'
            for i=2,e.loads do
                local n=nearest(skip)
                if not n then break end
                if i==2 then fx.arc(point(w.x,w.y),first.p,t) end
                fx.arc(point(w.x,w.y),n.p,t)
                gain,count,skip[n]=gain+collect(n,t,1,w),count+1,true
            end
        end
        if count>1 then
            meme.flash(w,(count==2 and '双采 +' or '多点采集 +')..gain)
            log.info('[Grove] '..(count==2 and 'DOUBLE' or 'MULTI')..' +'..gain)
        else meme.flash(w,'自动采集 +'..gain) end
        -- 以原截止点续期，避免逐次积累轮询误差。跨过整轮则重置，不补发。
        local due=w.harvestAt+e.gatherEvery*(w.linked and .65 or 1)*((w.slowUntil or 0)>t and 1.6 or 1)
        w.harvestAt=due>t and due or t+e.gatherEvery
    end
end

function M.begin(n,t,onAccepted,id)
    local slot=playerSlot(id)
    local hero=slot.hero
    if not n or not live(hero) then return false end
    if n.left<=0 then
        if slot.notify then slot.notify(n.rich and '矿脉已采空' or '活木已采空 · 再生中') end
        return false
    end
    local hand=slot.input.gather
    if hand and hand.node==n then return true end
    local p=hero:get_point()
    local dest=wall.harvestPoint(p,n.p)
    if not dest then
        if slot.notify then slot.notify('无可达采集点') end
        return false
    end
    if onAccepted then onAccepted() end
    M.stop(false,id)
    wall.stop(hero)
    hero:stop()
    slot.input.gather={node=n,progress=n.rich and '前往富矿' or '前往活木',deadline=t+5,best=math.huge}
    if wall.canGather(p,n.p) then
        gather(slot,t)
    elseif not wall.move(hero,dest) then
        hero:move_to_pos(dest,0)
    end
    return true
end

gather=function(slot,t)
    local id,hero,hand=slot.player_id,slot.hero,slot.input.gather
    local n=hand.node
    if not live(hero) or n.left<=0 then M.stop(false,id);return end
    local p=hero:get_point()
    if not wall.canGather(p,n.p) then
        local d=dist(p,n.p)
        if d<hand.best-10 then hand.best,hand.deadline=d,t+4 end
        if t>hand.deadline or hand.started then
            if slot.notify then slot.notify('采集中断') end
            M.stop(false,id)
        end
        return
    end
    if not hand.started then
        wall.stop(hero)
        hero:stop()
        face(hero,p,n)
        hand.started,hand.lastWork,hand.work=t,t,0
    elseif hero:is_moving() then
        M.stop(false,id)
        return
    end
    local seconds=woodCfg.seconds
    local bag=meme.forPlayer(id)
    bag.hero.workAt=t
    local e=bag.effects(bag.hero)
    hand.work=hand.work+(t-hand.lastWork)*bag.rate()*(e.handRate or 1)
    hand.lastWork=t
    if hand.work+1e-6>=seconds then
        collect(n,t,woodCfg.yield*(e.handYield or 1),nil,id)
        hand.started,hand.work=t,0
        if n.left<=0 then M.stop(false,id);return end
    end
    local pct=math.min(99,math.floor(hand.work/seconds*100))
    hand.progress=('手采 %d%% · 剩 %d/%d'):format(pct,n.left,n.capacity)
end

function M.step(t,structures)
    for _, n in ipairs(M.nodes) do
        if not n.rich and n.left == 0 and n.empty and t + 1e-6 >= n.empty + woodCfg.regen then
            n.left, n.capacity, n.empty = woodCfg.stock, woodCfg.stock, nil
            n.u:replace_model(n.skin)
            if log and log.info then
                log.info('[AbyssV01Grove] REGEN stock=' .. n.left)
            end
        end
    end
    for _,slot in players.each() do if slot.input.gather then gather(slot,t) end end
    for _,w in ipairs(structures or {}) do automate(w,t) end
    for _,slot in players.each() do
        if slot.input.gather and slot.input.gather.node.left<=0 then M.stop(false,slot.player_id) end
    end
end

return M
