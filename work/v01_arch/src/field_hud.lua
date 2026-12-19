-- V0.1 融合版 A 战斗界面：沿用 sboxC3 实机验证稳态的 place/widget/layout 坐标引擎
-- （图稿 1672×941，Y3 坐标原点左下，纵向固定 1080，宽屏将两翼推向边缘）。
-- 精确对齐 7 处定版分区：
-- 1. 左上主角竖卡（112×168，F1 角标 + 肖像 + 绿血条 + 空队友扩展位）
-- 2. 顶中极简生态潮汐条（520×44，单时钟 + 波次 + 东侧来敌方向，无多余头像）
-- 3. 左下方案四轻框方形小地图（196×196，距左/底 14，无 map_side）
-- 4. 中下原汁原味 Dota 2 底栏 03（800×142，点选敌人原位切换零叠罗汉，空技能/物品格弱化）
-- 5. 右下方案二直建栏（392×232：双轨资源条 + 4 分类页签 + 4×2 格，仅点亮 1 工事→藤木墙 [Q]）
-- 6. 右上正式设置 ⚙ + 折叠细条（F8 调试 + 物理拉开间距的 立即来敌 / 重开本局，无 F7/R 提示）
-- 7. 居中三波胜负结算条（520×168，防线守住/失守 + 波次用时 + 引导调试台重开）
local catalog = require 'buildings'
local images = require 'ui_images'
local wall = require 'wall'

local function number(v)
    if type(v) == 'number' then return v end
    if v and y3.helper and y3.helper.tonumber then
        local ok, n = pcall(y3.helper.tonumber, v)
        if ok and type(n) == 'number' then return n end
    end
end

return function(player, command)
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
    local width, height, scale, windowW, windowH
    local hpFraction, heroCardHpFraction = 1, 1
    local mode, currentStage, activeCat = nil, nil, 'defense'
    local untilTime = -1

    local function consume()
        untilTime = y3.game.current_game_run_time() + .035
    end
    local function bind(n, key, allowed, down)
        n:set_intercepts_operations(true)
        if n.add_local_event then
            n:add_local_event('左键-按下', function() consume(); if down then down() end end)
            n:add_local_event('右键-按下', consume)
        end
        if key then
            n:add_fast_event('左键-按下', function()
                consume()
                if not allowed or allowed() then command(type(key) == 'function' and key() or key) end
            end)
        end
    end
    local function place(n, x, y, w, h, align, top)
        n:set_anchor(0, 0)
        n:set_visible(true)
        local box = { node = n, x = x, y = y, w = w, h = h, align = align, top = top }
        nodes[#nodes + 1] = box
        return box
    end
    local function widget(parent, kind, x, y, w, h, z, align, top)
        local n = parent:create_child(kind)
        n:set_intercepts_operations(false)
        n:set_z_order(z or 50)
        return place(n, x, y, w, h, align, top)
    end
    local function image(parent, id, x, y, w, h, z, align, top)
        local b = widget(parent, '图片', x, y, w, h, z, align, top)
        if id then b.node:set_image(id) end
        return b
    end
    local function panel(b, visible)
        regions[#regions + 1] = b
        b.active = visible
        return b.node
    end
    local function label(parent, text, x, y, w, h, size, z)
        local b = widget(parent, '文本', x, y, w, h, z or 5)
        b.font = size
        local n = b.node
        n:set_text_alignment('中', '中')
        n:set_text_color(242, 246, 250, 255)
        n:set_text(text)
        return n
    end
    local function shadow(parent, x, y, w, h, size)
        local back = label(parent, '', x + 1, y - 1, w, h, size, 5)
        back:set_text_color(0, 0, 0, 240)
        local front = label(parent, '', x, y, w, h, size, 6)
        local old
        return function(str)
            str = tostring(str or '')
            if old ~= str then
                old = str
                back:set_text(str)
                front:set_text(str)
            end
        end, front
    end

    -- 1. 左下角：方案四轻框方形小地图（196×196，距左/底 14，无 map_side）
    local map = panel(place(ui('GameHUD.mini_map'), 14, 14, 196, 196))
    map:set_ui_9_enable(false)
    map:set_image(images.map_border)
    ui('GameHUD.mini_map.pin_btn'):set_visible(false)
    ui('GameHUD.mini_map.notice_btn'):set_visible(false)
    place(ui('GameHUD.mini_map.mini_map_o'), 6, 6, 184, 184)
    place(ui('GameHUD.mini_map.mini_map_o.mini_map_1'), 0, 0, 184, 184)

    -- 2. 左上角：魔兽式主角竖卡（112×168，距左/顶 14，切目标时主角血条常驻）
    local heroCard = panel(image(root, images.button, 14, 14, 112, 168, 52, nil, true))
    bind(heroCard, 'F1')
    local hcPortrait = image(heroCard, images.portrait, 10, 68, 92, 90, 2).node
    local hcKey = label(heroCard, 'F1', 8, 138, 28, 20, 13, 4)
    hcKey:set_text_color(255, 224, 144, 255)
    image(heroCard, images.health_frame, 10, 42, 92, 18, 2)
    local hcFill = image(heroCard, images.health_fill, 12, 44, 88, 14, 3).node
    hcFill:set_image_color(78, 201, 107, 255)
    local setHcHp = shadow(heroCard, 8, 41, 96, 20, 12)
    local hcMate = image(heroCard, images.field, 10, 10, 92, 24, 2).node
    hcMate:set_image_color(100, 115, 125, 90)
    local hcMateTxt = label(heroCard, '队友空位', 10, 10, 92, 24, 11, 4)
    hcMateTxt:set_text_color(154, 170, 181, 165)

    -- 3. 顶中：极简生态潮汐条（520×44，单时钟 + 波次 + 东侧方向，无多余头像）
    local top = panel(image(root, images.top, -260, 8, 520, 44, 52, 'center', true))
    bind(top)
    image(top, images.sun, 14, 10, 24, 24, 2)
    local setTidePhase = shadow(top, 44, 6, 116, 32, 16)
    local setTideClock, tideClockLbl = shadow(top, 164, 6, 86, 32, 17)
    tideClockLbl:set_text_color(255, 224, 144, 255)
    local setTideWave, tideWaveLbl = shadow(top, 254, 6, 150, 32, 15)
    tideWaveLbl:set_text_color(197, 225, 239, 255)
    local setTideDir, tideDirLbl = shadow(top, 408, 6, 100, 32, 14)
    tideDirLbl:set_text_color(255, 156, 97, 255)

    -- 4. 右上角：正式系统设置 ⚙ + 折叠细条（F8 调试 + 物理拉开间距的 立即来敌 / 重开本局）
    local gearBtn = panel(image(root, images.button, 14, 10, 44, 38, 76, 'right', true))
    bind(gearBtn, 'F8')
    image(gearBtn, images.gear, 10, 7, 24, 24, 2)

    local foldBar = panel(image(root, images.header, 14, 54, 340, 38, 76, 'right', true))
    bind(foldBar)
    local function foldBtn(x, key, title, w)
        local btn = image(foldBar, images.button, x, 4, w, 30, 3).node
        bind(btn, key)
        local lbl = label(btn, title, 0, 0, w, 30, 14, 4)
        return btn, lbl
    end
    foldBtn(6, 'F8', 'F8 调试', 94)
    foldBtn(134, 'INTERNAL_NEXT_WAVE', '立即来敌', 96)
    foldBtn(238, 'INTERNAL_RESET', '重开本局', 96)

    -- 中部轻量操作提示（仅文字，无多余面板）
    local prompts = widget(root, '空节点', -300, 56, 600, 56, 55, 'center', true).node
    local setOrder = shadow(prompts, 0, 28, 600, 26, 18)
    local setNotice, noticeLabel = shadow(prompts, 0, 0, 600, 26, 17)
    noticeLabel:set_text_color(150, 240, 228, 255)

    -- 5. 中下：原汁原味 Dota 2 英雄底栏 03（800×142，点选非主角原位切换，零叠罗汉）
    local deck = panel(image(root, images.deck, -400, 0, 800, 142, 52, 'center'))
    bind(deck)
    local function clip(id, x, y, w, h)
        local ok, n = pcall(y3.ui.get_ui, player, 'CommandHUD.' .. id)
        if not ok or not n then return end
        place(n, x - 400, y, w, h, 'center')
        n:set_z_order(53)
        n:set_intercepts_operations(false)
        return n
    end
    local face = clip('portrait_clip', 35, 2, 140, 124)
    local portrait = face and image(face, images.portrait, 0, -8, 140, 140, 1).node
        or image(deck, images.portrait, 35, 2, 140, 124, 1).node
    bind(portrait, 'HERO')
    local setName, nameLbl = shadow(deck, 35, 122, 140, 22, 15)
    nameLbl:set_text_color(182, 229, 254, 255)

    -- 首行攻击图标与实值 + 中部状态提示
    image(deck, images.attack, 188, 96, 16, 16, 3)
    local setAtk, atkLbl = shadow(deck, 208, 92, 112, 24, 15)
    atkLbl:set_text_color(242, 246, 250, 255)
    local setDeckHint, deckHintLbl = shadow(deck, 326, 92, 220, 24, 13)
    deckHintLbl:set_text_color(197, 225, 239, 255)

    -- 生命条（沿用 03 实机已验证的 health_frame + hp_clip）
    image(deck, images.health_frame, 185, 32, 360, 24, 2)
    local bar = clip('hp_clip', 187, 34, 356, 20)
    local fill = image(bar or deck, images.health_fill, bar and 0 or 187, bar and 0 or 34, 356, 20, 3).node
    fill:set_image_color(78, 201, 107, 255)
    local meter = widget(root, '空节点', -215, 32, 360, 24, 54, 'center').node
    local setHealth = shadow(meter, 0, 0, 360, 24, 15)

    -- 空技能格(4)与空物品格(6)一律留空弱化，无假图标/假冷却
    for i = 0, 3 do
        local slot = image(deck, images.field, 185 + i * 52, 6, 46, 20, 2).node
        slot:set_image_color(100, 115, 125, 80)
    end
    for i = 0, 5 do
        local col, row = i % 3, i // 3
        local slot = image(deck, images.field, 566 + col * 62, 16 + row * 48, 54, 38, 2).node
        slot:set_image_color(100, 115, 125, 80)
    end

    local function updateBars()
        local target = bar or fill
        target:set_visible(hpFraction > 0)
        if hpFraction > 0 then target:set_ui_size(356 * scale * hpFraction, 20 * scale) end
        hcFill:set_visible(heroCardHpFraction > 0)
        if heroCardHpFraction > 0 then hcFill:set_ui_size(88 * scale * heroCardHpFraction, 14 * scale) end
    end

    -- 6. 右下角：方案二直建栏（392×232）= 双轨资源条 + 4 分类页签 + 4×2 直建格
    local dock = panel(image(root, images.button, 14, 14, 392, 232, 56, 'right'))
    bind(dock)
    -- 顶部双轨资源条（建材点亮，能量弱化）
    local woodTrack = image(dock, images.button, 10, 192, 182, 30, 2).node
    local setWood, woodLbl = shadow(woodTrack, 0, 0, 182, 30, 15)
    woodLbl:set_text_color(255, 220, 142, 255)
    local energyTrack = image(dock, images.field, 200, 192, 182, 30, 2).node
    energyTrack:set_image_color(100, 115, 125, 110)
    local energyTxt = label(energyTrack, '能量 · 预留', 0, 0, 182, 30, 13, 3)
    energyTxt:set_text_color(154, 170, 181, 175)

    -- 横排 4 颗大分类页签（1 工事 / 2 补给 / 3 防卫 / 4 生态）
    local catBtns = {}
    for i, cat in ipairs(catalog.categories) do
        local bx = 10 + (i - 1) * 94
        local btn = image(dock, images.button, bx, 148, 90, 36, 2).node
        bind(btn, cat.key)
        local txt = label(btn, cat.num .. ' ' .. cat.label, 0, 0, 90, 36, 14, 3)
        catBtns[i] = { id = cat.id, enabled = cat.enabled, btn = btn, txt = txt }
    end

    -- 4×2 建筑直建格（V0.1 仅点亮 1 工事 → 藤木墙 [Q]）
    local wallBtn = image(dock, images.button, 10, 80, 90, 60, 2).node
    bind(wallBtn, 'Q')
    local wallTitle = label(wallBtn, '藤木墙', 0, 30, 90, 24, 14, 3)
    local setWallSub, wallSubLbl = shadow(wallBtn, 0, 6, 90, 22, 12)
    local emptyGrid = {}
    for i = 2, 8 do
        local idx = i - 1
        local col, row = idx % 4, idx // 4
        local slot = image(dock, images.field, 10 + col * 94, 80 - row * 64 + (row == 0 and 0 or 16), 90, row == 0 and 60 or 44, 2).node
        slot:set_image_color(100, 115, 125, 78)
        local stxt = label(slot, '预留', 0, 0, 90, row == 0 and 60 or 44, 11, 3)
        stxt:set_text_color(154, 170, 181, 130)
        emptyGrid[#emptyGrid + 1] = slot
    end
    local setDockTip, dockTipLbl = shadow(dock, 10, 4, 372, 24, 12)
    dockTipLbl:set_text_color(197, 225, 239, 255)

    -- 7. 居中：三波胜负结算条（520×168），仅 win/lose 显示
    local resultCard = panel(image(root, images.panel, -260, 320, 520, 168, 80, 'center'), function()
        return currentStage == 'win' or currentStage == 'lose'
    end)
    resultCard:set_visible(false)
    bind(resultCard)
    local setResTitle, resTitleLbl = shadow(resultCard, 0, 104, 520, 44, 28)
    local setResMeta, resMetaLbl = shadow(resultCard, 0, 62, 520, 32, 16)
    resMetaLbl:set_text_color(220, 232, 245, 255)
    local setResTip, resTipLbl = shadow(resultCard, 0, 22, 520, 28, 14)
    resTipLbl:set_text_color(255, 220, 142, 255)

    local function layout()
        local w, h = y3.ui.get_window_width(), y3.ui.get_window_height()
        if not w or not h or w <= 0 or h <= 0 then w, h = 1920, 1080 end
        if w == windowW and h == windowH then return end
        windowW, windowH = w, h
        scale = math.min(1080 / 941, w * 1080 / h / 1672)
        width, height = w * 1080 / h / scale, 1080 / scale
        for _, b in ipairs(nodes) do
            b.left = b.align == 'center' and width / 2 + b.x or b.align == 'right' and width - b.x - b.w or b.x
            b.bottom = b.top and height - b.y - b.h or b.y
            b.node:set_ui_size(b.w * scale, b.h * scale)
            b.node:set_pos(b.left * scale, b.bottom * scale)
            if b.font then b.node:set_font_size(math.max(9, math.floor(b.font * scale + .5))) end
        end
        updateBars()
    end
    layout()

    local function blocked()
        if y3.game.current_game_run_time() <= untilTime then return true end
        local x, y
        if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
            x, y = number(GameAPI.get_local_role_ui_x_per()), number(GameAPI.get_local_role_ui_y_per())
        end
        if (not x or not y) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
            x, y = player:get_mouse_ui_x_percent(), player:get_mouse_ui_y_percent()
        end
        if type(x) ~= 'number' or type(y) ~= 'number' then return false end
        layout()
        x, y = x * width, y * height
        for _, b in ipairs(regions) do
            if (not b.active or b.active()) and x >= b.left and x <= b.left + b.w
                and y >= b.bottom and y <= b.bottom + b.h then
                return true
            end
        end
        return false
    end

    local function secondsLeft(t) return math.max(0, math.ceil(t)) end

    local function paint(stage, order, selected, hp, bhp, aim, hunting, building, count, notice, wood, cores, kind, healing, hero, beast, stats)
        layout()
        stats = stats or {}
        mode, currentStage = building, stage
        activeCat = stats.category or activeCat

        -- 左上主角竖卡（常驻）
        local heroMax = stats.heroMax or 320
        local hVal = math.max(0, math.min(hp or 0, heroMax))
        heroCardHpFraction = heroMax > 0 and (hVal / heroMax) or 0
        setHcHp(('%d/%d'):format(hVal, heroMax))

        -- 中下 Dota 2 底栏 03（原位切换目标，零叠罗汉）
        local showingEnemy = (selected == 'enemy' and beast and beast:is_exist() and beast:is_alive())
        if showingEnemy then
            local tMax = stats.targetMax or 162
            local tVal = math.max(0, math.min(bhp or 0, tMax))
            hpFraction = tMax > 0 and (tVal / tMax) or 0
            setName(stats.targetName or '巨蝎')
            setAtk(('攻击 %d'):format(stats.targetAtk or 18))
            setHealth(('%d / %d'):format(tVal, tMax))
            fill:set_image_color(230, 92, 82, 255)
            setDeckHint('敌方单位 · 右键攻击')
        else
            hpFraction = heroCardHpFraction
            setName('建筑者')
            setAtk(('攻击 %d'):format(stats.heroAtk or 48))
            setHealth(('%d / %d'):format(hVal, heroMax))
            fill:set_image_color(78, 201, 107, 255)
            setDeckHint(building == 'preview' and '左键落位 · T 转向 · Esc 取消'
                or building == 'work' and '施工中 · 右键撤单退木'
                or order == 'gather' and '采集中 · 右键移动打断'
                or '右键活木采建材 · Q 建墙')
        end
        updateBars()

        -- 顶中潮汐条（单时钟无冲突）
        local wave = stats.wave or 1
        local totalWaves = stats.totalWaves or 3
        local eta = stats.eta or 0
        if stage == 'prep' or stage == 'ready' then
            setTidePhase('准备中')
            setTideClock(('%ds'):format(secondsLeft(eta)))
        elseif stage == 'rest' then
            setTidePhase('波间休整')
            setTideClock(('%ds'):format(secondsLeft(eta)))
        elseif stage == 'win' then
            setTidePhase('防线守住')
            local s = math.max(0, math.floor(stats.elapsed or 0))
            setTideClock(('%02d:%02d'):format(s // 60, s % 60))
        elseif stage == 'lose' then
            setTidePhase('防线失守')
            local s = math.max(0, math.floor(stats.elapsed or 0))
            setTideClock(('%02d:%02d'):format(s // 60, s % 60))
        else
            setTidePhase(('第 %d 波'):format(wave))
            local s = math.max(0, math.floor(stats.elapsed or 0))
            setTideClock(('%02d:%02d'):format(s // 60, s % 60))
        end
        setTideWave(('第 %d/%d 波 · 余敌 %d'):format(wave, totalWaves, stats.alive or 0))
        setTideDir(stage == 'fight' and '东侧来敌' or '东侧预警')

        -- 右下直建栏
        local treeLeft = stats.woodStock or 0
        setWood(('建材 %d · 活木 %d/5'):format(wood or 0, treeLeft))
        for _, c in ipairs(catBtns) do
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
        wallBtn:set_visible(showWall)
        wallTitle:set_visible(showWall)
        if showWall then
            local canW = wall.canBuild('wall')
            wallBtn:set_image(building == 'preview' and images.selected or images.button)
            wallTitle:set_text_color(canW and 242 or 154, canW and 246 or 170, canW and 250 or 181, 255)
            setWallSub(('%d 木 [Q] %d/%d'):format(catalog.wall.cost, count or 0, catalog.wall.max))
            wallSubLbl:set_text_color(canW and 255 or 230, canW and 220 or 92, canW and 142 or 82, 255)
        else
            setWallSub('')
        end
        setDockTip(activeCat == 'defense' and '1-4 切类 · Q 选墙 · 零建材可查看' or '该分类建筑 V0.2+ 开放')

        -- 居中胜负结算条
        local ended = (stage == 'win' or stage == 'lose')
        resultCard:set_visible(ended)
        if ended then
            setResTitle(stage == 'win' and '防线守住' or '防线失守')
            resTitleLbl:set_text_color(stage == 'win' and 166 or 230, stage == 'win' and 236 or 92, stage == 'win' and 128 or 82, 255)
            local sec = math.max(0, math.floor(stats.elapsed or 0))
            setResMeta(('波次 %d/%d · 用时 %02d:%02d'):format(wave, totalWaves, sec // 60, sec % 60))
            setResTip('请通过右上调试台点击「重开本局」')
        end

        local instruction = aim and '请选择移动落点' or ''
        setOrder(instruction)
        setNotice(notice and notice ~= instruction and notice or '')
    end

    return paint, blocked
end
