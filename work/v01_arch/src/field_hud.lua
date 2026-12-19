-- V0.1 通用 RTS 战斗界面骨架（融合版 A · 严格依据 outputs/美术/V0.1/界面还原清单-01/还原清单.md）
-- 设计基准画幅 1672×941，原点在左上，按 scale = min(W/1672, H/941) 等比缩放；宽屏让两侧露出更多战场。
-- 导出 layoutRects 供离线自检核验六大分区两两零重叠。
local catalog = require 'buildings'
local images = require 'ui_images'

local BASE_W, BASE_H = 1672, 941

local function computeRects(ww, wh)
    local W = (ww and ww > 0) and ww or BASE_W
    local H = (wh and wh > 0) and wh or BASE_H
    local s = math.min(W / BASE_W, H / BASE_H)
    return {
        scale = s,
        W = W,
        H = H,
        hero_card   = { x = 14 * s,                  y = 14 * s,                  w = 112 * s, h = 168 * s },
        tide_bar    = { x = (W - 520 * s) / 2,       y = 8 * s,                   w = 520 * s, h = 44 * s },
        sys_gear    = { x = W - (14 + 48) * s,       y = 10 * s,                  w = 48 * s,  h = 38 * s },
        debug_fold  = { x = W - (14 + 396) * s,      y = 56 * s,                  w = 396 * s, h = 38 * s },
        debug_open  = { x = W - (14 + 396) * s,      y = 56 * s,                  w = 396 * s, h = 456 * s },
        minimap     = { x = 14 * s,                  y = H - (14 + 196) * s,      w = 196 * s, h = 196 * s },
        hero_deck   = { x = (W - 800 * s) / 2,       y = H - 142 * s,             w = 800 * s, h = 142 * s },
        build_dock  = { x = W - (14 + 392) * s,      y = H - (14 + 232) * s,      w = 392 * s, h = 232 * s },
        result_card = { x = (W - 520 * s) / 2,       y = H * 0.34,                w = 520 * s, h = 168 * s },
    }
end

local function createHud(player, command)
    local function ui(path)
        return assert(y3.ui.get_ui(player, path), path)
    end
    y3.ui.set_prefab_ui_visible(player, true)
    ui('GameHUD'):set_visible(true)
    ui('GameHUD.main'):set_pos(921, -1200)
    for _, name in ipairs({ 'player_attr_list', 'hero_list', 'game_time', 'bag', 'store', 'tips_node', 'setting_btn' }) do
        ui('GameHUD.' .. name):set_visible(false)
    end
    for _, name in ipairs({ 'compact', 'stock', 'block' }) do
        ui('CommandHUD.' .. name):set_visible(false)
    end

    local root = ui('CommandHUD')
    local nodes, regions = {}, {}
    local activeCat = 'defense'
    local untilTime = -1
    local function consume()
        untilTime = y3.game.current_game_run_time() + .035
    end
    local function bind(n, key, allowed)
        n:set_intercepts_operations(true)
        if n.add_local_event then
            n:add_local_event('左键-按下', consume)
            n:add_local_event('右键-按下', consume)
        end
        if key then
            n:add_fast_event('左键-按下', function()
                consume()
                if not allowed or allowed() then command(key) end
            end)
        end
    end

    -- Y3 CommandHUD 纵向固定 1080，原点左下。所有控件统一通过 1672×941 基准坐标换算。
    local function makeNode(parent, kind, lx, ly, lw, lh, z)
        local n = parent:create_child(kind)
        n:set_anchor(0, 0)
        n:set_intercepts_operations(false)
        n:set_z_order(z or 20)
        n:set_visible(true)
        local box = { node = n, parent = parent, lx = lx, ly = ly, lw = lw, lh = lh }
        nodes[#nodes + 1] = box
        return box
    end
    local function makeImage(parent, imgId, lx, ly, lw, lh, z)
        local b = makeNode(parent, '图片', lx, ly, lw, lh, z)
        if imgId then b.node:set_image(imgId) end
        return b
    end
    local function makeLabel(parent, str, lx, ly, lw, lh, size, z)
        local b = makeNode(parent, '文本', lx, ly, lw, lh, z or 25)
        b.font = size
        local n = b.node
        n:set_text_alignment('中', '中')
        n:set_text_color(242, 246, 250, 255)
        n:set_text(str or '')
        return b
    end
    local function shadowText(parent, lx, ly, lw, lh, size, z)
        local back = makeLabel(parent, '', lx + 1, ly + 1, lw, lh, size, z or 25)
        back.node:set_text_color(0, 0, 0, 220)
        local front = makeLabel(parent, '', lx, ly, lw, lh, size, (z or 25) + 1)
        local prev
        return function(str)
            if prev ~= str then
                prev = str
                back.node:set_text(str)
                front.node:set_text(str)
            end
        end, front.node
    end
    local function registerRegion(key, node)
        regions[#regions + 1] = { key = key, node = node }
        return node
    end

    -- 1. 左下角：方案四轻框方形小地图（196×196），弃用 map_side.png
    local minimap = ui('GameHUD.mini_map')
    minimap:set_anchor(0, 0)
    minimap:set_ui_9_enable(false)
    minimap:set_image(images.map_border)
    minimap:set_intercepts_operations(true)
    if minimap.add_local_event then
        minimap:add_local_event('左键-按下', consume)
        minimap:add_local_event('右键-按下', consume)
    end
    ui('GameHUD.mini_map.pin_btn'):set_visible(false)
    ui('GameHUD.mini_map.notice_btn'):set_visible(false)
    local mmInner = ui('GameHUD.mini_map.mini_map_o')
    mmInner:set_anchor(0, 0)
    local mmCanvas = ui('GameHUD.mini_map.mini_map_o.mini_map_1')
    mmCanvas:set_anchor(0, 0)
    registerRegion('minimap', minimap)

    -- 2. 左上角：魔兽式主角竖卡（112×168）
    local heroCard = makeImage(root, images.panel, 0, 0, 112, 168, 20)
    bind(heroCard.node, 'F1')
    registerRegion('hero_card', heroCard.node)
    local hcPortrait = makeImage(heroCard.node, images.portrait, 10, 10, 92, 92, 21)
    local hcKey = makeLabel(heroCard.node, 'F1', 6, 4, 30, 20, 13, 22)
    hcKey.node:set_text_color(255, 224, 144, 255)
    local hcHpBg = makeImage(heroCard.node, images.health_frame, 10, 108, 92, 18, 21)
    local hcHpFill = makeImage(heroCard.node, images.health_fill, 12, 110, 88, 14, 22)
    hcHpFill.node:set_image_color(78, 201, 107, 255)
    local setHcHp = shadowText(heroCard.node, 10, 106, 92, 20, 12, 23)
    local hcMate = makeImage(heroCard.node, images.field, 10, 134, 92, 24, 21)
    hcMate.node:set_image_color(100, 115, 125, 110)
    local hcMateTxt = makeLabel(heroCard.node, '队友空位', 10, 134, 92, 24, 11, 22)
    hcMateTxt.node:set_text_color(154, 170, 181, 180)

    -- 3. 顶中：极简生态潮汐条（520×44）
    local tideBar = makeImage(root, images.top, 0, 0, 520, 44, 20)
    bind(tideBar.node)
    registerRegion('tide_bar', tideBar.node)
    makeImage(tideBar.node, images.sun, 14, 10, 24, 24, 21)
    local setTidePhase, tidePhaseTxt = shadowText(tideBar.node, 44, 6, 132, 32, 16, 22)
    local setTideClock, tideClockTxt = shadowText(tideBar.node, 178, 6, 86, 32, 17, 22)
    tideClockTxt:set_text_color(255, 224, 144, 255)
    local setTideWave, tideWaveTxt = shadowText(tideBar.node, 266, 6, 136, 32, 15, 22)
    tideWaveTxt:set_text_color(197, 225, 239, 255)
    local setTideDir, tideDirTxt = shadowText(tideBar.node, 404, 6, 104, 32, 14, 22)
    tideDirTxt:set_text_color(255, 156, 97, 255)

    -- 4. 右上正式系统区：仅留极简设置按钮 ⚙（48×38）
    local sysGear = makeImage(root, images.button, 0, 0, 48, 38, 25)
    bind(sysGear.node, 'F8')
    registerRegion('sys_gear', sysGear.node)
    makeImage(sysGear.node, images.gear, 12, 7, 24, 24, 26)

    -- 5. 中下：Dota 2 英雄底栏 03（800×142），点选非主角原位切换属性
    local heroDeck = makeImage(root, images.deck, 0, 0, 800, 142, 20)
    bind(heroDeck.node)
    registerRegion('hero_deck', heroDeck.node)
    local deckPortrait = makeImage(heroDeck.node, images.portrait, 35, 16, 140, 124, 21)
    local setDeckName = shadowText(heroDeck.node, 185, 16, 180, 24, 15, 22)
    makeImage(heroDeck.node, images.attack, 132, 20, 16, 16, 22)
    local setDeckAtk = shadowText(heroDeck.node, 370, 16, 100, 24, 14, 22)
    local deckHpBg = makeImage(heroDeck.node, images.health_frame, 185, 86, 360, 24, 21)
    local deckHpFill = makeImage(heroDeck.node, images.health_fill, 187, 88, 356, 20, 22)
    deckHpFill.node:set_image_color(78, 201, 107, 255)
    local setDeckHp = shadowText(heroDeck.node, 185, 86, 360, 24, 14, 23)
    local setDeckHint, deckHintTxt = shadowText(heroDeck.node, 185, 48, 360, 28, 14, 22)
    deckHintTxt:set_text_color(197, 225, 239, 255)
    -- 空技能格(4)与空物品格(6)一律留空弱化，无假图标/假冷却
    for i = 0, 3 do
        local s = makeImage(heroDeck.node, images.field, 185 + i * 50, 114, 44, 20, 21)
        s.node:set_image_color(100, 115, 125, 90)
    end
    for i = 0, 5 do
        local r, c = i // 3, i % 3
        local s = makeImage(heroDeck.node, images.field, 566 + c * 62, 46 + r * 42, 54, 34, 21)
        s.node:set_image_color(100, 115, 125, 90)
    end

    -- 6. 右下：方案二直建栏（392×232）= 双轨资源条 + 4 分类页签 + 4×2 直建格
    local buildDock = makeImage(root, images.panel, 0, 0, 392, 232, 22)
    bind(buildDock.node)
    registerRegion('build_dock', buildDock.node)
    -- 双轨资源条（零距离顶贴）
    local woodTrack = makeImage(buildDock.node, images.button, 10, 8, 182, 30, 23)
    local setWoodTrack, woodTrackTxt = shadowText(woodTrack.node, 0, 0, 182, 30, 15, 24)
    woodTrackTxt:set_text_color(255, 220, 142, 255)
    local energyTrack = makeImage(buildDock.node, images.field, 200, 8, 182, 30, 23)
    energyTrack.node:set_image_color(100, 115, 125, 120)
    local energyTxt = makeLabel(energyTrack.node, '能量 · 预留', 0, 0, 182, 30, 13, 24)
    energyTxt.node:set_text_color(154, 170, 181, 180)
    -- 横排 4 颗大分类页签（1 工事 / 2 补给 / 3 防卫 / 4 生态）
    local catButtons = {}
    for i, cat in ipairs(catalog.categories) do
        local bx = 10 + (i - 1) * 94
        local btn = makeImage(buildDock.node, images.button, bx, 46, 90, 38, 23)
        bind(btn.node, cat.key)
        local txt = makeLabel(btn.node, cat.num .. ' ' .. cat.label, 0, 0, 90, 38, 14, 24)
        catButtons[i] = { id = cat.id, enabled = cat.enabled, btn = btn.node, txt = txt.node }
    end
    -- 4×2 建筑直建格（V0.1 仅点亮 1 工事 → 藤木墙 [Q]）
    local wallSlot = makeImage(buildDock.node, images.button, 10, 94, 90, 62, 23)
    bind(wallSlot.node, 'Q')
    local wallTitle = makeLabel(wallSlot.node, '藤木墙', 0, 6, 90, 24, 14, 24)
    local setWallSub, wallSubTxt = shadowText(wallSlot.node, 0, 30, 90, 24, 12, 24)
    local emptySlots = {}
    for i = 2, 8 do
        local idx = i - 1
        local col, row = idx % 4, idx // 4
        local slot = makeImage(buildDock.node, images.field, 10 + col * 94, 94 + row * 68, 90, 62, 23)
        slot.node:set_image_color(100, 115, 125, 85)
        local stxt = makeLabel(slot.node, '预留', 0, 0, 90, 62, 12, 24)
        stxt.node:set_text_color(154, 170, 181, 140)
        emptySlots[#emptySlots + 1] = { btn = slot.node, txt = stxt.node }
    end
    local setDockTip, dockTipTxt = shadowText(buildDock.node, 10, 198, 372, 26, 12, 24)
    dockTipTxt:set_text_color(197, 225, 239, 255)

    -- 7. 居中：三波胜负结算条（520×168），仅 win/lose 显示
    local resultCard = makeImage(root, images.panel, 0, 0, 520, 168, 60)
    resultCard.node:set_visible(false)
    bind(resultCard.node)
    local setResultTitle, resultTitleTxt = shadowText(resultCard.node, 0, 22, 520, 44, 28, 61)
    local setResultMeta, resultMetaTxt = shadowText(resultCard.node, 0, 74, 520, 32, 16, 61)
    resultMetaTxt:set_text_color(220, 232, 245, 255)
    local setResultTip, resultTipTxt = shadowText(resultCard.node, 0, 116, 520, 30, 14, 61)
    resultTipTxt:set_text_color(255, 220, 142, 255)

    local lastW, lastH
    local function applyBox(node, rect, W, H)
        -- 屏幕像素 -> CommandHUD 逻辑坐标（纵向固定 1080，原点左下）
        local px2hud = 1080 / H
        local x = rect.x * px2hud
        local y = (H - rect.y - rect.h) * px2hud
        local w = rect.w * px2hud
        local h = rect.h * px2hud
        node:set_pos(x, y)
        node:set_ui_size(w, h)
    end
    local function applyChild(box, scaleToHud)
        local parentH = box.parent == root and 1080 or nil
        if not parentH then
            -- 子节点直接用局部基准坐标，父节点已按同一缩放放置
            box.node:set_ui_size(box.lw * scaleToHud, box.lh * scaleToHud)
            local ph = box._ph or 0
            box.node:set_pos(box.lx * scaleToHud, (ph - box.ly - box.lh) * scaleToHud)
        end
        if box.font then
            box.node:set_font_size(math.max(9, math.floor(box.font * scaleToHud + .5)))
        end
    end

    local childParents = {
        [heroCard.node] = 168,
        [tideBar.node] = 44,
        [sysGear.node] = 38,
        [heroDeck.node] = 142,
        [buildDock.node] = 232,
        [woodTrack.node] = 30,
        [energyTrack.node] = 30,
        [wallSlot.node] = 62,
        [resultCard.node] = 168,
    }
    for _, c in ipairs(catButtons) do childParents[c.btn] = 38 end
    for _, e in ipairs(emptySlots) do childParents[e.btn] = 62 end

    local function relayout(ww, wh)
        if not ww or not wh or ww <= 0 or wh <= 0 then return end
        if lastW == ww and lastH == wh then return end
        lastW, lastH = ww, wh
        local r = computeRects(ww, wh)
        local s2h = r.scale * (1080 / wh)
        applyBox(minimap, r.minimap, ww, wh)
        mmInner:set_pos(6 * s2h, 6 * s2h)
        mmInner:set_ui_size((196 - 12) * s2h, (196 - 12) * s2h)
        mmCanvas:set_pos(0, 0)
        mmCanvas:set_ui_size((196 - 12) * s2h, (196 - 12) * s2h)
        applyBox(heroCard.node, r.hero_card, ww, wh)
        applyBox(tideBar.node, r.tide_bar, ww, wh)
        applyBox(sysGear.node, r.sys_gear, ww, wh)
        applyBox(heroDeck.node, r.hero_deck, ww, wh)
        applyBox(buildDock.node, r.build_dock, ww, wh)
        applyBox(resultCard.node, r.result_card, ww, wh)
        for _, b in ipairs(nodes) do
            if b.parent ~= root then
                b._ph = childParents[b.parent] or 0
                applyChild(b, s2h)
            end
        end
    end

    local function isBlocked(mx, my)
        if y3.game.current_game_run_time() <= untilTime then return true end
        local ww, wh = y3.ui.get_window_width(), y3.ui.get_window_height()
        if not ww or not wh or ww <= 0 or wh <= 0 then return false end
        local px, py
        if mx and my then
            px, py = mx * ww, (1 - my) * wh
        else
            local ok, x = pcall(player.get_mouse_ui_x_percent, player)
            local ok2, y = pcall(player.get_mouse_ui_y_percent, player)
            if not (ok and ok2 and x and y) then return false end
            px, py = x * ww, (1 - y) * wh
        end
        local r = computeRects(ww, wh)
        local keys = { 'hero_card', 'tide_bar', 'sys_gear', 'minimap', 'hero_deck', 'build_dock' }
        for _, k in ipairs(keys) do
            local box = r[k]
            if px >= box.x and px <= box.x + box.w and py >= box.y and py <= box.y + box.h then
                return true
            end
        end
        if resultCard.node:is_visible() then
            local box = r.result_card
            if px >= box.x and px <= box.x + box.w and py >= box.y and py <= box.y + box.h then
                return true
            end
        end
        return false
    end

    local function setHealthBar(fillBox, ratio, ww, wh)
        ratio = math.max(0, math.min(1, ratio or 0))
        local r = computeRects(ww, wh)
        local s2h = r.scale * (1080 / (wh > 0 and wh or BASE_H))
        fillBox.node:set_ui_size(math.max(1, fillBox.lw * ratio * s2h), fillBox.lh * s2h)
    end

    local function render(stage, order, selected, heroHp, targetHp, aim, hunting, building, walls, statusText, wood, cores, kind, nearCore, heroUnit, targetUnit, info)
        local ww, wh = y3.ui.get_window_width(), y3.ui.get_window_height()
        relayout(ww, wh)
        info = info or {}
        local cat = info.category or activeCat
        activeCat = cat
        local heroMax = info.heroMax or 320
        local heroRatio = heroMax > 0 and (heroHp / heroMax) or 0
        setHcHp(('%d/%d'):format(heroHp or 0, heroMax))
        setHealthBar(hcHpFill, heroRatio, ww, wh)

        -- 顶中潮汐条（单时钟无冲突）
        local wave = info.wave or 1
        local totalWaves = info.totalWaves or 3
        local alive = info.alive or 0
        local eta = math.max(0, math.ceil(info.eta or 0))
        local phaseText
        if stage == 'prep' or stage == 'ready' then
            phaseText = '准备中'
        elseif stage == 'rest' then
            phaseText = '波间休整'
        elseif stage == 'fight' then
            phaseText = ('第 %d 波'):format(wave)
        elseif stage == 'win' then
            phaseText = '防线守住'
        elseif stage == 'lose' then
            phaseText = '防线失守'
        else
            phaseText = '准备中'
        end
        setTidePhase(phaseText)
        if stage == 'prep' or stage == 'rest' then
            setTideClock(('%ds'):format(eta))
        else
            local sec = math.max(0, math.floor(info.elapsed or 0))
            setTideClock(('%02d:%02d'):format(sec // 60, sec % 60))
        end
        setTideWave(('第 %d/%d 波 · 余敌 %d'):format(wave, totalWaves, alive))
        setTideDir(stage == 'fight' and '东侧来敌' or '东侧预警')

        -- 底部中央 Dota 2 英雄底栏 03：点选非主角原位切换属性
        if selected == 'enemy' and targetUnit and targetUnit:is_exist() and targetUnit:is_alive() then
            local tMax = info.targetMax or 162
            setDeckName(info.targetName or '巨蝎')
            setDeckAtk(('攻击 %d'):format(info.targetAtk or 18))
            setDeckHp(('%d/%d'):format(targetHp or 0, tMax))
            setHealthBar(deckHpFill, tMax > 0 and (targetHp / tMax) or 0, ww, wh)
            deckHpFill.node:set_image_color(230, 92, 82, 255)
            setDeckHint(statusText or '敌方单位 · 右键攻击')
        else
            setDeckName('建筑者')
            setDeckAtk(('攻击 %d'):format(info.heroAtk or 48))
            setDeckHp(('%d/%d'):format(heroHp or 0, heroMax))
            setHealthBar(deckHpFill, heroRatio, ww, wh)
            deckHpFill.node:set_image_color(78, 201, 107, 255)
            setDeckHint(statusText or (building == 'preview' and '左键落位 · T 转向 · Esc 取消' or building == 'work' and '施工中 · 右键撤单退木' or '右键活木采建材 · Q 建藤木墙'))
        end

        -- 右下直建栏
        setWoodTrack(('建材 %d'):format(wood or 0))
        for _, c in ipairs(catButtons) do
            if c.id == activeCat then
                c.btn:set_image(images.selected)
                c.txt:set_text_color(166, 255, 221, 255)
            elseif c.enabled then
                c.btn:set_image(images.button)
                c.txt:set_text_color(235, 242, 248, 255)
            else
                c.btn:set_image(images.field)
                c.txt:set_text_color(154, 170, 181, 160)
            end
        end
        local showWall = (activeCat == 'defense')
        wallSlot.node:set_visible(showWall)
        wallTitle.node:set_visible(showWall)
        if showWall then
            local canW = (wood or 0) >= catalog.wall.cost and (walls or 0) < catalog.wall.max
            wallSlot.node:set_image(building == 'preview' and images.selected or images.button)
            wallTitle.node:set_text_color(canW and 242 or 154, canW and 246 or 170, canW and 250 or 181, 255)
            setWallSub(('%d 木 [Q] %d/%d'):format(catalog.wall.cost, walls or 0, catalog.wall.max))
            wallSubTxt:set_text_color(canW and 255 or 230, canW and 220 or 92, canW and 142 or 82, 255)
        else
            setWallSub('')
        end
        setDockTip(activeCat == 'defense' and '1-4 切类 · Q 选墙 · 零建材可查看' or '该分类建筑 V0.2+ 开放')

        -- 居中胜负结算条
        local ended = (stage == 'win' or stage == 'lose')
        resultCard.node:set_visible(ended)
        if ended then
            setResultTitle(stage == 'win' and '防线守住' or '防线失守')
            resultTitleTxt:set_text_color(stage == 'win' and 166 or 230, stage == 'win' and 236 or 92, stage == 'win' and 128 or 82, 255)
            local sec = math.max(0, math.floor(info.elapsed or 0))
            setResultMeta(('波次 %d/%d · 用时 %02d:%02d'):format(wave, totalWaves, sec // 60, sec % 60))
            setResultTip('请通过右上调试台点击「重开本局」')
        end
    end

    return render, isBlocked, { rects = computeRects }
end

return setmetatable({ rects = computeRects }, {
    __call = function(_, ...) return createHud(...) end,
})
