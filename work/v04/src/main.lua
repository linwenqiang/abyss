require 'y3'
local pointer = require 'pointer'
local panel = require 'field_hud'
local catalog=require 'buildings'
y3.config.log.toGame = false
y3.config.log.level = 'info'
y3.config.sync.key = true
y3.config.sync.mouse = true

local hero, beast, player, enemy, hud
local tide=require 'tide'
local spacing=require 'spacing'
local arming
local meme=require 'meme'
local round, stage, order, selected = 0, 'boot', 'idle', 'hero'
local hunting, hits, counters, dest, allow_auto, aim, started
local book=require 'bestiary'
local battleMap=require 'battle_map'
local camera = require 'camera02'
local wall = require 'wall'
local grove = require 'grove'
local builderVisual = require 'builder_visual'
local combat = require 'combat_debug'
local tune = require 'tune'
local checklist = require 'checklist'

local function buildingSelected(kind) return kind=='base' end
local maxLife, power = 320, 48
local reportedStage
local hovered, category = nil, 'defense'
local nextHeal = 0
local exclusive = false
local building, notice = false, nil
local grid, bounds = false, false
local hudBlocked,updateTooltip,worldKey,worldSince,barrierTimer
local function onHud() return hudBlocked and hudBlocked() or false end
local function blocked() return camera.blocked() or onHud() end

local waveIndex = 1
local phaseEnd = 0
local spawnPaused = false
local manual, cleared = {}, false

local function trace(fmt, ...)
    log.info('[AbyssV012] ' .. string.format(fmt, ...))
end
local function now() return y3.game.current_game_run_time() end

local windowRequest, windowSerial = 'none', 0
local function dimensions()
    local w, h = y3.ui.get_window_width(), y3.ui.get_window_height()
    local function screen(fn)
        if not fn then return 0 end
        local ok, n = pcall(fn)
        return ok and type(n) == 'number' and n > 0 and n or 0
    end
    return w or 0, h or 0, screen(y3.ui.get_screen_width), screen(y3.ui.get_screen_height)
end
local function fitWindow(toggle)
    if not y3.sync.isSingleMode() then return end
    windowSerial = windowSerial + 1
    local id = windowSerial
    local mode = toggle and not exclusive and 'full_screen' or 'window_mode_full_screen'
    local ok = pcall(y3.ui.set_window_mode, player, mode)
    windowRequest = ok and mode or 'failed'
    if ok then exclusive = mode == 'full_screen' end
    trace('WINDOW request=%s accepted=%s', mode, tostring(ok))
    y3.timer.wait(.85, function()
        if id ~= windowSerial then return end
        local display=camera.snapshot().display
        if display and display~=1 then return end
        local w, h, sw, sh = dimensions()
        trace('VIEW width=%d height=%d screen=%dx%d requested=%s', w, h, sw, sh, windowRequest)
        if not toggle and not exclusive and sw > 0 and sh > 0 and math.abs(sw - w) <= 2
            and sh - h > 2 and sh - h <= sh * .12 then
            fitWindow(true)
        end
    end)
end

local function syncOptions()
    if stage ~= reportedStage then
        reportedStage = stage
        tune.stage(stage)
    end
end

local enemies, entries, pending = {}, {}, {}
local total, last, info = combat.count(1), {}, {}
local beginAt, arrival, noticeUntil, nextSample, nextOrder, received, between
local focus,events

local function feedbackContext(index)
    local w, h, sw, sh = dimensions()
    local ctx = ('round=%d stage=%s wave=%d t=%.2f view=%dx%d screen=%dx%d action=%s build=%s walls=%d wood=%d')
        :format(round, stage, waveIndex, now(), w, h, sw, sh, order, tostring(building), wall.count(), wall.wood())
    ctx = ctx .. (' alive=%d elapsed=%.2f hits=%d counters=%d heroHp=%g'):format(
        info.alive or 0, info.elapsed or 0, hits or 0, counters or 0,
        hero and hero:is_exist() and hero:is_alive() and hero:get_hp() or 0)
    return ctx
end

local function live(u) return u and u:is_exist() and u:is_alive() end
local function hp(u) return live(u) and math.max(0, math.ceil(u:get_hp())) or 0 end
local function xy(u)
    local p = u:get_point()
    return p:get_x(), p:get_y()
end
local function dist(a, b)
    return ((a:get_x() - b:get_x()) ^ 2 + (a:get_y() - b:get_y()) ^ 2) ^ .5
end
local function outline(u, on, r, g, b)
    if not live(u) then return end
    if on then u:set_outlined_color(r, g, b) end
    u:set_outline_visible(on)
end
local function say(s)
    notice, noticeUntil = s, now() + 1.65
end
local function aliveCount()
    local n = 0
    for _, u in ipairs(enemies) do if not manual[u] and live(u) then n = n + 1 end end
    return n
end
local function battling()
    if stage=='fight' then return true end
    if stage=='rest' or stage=='prep' then
        for u in pairs(manual) do if live(u) then return true end end
    end
    return false
end
local function find(u)
    if u then
        for _, v in ipairs(enemies) do if v:get_id() == u:get_id() then return v end end
    end
end
local function nearest()
    local best, r = nil, math.huge
    for _, u in ipairs(enemies) do
        if live(u) then
            local d = dist(hero:get_point(), u:get_point())
            if d < r then best, r = u, d end
        end
    end
    return best, r
end

local function paint()
    syncOptions()
    info.delay = combat.prep
    info.seconds = wall.seconds()
    info.category = category
    info.wave = waveIndex
    info.totalWaves = stage=='fight' and info.waveLimit or combat.total
    info.heroMax = live(hero) and math.ceil(hero:get_attr('最大生命')) or maxLife
    info.heroAtk = live(hero) and math.floor(hero:get_attr('物理攻击')) or power
    if buildingSelected(selected) and not wall.selection() then selected,arming='hero',nil end
    if not buildingSelected(selected) then wall.select(nil) end
    info.asset=wall.selection()
    local slot=info.asset or selected=='hero' and meme.hero
    info.slot=slot and meme.name(meme.slots(slot)[slot.activeSlot or 1].item) or '不可装入'
    info.boss,info.fraction=tide.status(now())
    info.event=events.snapshot(now())
    info.map=battleMap.scan(hero,wall.structures(),grove.nodes,entries,enemies,info.event,stage=='win' or stage=='lose')
    info.arming=arming and meme.name(arming)
    info.inventory=meme.status()
    if meme.reward and now()<meme.untilTime then info.inventory=info.inventory..'  '..meme.reward end
    info.targetMax = 162
    info.targetAtk = 18
    info.targetName = '深渊怪'
    info.spawnPaused = spawnPaused
    info.woodStock,info.woodCapacity = grove.stock()
    info.heroCard = {
        [3] = ('攻击 %d'):format(info.heroAtk),
        [4] = ('建材 %d'):format(wall.wood()),
        [6] = ('活木 %d/%d'):format(info.woodStock,info.woodCapacity),
        [7] = ('构筑 %d'):format(wall.count()),
    }
    local current = live(focus) and focus or live(beast) and beast or (live(hero) and nearest() or nil)
    info.enemy=selected=='enemy' and live(current) and tide.get(current) or nil
    if selected == 'enemy' and live(current) then
        info.targetMax=math.ceil(current:get_attr('最大生命'))
        info.targetAtk=math.floor(current:get_attr('物理攻击'))
        info.targetName=tide.get(current) and tide.get(current).name or (manual[current] and '手动深渊怪' or '深渊怪')
        info.card = {
            info.targetName, ('生命 %d/%d'):format(hp(current),info.targetMax), ('攻击 %d'):format(info.targetAtk), spacing.profile(current).ranged and '远程干扰' or '近战追击',
            '敌方单位', '右键攻击', '按 Esc 退回', 'F1 选回主角',
        }
    else
        info.card = info.heroCard
    end
    if not hud then return end
    if notice and now() >= noticeUntil then notice = nil end
    info.panel = camera.expanded()
    info.alive = aliveCount()
    local ok, e = pcall(hud, stage, order, selected, hp(hero), hp(current), aim, hunting, building, wall.count(),
        notice or (building and wall.status() or nil), wall.wood(), wall.count('core'), wall.kind(),
        false, hero, current, info)
    if not ok then trace('HUD_ERROR %s', tostring(e)); hud = nil end
end
local function outlines()
    for _, u in ipairs(enemies) do
        local locked = order == 'attack' and u == beast
        if (tide.get(u) or {}).hurtUntil and tide.get(u).hurtUntil>now() then outline(u,true,255,245,192)
        elseif hovered == u then outline(u, true, 255, 50, 27)
        elseif tide.get(u) and not locked and u~=focus then outline(u,true,table.unpack(tide.get(u).color))
        else outline(u, locked or (selected == 'enemy' and u == focus), 255, locked and 118 or 183, 42) end
    end
end
local function refresh()
    outlines()
    paint()
end
local function spawn(owner, key, x, y, yaw, size, health, atk, kind)
    local u = assert(y3.unit.create_unit(owner, key, y3.point.create(x, y), yaw))
    u:set_name_show_type('无')
    u:set_alert_range(0)
    u:set_scale(size)
    if key==520010 then u:set_blood_bar_type('无') end
    u:set_attr('生命恢复', 0)
    u:set_attr('最大生命', health)
    u:set_attr('物理攻击', atk)
    u:set_hp(health)
    if kind then tide.attach(u,kind,now()) end
    combat.attach(u,key==520010 and combat.hero or combat.monster)
    return u
end

local finalKill
local function clearEnemies(keepManual,limit,specific)
    -- 原地删，保留墙和塔持有的同一张敌人表。
    for i=#enemies,1,-1 do
        local u=enemies[i]
        if (not specific or u==specific) and (not keepManual or not manual[u] or not live(u)) then
            if limit and live(u) then
                if limit==0 then break end
                limit=limit-1
            end
            manual[u]=nil
            table.remove(enemies,i)
            wall.stop(u)
            tide.depart(u)
            wall.depart(u)
            if u:is_exist() and not (stage~='reset' and (tide.get(u) or {}).dying) then u:remove() end
        end
    end
    if focus and not live(focus) then focus,selected=nil,'hero' end
    if beast and not live(beast) then
        beast=nil
        if order=='attack' and live(hero) then wall.stop(hero);hero:stop();order='idle' end
    end
end

local function reset()
    finalKill,cleared=nil,false
    stage = 'reset'
    events.reset()
    hovered,worldKey,worldSince=nil,nil,nil
    if updateTooltip then updateTooltip(false) end
    if barrierTimer then barrierTimer:remove();barrierTimer=nil end
    pointer.hover(player, nil)
    wall.diagnostics(player,nil)
    focus = nil
    round = round + 1
    building, notice, beginAt, arrival, received = false, nil, nil, nil, nil
    pending = {}
    grove.stop()
    builderVisual.reset()
    wall.reset()
    arming=nil
    tide.reset()
    meme.reset()
    pointer.clear()
    if hero and hero:is_exist() then hero:remove() end
    clearEnemies()
    entries = {
        y3.point.create(940, 105),
        y3.point.create(940, 325),
        y3.point.create(940, -115),
        y3.point.create(940, 545),
        y3.point.create(940, -335),
    }
    waveIndex = combat.start
    total = combat.count(waveIndex)
    beast, hunting, hits, counters, dest, allow_auto, aim = nil, false, 0, 0, nil, 0, false
    nextOrder, nextSample, between = 0, 0, 0
    category = 'defense'
    local t = now()
    beginAt = t
    phaseEnd = t + combat.prep
    info = { start=combat.start, prep=combat.prep, total = total, alive = 0, elapsed = 0, eta = combat.prep, heal = 0, wave = waveIndex, totalWaves = combat.total }
    hero = spawn(player, 520010, -260, 105, 112, 1.28, maxLife, power)
    if hero.remove_ability_by_key then pcall(hero.remove_ability_by_key, hero, '命令', 520101) end
    wall.configure(enemies, entries, #entries, hero:get_point(), player, hero)
    builderVisual.attach(hero)
    grove.reset(player, hero, say)
    stage, order, selected = 'prep', 'idle', 'hero'
    camera.reset()
    refresh()
    trace('READY round=%d hero=%d hp=%d wood=%d wave=%d prep=%d', round, hero:get_id(), hp(hero), wall.wood(), waveIndex, combat.prep)
end

local spawnClearance=catalog.enemyClearance
local function freeSpawn(x,y,kind)
    local profile=kind or spacing.profiles[520020]
    local function free(a,b)
        local function near(u)
            if not live(u) then return false end
            local p=u:get_point()
            return (p:get_x()-a)^2+(p:get_y()-b)^2<spacing.gap(profile,spacing.profile(u))^2
        end
        if math.abs(a)>3500 or math.abs(b)>3500 then return false end
        if live(hero) and dist(hero:get_point(),y3.point.create(a,b))<profile.radius+20 then return false end
        for _,u in ipairs(enemies) do if near(u) then return false end end
        local p=y3.point.create(a,b)
        return wall.enemySpace(p,p,math.max(spawnClearance,profile.radius))
    end
    if free(x,y) then return x,y end
    for r=1,12 do
        for i=-r,r do
            for _,d in ipairs({-r,r}) do
                if free(x+d*175,y+i*175) then return x+d*175,y+i*175 end
                if free(x+i*175,y+d*175) then return x+i*175,y+d*175 end
            end
        end
    end
    return nil
end
local function spawnGroup(n,custom,forced,offset,origin)
    local lastUnit
    for i=1,n do
        local p=entries[(i-1)%#entries+1]
        local x,y=p:get_x()+math.floor((i-1)/#entries)*175,p:get_y()
        if origin then x,y=origin.x,origin.y
        elseif custom and combat.position=='指定坐标' then
            x=combat.x+((i-1)%5)*175*(combat.x>0 and -1 or 1)
            y=combat.y+math.floor((i-1)/5)*175*(combat.y>0 and -1 or 1)
        end
        local kind=type(forced)=='string' and tide.create(forced) or forced or not custom and tide.pick(waveIndex,i+(offset or 0)) or tide.manual()
        x,y=freeSpawn(x,y,kind)
        if not x then trace("SPAWN_BLOCKED index=%d",i);break end
        local yaw=y3.point.create(x,y):get_angle_with(hero:get_point())
        local u=spawn(enemy,520020,x,y,yaw,kind.size,kind.hp,kind.power,kind)
        enemies[#enemies+1]=u
        wall.arrive(u,now())
        lastUnit=u
        if custom then manual[u]=true end
        trace('RELEASE round=%d wave=%d index=%d monster=%d x=%.1f y=%.1f',round,waveIndex,i,u:get_id(),x,y)
    end
    return lastUnit
end
events=require('world_events').new{
    units=function() return enemies end,
    spawn=function(k,x,y)
        if not battling() then arrival=now() end
        return spawnGroup(1,true,k,nil,{x=x,y=y})
    end,
    retire=function(u) clearEnemies(false,nil,u) end,
}

-- 休整时 waveIndex 表示尚未生成的下一波，缩表后不得把它当作末行重复生成。
local function exhausted()
    return stage=='rest' and not combat.infinite and waveIndex>combat.total
end
local function release(t)
    if exhausted() then return end
    if stage=='prep' and not combat.infinite and waveIndex>combat.total then waveIndex=combat.total end
    arrival,nextHeal,finalKill=t,t+1,nil
    hunting = false
    info.waveLimit,info.waveRow=combat.total,math.min(waveIndex,combat.total)
    total = combat.count(waveIndex)
    cleared=true
    clearEnemies(true)
    cleared=false
    info.authority=nil
    spawnGroup(total,false)
    stage = 'fight'
    info.eta = 0
    info.wave = waveIndex
    info.total = total
    refresh()
end

local function settle(result)
    events.reset()
    for _,u in ipairs(enemies) do tide.depart(u) end
    arming=nil
    wall.wave(nil)
    stage, order, dest, aim = result, 'idle', nil, false
    selected, building, notice, hunting, pending = 'hero', false, nil, false, {}
    info.elapsed = beginAt and (now() - beginAt) or 0
    grove.stop()
    wall.cancel()
    wall.stop(hero)
    if live(hero) then hero:stop() end
    for _, u in ipairs(enemies) do
        wall.stop(u)
        if live(u) then u:stop() end
    end
    pointer.clear()
    trace('END round=%d result=%s wave=%d t=%.2f hero=%d alive=%d hits=%d counters=%d',
        round, stage, waveIndex, info.elapsed, hp(hero), aliveCount(), hits, counters)
    refresh()
end

local function finish()
    if stage == 'win' or stage == 'lose' or stage == 'reset' or stage == 'boot' then return end
    -- 同刻优先级：英雄阵亡优先判败
    if not live(hero) then
        settle('lose')
        return
    end
    if exhausted() then
        -- 复用末击的一帧缓冲，让同刻死亡依然优先判败。
        waveIndex,stage,info.waveLimit,info.eta=combat.total,'fight',combat.total,0
    end
    if stage=='fight' and info.authority and waveIndex>=combat.total and not combat.infinite and not cleared then
        if not finalKill then
            finalKill=now()
        elseif now()>finalKill and not wall.resolving() then
            cleared=true
            clearEnemies()
            cleared=false
            settle('win')
        end
        return
    end
    if stage ~= 'fight' or cleared or aliveCount() > 0 then
        if focus and not live(focus) then focus, selected = nil, 'hero' end
        if beast and not live(beast) then
            beast = nil
            if order == 'attack' then
                wall.stop(hero)
                hero:stop()
                order = 'idle'
            end
            refresh()
        end
        return
    end
    if waveIndex < combat.total or combat.infinite then
        finalKill=nil
        waveIndex = waveIndex + 1
        if not next(manual) then wall.wave(nil) end
        stage = 'rest'
        info.rest=combat.rest
        phaseEnd = now() + combat.rest
        info.eta = combat.rest
        info.wave = waveIndex
        say(('第 %d 波已清除 · %d 秒后第 %d 波'):format(waveIndex - 1, combat.rest, waveIndex))
        trace('REST round=%d nextWave=%d seconds=%d', round, waveIndex, combat.rest)
        refresh()
    elseif not finalKill then
        -- 最后一击先撤作业。同帧英雄死亡仍可判败，下一帧才宣告胜利。
        finalKill=now()
        wall.cancel()
        grove.stop()
    elseif now()>finalKill then
        settle('win')
    end
end

local function attack(u, reason)
    if (stage ~= 'fight' and stage ~= 'prep' and stage ~= 'rest') or building or not live(hero) or not live(u) then return end
    grove.stop()
    pointer.clear()
    local previous = order == 'attack' and beast
    if buildingSelected(selected) and reason~='auto' then selected='hero' end
    if not buildingSelected(selected) then focus = u end
    beast, order, aim, dest = u, 'attack', false, nil
    if previous and previous ~= u then
        wall.stop(hero)
        hero:stop()
        trace('SWITCH round=%d old=%d target=%d', round, previous:get_id(), u:get_id())
    end
    wall.attack(hero, u)
    trace('ATTACK round=%d target=%d reason=%s', round, u:get_id(), reason)
    refresh()
end

local function cancelBuild()
    if wall.quote() then
        wall.cancel()
        notice=nil
        refresh()
        return
    end
    local before = wall.wood()
    building, notice, order, aim = false, nil, 'idle', false
    wall.cancel()
    if wall.wood() > before then say(('已取消 · 退回 %d 建材'):format(wall.wood() - before)) end
    refresh()
end

local last_moving = 0
local function move(p)
    local function limit(n) return math.min(3500, math.max(-3500, n)) end
    local point = y3.point.create(limit(p:get_x()), limit(p:get_y()))
    if wall.action() then
        if not wall.canMove(hero,point) then say('落点受阻或无法到达'); refresh(); return end
        cancelBuild()
    end
    grove.stop()
    last_moving = now()
    order, aim, selected, dest = 'move', false, 'hero', point
    local routed, actual, why = wall.move(hero, dest)
    if why then order,dest='idle',nil; say(why); refresh(); return end
    if not routed then hero:move_to_pos(dest, 0)
    elseif actual then dest = actual end
    pointer.mark(dest, player)
    trace('MOVE round=%d x=%.1f y=%.1f', round, dest:get_x(), dest:get_y())
    refresh()
end

local function launch()
    if stage ~= 'prep' and stage ~= 'rest' then return end
    if not live(hero) then return end
    release(now())
end

local function preview(kind, yaw)
    local can, why = wall.canBuild(kind)
    if not can and why~='建材不足' then say(why); refresh(); return end
    grove.stop()
    aim = false
    if building == 'preview' and wall.kind() == kind then return end
    if building == 'preview' then wall.cancel() end
    if order == 'move' or order == 'attack' or order == 'gather' then
        wall.stop(hero)
        hero:stop()
        order, dest = 'idle', nil
    end
    syncOptions()
    local ok, reason = wall.begin(player, hero, kind, yaw)
    if ok then building, notice = 'preview', nil
    else building = false; say(reason or '不可建造') end
    trace('PREVIEW round=%d kind=%s ok=%s', round, kind, tostring(ok))
end

local function selecting() return stage == 'ready' or stage == 'prep' or stage == 'rest' end

local function command(k,index)
    pending = {}
    if k == 'INTERNAL_CAMERA' then camera.toggle('camera'); return end
    if k == 'INTERNAL_TOGGLE_GRID' then grid=not grid; return end
    if k == 'INTERNAL_TOGGLE_BOUNDS' then bounds=not bounds; return end
    if arming and k=='ESCAPE' then arming,notice=nil,nil;refresh();return end
    if k == 'F8' then
        if y3.sync.isSingleMode() then camera.toggle('tune');paint() end
        return
    end
    if k == 'F7' then return end -- 按制作人拍板，废弃调试台内 F7 验收勾选页
    if k == 'ESCAPE' then
        if camera.escape() then paint(); return end
        if wall.quote() or building then cancelBuild(); return end
        if aim then aim=false;refresh();return end
        if selected == 'enemy' or buildingSelected(selected) or focus then focus, selected = nil, 'hero'; refresh(); return end
        return
    end
    if camera.typing() and not k:match('^INTERNAL_') then return end
    if k=='BAG_PAGE' then arming=nil;meme.turnPage();paint();return end
    if k=='EARLY' or k=='SPACE' and selecting() then launch();return end
    local number=({KEY_5=1,KEY_6=2,KEY_7=3,KEY_8=4,KEY_9=5,KEY_0=6})[k]
    if selected=='enemy' and (k:match('^PICK_') or number or k=='V' or meme.badges[k]) then
        say('敌方模因只读 · 击杀掠夺');paint();return
    end
    if k=='Q' and not building and not wall.quote() then selected,focus='hero',nil;wall.select(nil) end
    local newBuild
    for _,a in ipairs(catalog.actions) do
        if k==a.key then
            k=catalog.actionKey(a,selected,building,wall.quote())
            if not k then return end
            newBuild=a.kind
            if newBuild then category=catalog[newBuild].category end
            break
        end
    end
    if number then
        local w=selected=='hero' and meme.hero or buildingSelected(selected) and wall.selection()
        if w and meme.slots(w)[number].open then
            w.activeSlot=number
            if arming then return command(arming,number) end
            say('当前槽位 '..number)
        else say('请先点轮盘解锁该槽') end
        refresh()
        return
    end
    arming=nil
    if k:match('^PICK_.$') and meme.badges[k:sub(-1)] then
        if not (selecting() or stage=='fight') or not live(hero) then return end
        if building or wall.quote() or aim then say('请先结束当前操作');paint();return end
        local key=k:sub(-1)
        if meme.bag[key]==0 then say(meme.name(key)..'不足');paint();return end
        arming,notice=key,nil
        refresh()
        return
    end
    if meme.badges[k] or k=='V' then
        if not (selecting() or stage=='fight') or not live(hero) then return end
        if building or wall.quote() or aim then say('请先结束当前操作');paint();return end
        local slot=selected=='hero' and meme.hero or buildingSelected(selected) and wall.selection()
        say(slot and meme.swap(slot,k,hero,index or slot.activeSlot or 1) or '请选建筑者或基础构筑')
        refresh()
        return
    end
    if k == 'INTERNAL_RESET' then reset(); return end
    if k == 'INTERNAL_NEXT_WAVE' then
        if selecting() then launch()
        elseif stage == 'fight' then
            cleared=true
            clearEnemies(true)
            cleared=false
            finish()
        end
        return
    end
    if k == 'INTERNAL_TOGGLE_SPAWN' then
        spawnPaused = not spawnPaused
        if not spawnPaused and (stage == 'prep' or stage == 'rest') then
            phaseEnd = now() + (info.eta or 0)
        end
        say(spawnPaused and '刷怪倒计时已暂停' or '刷怪倒计时已继续')
        trace('DEBUG spawnPaused=%s', tostring(spawnPaused))
        paint()
        return
    end
    if k == 'INTERNAL_ADD_WOOD' then
        wall.addWood(10,'调试')
        say('+10 建材')
        trace('DEBUG addWood=10 total=%d', wall.wood())
        paint()
        return
    end
    if k == 'INTERNAL_HEAL_HERO' then
        if live(hero) then
            hero:set_hp(hero:get_attr('最大生命'))
            say('主角已回满血')
            trace('DEBUG healHero hp=%d', hp(hero))
        end
        paint()
        return
    end
    if k == 'INTERNAL_TOGGLE_GOD' then
        combat.hero.god = not combat.hero.god
        say(combat.hero.god and '无敌已开启' or '无敌已关闭')
        trace('DEBUG godMode=%s', tostring(combat.hero.god))
        paint()
        return
    end
    if k == 'INTERNAL_CLEAR_ENEMIES' then
        events.clearRaid()
        cleared=stage=='fight'
        finalKill=nil
        clearEnemies()
        say('已清空当前怪物')
        trace('DEBUG clearEnemies wave=%d stage=%s', waveIndex, stage)
        refresh()
        return
    end
    if k == 'HERO' then focus = nil; selected = 'hero'; aim = false; refresh(); return end
    if k == 'F1' and live(hero) then
        selected,focus,aim='hero',nil,false
        camera.center()
        trace('CENTER round=%d',round)
        refresh()
        return
    end
    if (not selecting() and stage ~= 'fight') or not live(hero) then return end
    if k=='DEMOLISH' or k=='REPAIR' or k=='CONFIRM' or k=='CANCEL_ACTION' then
        local ok,why
        if k=='CANCEL_ACTION' then
            if wall.action() or wall.quote() then cancelBuild() end
            return
        elseif k=='DEMOLISH' or k=='REPAIR' then
            ok,why=wall.request(k=='REPAIR' and '维修' or '拆除',player,hero)
        else
            local q=wall.quote()
            if not q then return end
            ok,why=wall.confirm(q,function(_,msg)
                building=false
                say(msg)
                refresh()
            end)
            if ok then
                grove.stop(true) -- confirm 已下发新的施工路线
                pointer.clear()
                building,order,aim,dest='work','idle',false,nil
            end
        end
        notice=nil
        if not ok then say(why) end
        refresh()
        return
    end
    if k == 'KEY_1' then category = 'defense'; refresh(); return end
    if k == 'KEY_2' then category = 'supply'; refresh(); return end
    if k == 'KEY_3' then category = 'guard'; refresh(); return end
    if k == 'KEY_4' then category = 'eco'; refresh(); return end
    if wall.action() and newBuild then
        local can,why=wall.canBuild(newBuild)
        if not can and why~='建材不足' then say(why); refresh(); return end
    end
    if (wall.action() or wall.quote()) and (k=='B' or k=='S' or k=='M' or newBuild
        or (k=='SPACE' and stage=='fight' and aliveCount()>0)) then
        cancelBuild()
    end
    if building then
        if k == 'B' or k == 'S' then cancelBuild(); return end
        if newBuild and building ~= 'work' then
            preview(newBuild)
        elseif k == 'T' and building == 'preview' and wall.kind() == 'base' then
            local ok, reason = wall.rotate()
            if ok then notice = nil else say(reason or '构筑无法旋转') end
        end
        refresh()
        return
    end
    if k == 'B' then
        category = 'defense'
        aim, order, selected, dest, notice = false, 'idle', 'hero', nil, nil
        grove.stop()
        pointer.clear()
        wall.stop(hero)
        hero:stop()
        building = false
    elseif newBuild then
        preview(newBuild)
    elseif k == 'SPACE' then
        attack(live(focus) and focus or live(beast) and beast or nearest(), 'command')
    elseif k == 'M' then
        aim = not aim
    elseif k == 'S' then
        grove.stop()
        pointer.clear()
        wall.stop(hero)
        order, aim, dest, selected = 'stop', false, nil, 'hero'
        hero:stop()
    end
    refresh()
end

local function mine(d) return d.player and d.player:get_id() == 1 end
local function pick(d, p)
    local native = find(d.unit)
    if live(native) then return native, 'native' end
    if not p then return nil, 'ground' end
    local best, part, r = nil, 'ground', math.huge
    for _, u in ipairs(enemies) do
        local hit, zone = pointer.hit(u,p)
        if hit then
            local v = dist(u:get_point(), p)
            if v < r then best, part, r = u, zone, v end
        end
    end
    return best, part
end

local function hoverTick()
    local u,p,tip,key
    if (selecting() or stage=='fight') and live(hero) and not building and not wall.quote()
       and not aim and not camera.typing() and not blocked() then
        local ok, pt = pcall(player.get_mouse_pos, player)
        if ok and pt then
            if battling() then u=pick({},pt) end
            if u then p=pt end
            if not arming then tip,key=require('tooltip').world(pt,u,now(),info.event,entries,hero) end
        end
    end
    if key~=worldKey then worldKey,worldSince=key,now() end
    if hud and updateTooltip then updateTooltip(key and now()-worldSince>=.16 and tip or false) end
    if hovered ~= u or tide.visualDirty then
        hovered,tide.visualDirty = u,nil
        outlines()
    end
    pointer.hover(player, p)
    local cursor
    if (grid or bounds) and not blocked() then cursor=player:get_mouse_pos() end
    wall.diagnostics(player,cursor,grid,bounds,u,(tide.get(u) or book.kinds[book.default]).size)
end

local function click(button, d)
    if not mine(d) or d.blocked or not live(hero) then return end
    if camera.typing() then camera.escape() end
    if not selecting() and stage ~= 'fight' then return end
    local p = d.pointing_world_pos or d.fallback
    if arming and button=='RIGHT' then arming=nil;notice=nil;refresh();return end
    if button=='RIGHT' and aim then aim=false;refresh();return end
    if button=='RIGHT' and (wall.quote() or wall.action()) then cancelBuild(); return end
    if building and not wall.action() then
        if button == 'RIGHT' then
            local isWork = (building == 'work')
            local u, part
            if not isWork and not aim then u, part = pick(d, p) end
            cancelBuild()
            -- 未扣木预览中右键点怪直接退出预览并转攻；已扣木施工中第一次右键仅撤单退木。
            if not isWork and u then attack(u, part) end
            return
        end
        if aim and p and building ~= 'work' then move(p); return end
        if building ~= 'preview' then return end
        if not p then say('未取得落点，请再点地面'); paint(); return end
        local generation = round
        building, notice = 'work', nil
        if order == 'move' then order, dest = 'idle', nil end
        syncOptions()
        local before = wall.wood()
        local ok,reason,orderId,paid
        ok,reason,orderId = wall.place(p, function(done, why)
            if generation ~= round or building ~= 'work' then return end
            building = false
            if done then
                local part=wall.pick(p)
                if part then selected='base';wall.select(part) end
            end
            local msg = why or (done and '已完工' or '未完工')
            if not done and paid and paid>0 and wall.wood() == before then msg = msg .. ' · 已退木' end
            say(msg)
            trace('BUILD round=%d order=%s success=%s count=%d wood=%d reason=%s', round, tostring(orderId), tostring(done), wall.count(), wall.wood(), tostring(why))
            refresh()
        end)
        paid=before-wall.wood()
        trace('PLACE round=%d order=%s x=%.1f y=%.1f ok=%s why=%s', round, tostring(orderId), p:get_x(), p:get_y(), tostring(ok), tostring(reason))
        if not ok then building = 'preview'; say(reason or '换个位置再试')
        else trace('RESERVE round=%d order=%s cost=%d wood=%d', round, tostring(orderId), before - wall.wood(), wall.wood()) end
        refresh()
        return
    end
    local u, part = pick(d, p)
    if button == 'LEFT' and not aim then
        local onHero=d.unit==hero or p and dist(hero:get_point(),p)<=60
        local native=wall.resolve(d.unit)
        local target=not onHero and ((arming or not p) and native or wall.pick(p,arming))
        if arming and not target and not onHero and p and y3.sync.isSingleMode() then
            local x,y=y3.game.world_pos_to_camera_pos(p)
            local a,b=y3.game.world_pos_to_camera_pos(hero:get_point())
            local scale=y3.ui.get_window_height()/1080
            onHero=x and a and math.abs(x-a)<=34*scale and y-b>=10*scale and y-b<=76*scale
        end
        if not arming and u and (part=='native' or p and dist(u:get_point(),p)<=52) then target,onHero=nil,false end
        if target or onHero then u=nil end
        if arming then
            if not target and not onHero then say('请点基础构筑或建筑者');paint();return end
            local key=arming
            arming,focus,selected=nil,nil,target and target.kind or 'hero'
            wall.select(target)
            command(key)
            return
        end
        wall.select(target)
        selected = u and 'enemy' or target and target.kind or 'hero'
        focus = u
        refresh()
    elseif u and not aim then
        if wall.action() and live(u) then cancelBuild() end
        attack(u, part)
    elseif button == 'RIGHT' and not aim and p then
        local target=wall.at(p)
        if target and target.hp<target.maxHp then
            wall.select(target)
            selected,focus=target.kind,nil
            command('REPAIR')
            return
        end
        local tree = grove.pick(p)
        if tree then
            if grove.begin(tree, now(), wall.action() and cancelBuild or nil) then
                order, selected = 'gather', 'hero'
                refresh()
            end
            return
        end
        move(p)
    elseif p then
        move(p)
    end
end

local function queue(button, d, is_unit)
    if not mine(d) then return end
    local item = pending[button]
    if not item then
        item = { round = round }
        pending[button] = item
        -- Keep the two press notifications together until the gesture ends.
        -- A world press followed by release over F8 must never issue an order.
    end
    if button=='LEFT' and not item.blocked and not d.is_click_swallowed_by_ui and not camera.blocked() and hudBlocked then
        local _,socket=hudBlocked()
        if socket and not building and not wall.quote() and not aim and (selecting() or stage=='fight') and live(hero) then
            local target=selected=='hero' and meme.hero or buildingSelected(selected) and wall.selection()
            if target then
                if not meme.slots(target)[socket].open then
                    local result=wall.unlock(target,socket)
                    say(result)
                    if info.boss then meme.flash(target,result) end
                    if target.slots[socket].open then target.activeSlot=socket end
                    refresh()
                else
                    local active=(target.activeSlot or 1)==socket
                    target.activeSlot=socket
                    if arming or active and target.slots[socket].item then command(arming or 'V',socket)
                    else say('当前槽位 '..socket);refresh() end
                end
                pending.LEFT={blocked=true}
                return
            end
        end
    end
    item.player = d.player
    item.blocked = item.blocked or d.is_click_swallowed_by_ui or blocked()
    if is_unit then item.unit = d.unit else item.pointing_world_pos = d.pointing_world_pos end
    if not item.pointing_world_pos and not item.blocked then
        local valid, position = pcall(player.get_mouse_pos, player)
        if valid then item.fallback = position end
    end
end

local function pair(d)
    local src, dst = d.source_unit, d.target_unit or d.unit
    if not hero or not src or not dst or stage == 'reset' then return end
    if src:get_id() == hero:get_id() then return find(dst), true end
    if dst:get_id() == hero:get_id() then return find(src), false end
end
-- 原生普攻按碰撞圆边缘计距。运行时半径可能不同于模型躯干和分离半径。
local function inAttackRange(u,d)
    local reach=hero:get_attr('攻击范围')
    if d.is_normal_hit and d.ability==hero:get_common_attack() then
        reach=reach+(hero:get_collision_radius() or 0)+(u:get_collision_radius() or 0)
    end
    return dist(hero:get_point(),u:get_point())<=reach+.01
end
local function guardHit(_, d)
    local dst=d.target_unit or d.unit
    if wall.resolve(dst) then
        if not wall.authorizedHit(d.source_unit,dst) then d.damage_instance:set_damage(0) end
        return
    end
    local u, ours = pair(d)
    if not u then return end
    if not ours and (not d.is_normal_hit or not wall.consumeMelee(u,dst,d.ability) or combat.hero.god or not combat.canAttack()) then
        d.damage_instance:set_damage(0)
        return
    end
    if ours and (not combat.vulnerable() or not live(u) or not live(hero)
        or not inAttackRange(u,d)) then
        d.damage_instance:set_damage(0)
        return
    end
    if ours and order == 'attack' then
        local item = pending.RIGHT
        local switching = item and item.round == round and not item.blocked and not aim
            and pick(item, item.pointing_world_pos)
        if u ~= beast or (switching and switching ~= u) then
            d.damage_instance:set_damage(0)
            return
        end
    end
    if not battling() or not live(hero) or not live(u)
        or (ours and (building or order == 'stop' or order == 'move' or order == 'gather'))
        or (not ours and not wall.ready(u,now()))
        or not wall.lineClear(hero:get_point(), u:get_point()) then
        d.damage_instance:set_damage(0)
    elseif not ours and meme.effects(meme.hero).taken then
        d.damage_instance:set_damage(meme.reduce(d.damage_instance:get_damage()))
    end
end
local function on_hit(_, d)
    if not battling() or not d.damage or d.damage <= 0 then return end
    local u, ours = pair(d)
    if not u then return end
    meme.splash(u,enemies,hero,now())
    if ours then
        meme.hero.lastShot=now()
        wall.recordDamage(nil,u,now(),d.damage)
        trace('HERO_ATTACK attr=%s actual=%.1f',tostring(hero:get_attr('物理攻击')),d.damage)
        local kind=tide.get(u)
        local e=kind and meme.effects(kind)
        if e and e.reflect and wall.ready(u,now()) and not combat.hero.god and live(hero)
            and dist(hero:get_point(),u:get_point())<=e.reflectRadius then
            if hero:get_hp()<=e.reflect and hero.kill_by then hero:kill_by(u)
            else hero:set_hp(math.max(0,hero:get_hp()-e.reflect)) end
            meme.flash(meme.hero,'棘甲反伤 -'..e.reflect)
            trace('THORNS source=%d damage=%d',u:get_id(),e.reflect)
        end
        hits = hits + 1
    else
        wall.interrupt(hero)
        meme.hero.nextPulse=0
        meme.reflect(meme.hero,u,hero)
        counters = counters + 1
        info.first = info.first or now() - arrival
        received = u
        between = 0
    end
    paint()
end

local function tick()
    syncOptions()
    finish()
    local t = now()
    if live(hero) and stage~='win' and stage~='lose' then grove.step(t,wall.structures()) end
    grove.draw(t)
    if live(hero) then
        local working = (building == 'work' and wall.isWorking()) or grove.isHarvesting()
        local attacking = (order == 'attack' and live(beast))
        builderVisual.update(hero, working, attacking)
    end
    if (stage ~= 'fight' and not selecting()) or not live(hero) then paint(); return end
    info.elapsed = beginAt and t - beginAt or 0
    if not spawnPaused and (stage == 'prep' or stage == 'rest') then
        info.eta = math.max(0, phaseEnd - t)
        if info.eta <= 0 then release(t) end
    end
    if battling() then
        if t >= nextOrder then
            nextOrder = t + .15
            if t - arrival >= 1 then
                if not hunting then trace('HUNT round=%d count=%d', round, aliveCount()) end
                hunting = true
            end
            if not building and order == 'attack' and live(beast) then wall.attack(hero, beast) end
        end
    end
    if order == 'gather' and not grove.isGathering() then order = 'idle' end
    if order == 'move' and (hero:is_moving() or wall.busy(hero)) then last_moving = t end
    if order == 'move' and dest and (dist(hero:get_point(), dest) < 42 or t - last_moving > .65) then
        order, dest, allow_auto = 'idle', nil, t + .8
    end
    if battling() and not building and order == 'idle' and counters > 0 and t >= allow_auto then
        local u, r = nearest()
        if live(received) and dist(hero:get_point(), received:get_point()) < 320 then u, r = received, 0 end
        if u and r < 320 then attack(u, 'auto') end
    end
    paint()
end

local function start()
    if started then return end
    started = true
    player, enemy = y3.player(1), y3.player(31)
    tune.init()
    require 'release_notes'
    require 'build_debug'.init()
    combat.init{
        restart=reset,now=function() launch() end,
        event=function(id) events.trigger(id,now());paint() end,
        waiting=function() return selecting() and not exhausted(),'准备或休整时可用' end,
        fighting=function() return stage=='fight' and not finalKill,'当前无进行中的波次' end,
        active=function() return (selecting() or stage=='fight') and live(hero),'请先重开本局' end,
        finish=function() command('INTERNAL_NEXT_WAVE') end,
        boss=function()
            combat.total,combat.index,combat.infinite=4,4,false
            waveIndex=4
            release(now())
        end,
        carrier=function() return selected=='hero' and meme.hero or buildingSelected(selected) and wall.selection() end,
        jump=function() waveIndex=combat.index;release(now()) end,
        paused=function() return spawnPaused end,
        pause=function(v)
            if spawnPaused~=v then
                spawnPaused=v
                if not v and selecting() then phaseEnd=now()+(info.eta or 0) end
            end
        end,
        phase=function()
            return stage,cleared or finalKill~=nil,info,aliveCount()
        end,
        syncWave=function(id)
            local all=id=='table'
            if selecting() then
                if stage=='prep' then
                    waveIndex,info.start,info.prep=combat.start,combat.start,combat.prep
                else
                    info.rest=combat.rest
                end
                info.wave,info.total=waveIndex,combat.count(waveIndex)
                if all or id==stage then
                    info.eta=combat[stage]
                    phaseEnd=now()+info.eta
                end
            elseif stage=='fight' and not cleared and not finalKill then
                info.waveLimit=combat.total
                if not combat.infinite then waveIndex=math.min(waveIndex,combat.total) end
                info.wave,info.waveRow=waveIndex,math.min(waveIndex,combat.total)
                if all or (id=='first' and info.waveRow==1) or
                    (id=='count' and combat.index==info.waveRow) then
                    local n=combat.count(info.waveRow)
                    local delta=n-aliveCount()
                    if delta>0 then spawnGroup(delta,false,nil,aliveCount())
                    elseif delta<0 then clearEnemies(true,-delta) end
                    total,info.total=n,n
                end
            end
            refresh()
        end,
        status=function() return ('第 %d 波 · 余 %d 只'):format(waveIndex,aliveCount()) end,
        clear=function() command('INTERNAL_CLEAR_ENEMIES') end,
        elite=function(k)
            if not battling() then arrival=now() end
            spawnGroup(1,true,tide.elite(k))
        end,
        spawn=function()
            if not battling() then arrival=now() end
            spawnGroup(combat.amount,true)
        end,
        heroes=function() return live(hero) and {hero} or {} end,
        monsters=function()
            local units={}
            for _,u in ipairs(enemies) do if live(u) then units[#units+1]=u end end
            return units
        end,
        hp=function() return hp(hero) end,
    }
    tune.bind(function() command('INTERNAL_NEXT_WAVE') end, function() end, function() return combat.count(waveIndex) end)
    fitWindow(false)
    y3.game.set_globale_view(true)
    y3.game.toggle_day_night_time(false)
    player:set_mouse_click_selection(false)
    player:set_mouse_drag_selection(false)
    player:set_mouse_wheel(false)
    y3.camera.get_by_res_id(9999):apply(player, 0)
    camera.init(player, function() return hero end, onHud, function() command('INTERNAL_RESET') end, function() fitWindow(true) end)
    GameAPI.set_global_visibility_of_billboard(true)
    GameAPI.open_background_music(player.handle, false)
    GameAPI.open_battle_music(player.handle, false)
    local ok, result, guard, hover = xpcall(function()
        return panel(player, function(k)
            if camera.typing() then camera.escape() end
            command(k)
            local barrier = { blocked = true }
            pending.LEFT = barrier
            if barrierTimer then barrierTimer:remove() end
            barrierTimer=y3.timer.wait(.01, function()
                barrierTimer=nil
                if pending.LEFT == barrier then pending.LEFT = nil end
            end)
        end)
    end, debug.traceback)
    if ok then hud, hudBlocked, updateTooltip = result, guard, hover else trace('HUD_ERROR %s', tostring(result)) end
    local ready, err = pcall(checklist.init, player, feedbackContext)
    if not ready then trace('LIST_ERROR %s', tostring(err)) end
    -- 导出调试台内部控制入口（供试玩调试台按钮与离线 L2 用例调用）
    _G.AbyssV01Debug = {
        command = command,
        state = function()
            return {
                stage = stage, wave = waveIndex, totalWaves = combat.total, authority=info.authority,event=events.snapshot(now()),map=info.map,
                alive = aliveCount(), wood = wall.wood(), structures = wall.count(),
                selected=selected,category=category,
                power=info.heroAtk,grid=grid, bounds=bounds, eta=info.eta, spawnPaused = spawnPaused, godMode = combat.hero.god or false, heroHp = hp(hero),
            }
        end,
    }
    for _, b in ipairs({ 'LEFT', 'RIGHT' }) do
        y3.game:event('鼠标-按下', b, function(_, d) queue(b, d, false) end)
        y3.game:event('鼠标-按下单位', b, function(_, d) queue(b, d, true) end)
        y3.game:event('鼠标-抬起', b, function(_,d)
            if not mine(d) then return end
            local item=pending[b]
            pending[b]=nil
            if item and item.round==round and not d.is_click_swallowed_by_ui and not blocked() then
                click(b,item)
            end
        end)
    end
    local keys={ 'SPACE', 'V', 'KEY_6', 'KEY_7', 'KEY_8', 'KEY_9', 'KEY_0', 'M', 'S', 'B', 'T', 'F7', 'F8', 'ESCAPE', 'KEY_1', 'KEY_2', 'KEY_3', 'KEY_4', 'KEY_5',
        'NUM_1', 'NUM_2', 'NUM_3', 'NUM_4', 'NUM_5' }
    for _,a in ipairs(catalog.actions) do keys[#keys+1]=a.key end
    for _,k in ipairs(meme.keys) do keys[#keys+1]=k end
    for _,k in ipairs(keys) do
        y3.game:event('键盘-按下', k, function(_, d) if mine(d) then command(k) end end)
    end
    y3.game:event('键盘-按下', 'F1', function(_, d)
        if mine(d) and not camera.typing() and camera.down() then command('F1') end
    end)
    y3.game:event('键盘-抬起', 'F1', function(_, d)
        if mine(d) then camera.up() end
    end)
    y3.game:event('施法-出手',function(_,d)
        if battling() and d.ability_target_unit==hero and find(d.unit) then
            wall.launchMelee(d.unit,hero,d.ability)
        end
    end)
    y3.game:event('单位-受到伤害前',function(_,d)
        if battling() and d.is_normal_hit and (d.target_unit or d.unit)==hero and find(d.source_unit) then
            wall.launchMelee(d.source_unit,hero,d.ability,true)
        end
    end)
    y3.game:event('单位-受到伤害时', guardHit)
    y3.game:event('单位-受到伤害后', on_hit)
    y3.game:event('单位-死亡', function(_,d)
        local dead=d and find(d.unit)
        if dead and (manual[dead] or stage=='fight' and not cleared) then
            local kind=tide.get(dead)
            if tide.boss and dead==tide.boss.unit and #tide.bosses==1 then info.authority=true end
            tide.die(dead,now())
            meme.drop(kind)
        end
        if not wall.resolving() then finish() end
    end)
    reset()
    y3.timer.loop(.05,function()
        tide.reap(now())
        if live(hero) and (selecting() or stage=='fight') then
            events.step(now(),stage,waveIndex,now()-beginAt,spawnPaused)
        end
        local ground=require 'tower_ring'
        ground.event(events.snapshot(now()))
        ground.zones(entries,grove.nodes,stage=='win' or stage=='lose')
        if stage=='fight' and live(hero) and tide.boss and combat.canAttack() then
            tide.tick(now(),wall.front,function(n,k)
                spawnGroup(n,false,k)
                trace('RALLY count=%d',n)
            end,wall.smash)
        end
        wall.defend(now(),battling(),nil,stage=='win' or stage=='lose')
        if stage=='fight' and (info.authority or aliveCount()==0) then finish() end
    end,'Tower defense')
    y3.timer.loop(.09, tick, 'Abyss V01 training')
    y3.timer.loop(.033, hoverTick, 'Abyss V01 target')
end

trace('BOOT')
y3.game:event('游戏-初始化', function() y3.timer.wait(.55, start) end)
y3.timer.wait(1.2, start)
