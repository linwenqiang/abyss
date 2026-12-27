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
local meme=require 'meme'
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
    place(ui('GameHUD.mini_map.mini_map_o'), 10, 10, 176, 176)
    place(ui('GameHUD.mini_map.mini_map_o.mini_map_1'), 0, 0, 176, 176)

    -- Convert #29 top-left design coordinates once. Children inherit the
    -- existing CommandHUD scale, including narrow and ultrawide windows.
    local ui = require 'ui29'
    local function character(id)
        local r = ui.panels[id]
        local left = id == '03' and r.x - 836 or r.x
        local top = id == 'F1'
        local wrap = widget(root, '空节点', left, top and r.y or 941-r.y-r.h,
            r.w, r.h, 52, not top and 'center' or nil, top).node
        local pictures, setters = {}, {}
        for i, part in ipairs(ui.pages[id].layers) do
            local y, z = r.h - part.y - part.h, i*2
            if part.key == '动态' then
                local c = part.color
                local function make(dy,dx)
                    local n = label(wrap, part.text, part.x+(dx or 0), math.min(y+1-dy,r.h-part.h), part.w, part.h, part.size, z-dy)
                    n:set_text_alignment(({l='左',m='中',r='右'})[part.align], '中')
                    return n
                end
                local back, front = make(1), make(0)
                local bold=part.bold and make(0,1)
                back:set_text_color(6,13,19,255)
                local rgb={tonumber(c:sub(2,3),16),tonumber(c:sub(4,5),16),tonumber(c:sub(6,7),16),255}
                front:set_text_color(table.unpack(rgb))
                if bold then bold:set_text_color(table.unpack(rgb)) end
                local old=part.text
                setters[#setters+1]=function(value)
                    if value==old then return end
                    front:set_text(value)
                    back:set_text(value)
                    if bold then bold:set_text(value) end
                    old=value
                end
            else
                local b=image(wrap,assert(images[part.key],part.key),part.x,y,part.w,part.h,z)
                pictures[part.key]=b
                if part.key=='card' or part.key=='deck' then
                    -- Register in root space, leaving the F1 party reserve transparent.
                    local hot={}
                    hot.align,hot.x,hot.top=not top and 'center' or nil,left+part.x,top
                    hot.y,hot.w,hot.h=top and r.y+part.y or 941-r.y-r.h+y,part.w,part.h
                    regions[#regions+1]=hot
                    bind(b.node,top and 'F1' or nil)
                elseif part.key=='portrait' then
                    bind(b.node,'HERO')
                end
            end
        end
        return pictures,setters
    end
    local heroPics,heroText=character('F1')
    local deckPics,deckText=character('03')
    local setHcHp=heroText[2]
    local setName,setAtk,setHealth=table.unpack(deckText)
    local fill=deckPics.deckLife.node
    local wasEnemy=false
    local function updateBars()
        local function life(b,f)
            b.node:set_visible(f>0)
            if f>0 then b.node:set_ui_size(b.w*scale*f,b.h*scale) end
        end
        life(heroPics.cardLife,heroCardHpFraction)
        life(deckPics.deckLife,hpFraction)
    end

    -- 3. 顶中：极简生态潮汐条（520×44，平滑暗底 header，避免竖线切字）
    local top = panel(image(root, images.header, -260, 8, 520, 44, 52, 'center', true))
    bind(top)
    image(top, images.sun, 14, 10, 24, 24, 2)
    local setTidePhase = shadow(top, 44, 6, 104, 32, 16)
    local setTideClock, tideClockLbl = shadow(top, 148, 6, 56, 32, 17)
    tideClockLbl:set_text_color(255, 224, 144, 255)
    local setTideWave, tideWaveLbl = shadow(top, 208, 6, 182, 32, 15)
    tideWaveLbl:set_text_color(197, 225, 239, 255)
    local setTideDir, tideDirLbl = shadow(top, 396, 6, 112, 32, 14)
    tideDirLbl:set_text_color(255, 156, 97, 255)

    -- 4. 右上角：正式系统设置 ⚙ + 折叠细条（F8 调试 + 物理拉开间距的 立即来敌 / 重开本局）
    local gearBtn = panel(image(root, images.button, 14, 10, 44, 38, 76, 'right', true))
    bind(gearBtn, 'INTERNAL_CAMERA')
    image(gearBtn, images.gear, 10, 7, 24, 24, 2)

    -- 中部轻量操作提示（仅文字，无多余面板）
    local prompts = widget(root, '空节点', -300, 56, 600, 56, 55, 'center', true).node
    local strip=image(root,images.header,-315,113,630,34,55,'center',true).node
    local inventory,bagLabel=shadow(strip,0,0,630,34,17)
    bagLabel:set_text_color(255,223,155,255)
    local function socketButton(x,width,key,text,r,g,b)
        local btn=panel(image(root,images.button,x,149,width,40,56,'center',true))
        bind(btn,key)
        local title=label(btn,text,0,0,width,40,16,5)
        title:set_text_color(r,g,b,255)
    end
    socketButton(-280,96,'Z','装棘甲 Z',255,190,80)
    socketButton(-180,96,'X','装疾锋 X',98,239,255)
    socketButton(-80,116,'V','拔出回包 V',242,246,250)
    socketButton(44,116,'PICK_Z','棘甲 · 选目标',255,190,80)
    socketButton(164,116,'PICK_X','疾锋 · 选目标',98,239,255)
    local setOrder = shadow(prompts, 0, 28, 600, 26, 18)
    local setNotice, noticeLabel = shadow(prompts, 0, 0, 600, 26, 17)
    noticeLabel:set_text_color(150, 240, 228, 255)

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
    local hoverTower,downTower=false,false
    wallBtn:add_local_event('鼠标-移入',function() hoverTower=true end)
    wallBtn:add_local_event('鼠标-移出',function() hoverTower=false;downTower=false end)
    wallBtn:add_local_event('左键-按下',function() consume();downTower=true end)
    wallBtn:add_local_event('左键-抬起',function() downTower=false end)
    local wallTitle = label(wallBtn, '藤木墙', 0, 30, 90, 24, 14, 3)
    local setWallSub, wallSubLbl = shadow(wallBtn, 0, 6, 90, 22, 12)
    local emptyGrid,actionText = {},{}
    local canDemolish=false
    for i = 2, 8 do
        local idx = i - 1
        local col, row = idx % 4, idx // 4
        local slot = image(dock, images.field, 10 + col * 94, 80 - row * 64 + (row == 0 and 0 or 16), 90, row == 0 and 60 or 44, 2).node
        slot:set_image_color(100, 115, 125, 78)
        local stxt = label(slot, '预留', 0, 0, 90, row == 0 and 60 or 44, 11, 3)
        stxt:set_text_color(154, 170, 181, 130)
        emptyGrid[i],actionText[i]=slot,stxt
        if i==2 then
            bind(slot,function()
                if wall.action() or wall.quote() then return 'CANCEL_ACTION' end
                return 'DEMOLISH'
            end,function() return wall.action() or wall.quote() or canDemolish end)
        elseif i==3 then
            bind(slot,'CONFIRM',wall.quote)
        elseif i==4 then
            bind(slot,'REPAIR',function() return canDemolish and not wall.quote() end)
        end
    end
    local setDockTip, dockTipLbl = shadow(dock, 10, 4, 372, 24, 12)
    dockTipLbl:set_text_color(197, 225, 239, 255)

    -- 7. 居中：三波胜负结算条（520×168），纯暗色对称底板，无左侧分栏灰条
    local resultCard = panel(image(root, images.button, -260, 320, 520, 168, 80, 'center'), function()
        return currentStage == 'win' or currentStage == 'lose'
    end)
    resultCard:set_image_color(24, 32, 40, 232)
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
        for _,b in ipairs(regions) do
            if not b.node then
                b.left = b.align=='center' and width/2+b.x or b.x
                b.bottom = b.top and height-b.y-b.h or b.y
            end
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
        setHcHp(('%d / %d'):format(hVal, heroMax))

        -- 中下 Dota 2 底栏 03（原位切换目标，零叠罗汉）
        local showingEnemy = (selected == 'enemy' and beast and beast:is_exist() and beast:is_alive())
        local asset=stats.asset
        if asset then
            wasEnemy=asset.kind
            deckPics.portrait.node:set_image(asset.kind=='tower' and images.tower0 or images.button)
        elseif wasEnemy~=showingEnemy then
            deckPics.portrait.node:set_image(showingEnemy and images.blank or images.portrait)
            wasEnemy=showingEnemy
        end
        if asset then
            hpFraction=asset.hp/asset.maxHp
            setName(asset.spec.name)
            setAtk(tostring(asset.spec.damage or '—'))
            setHealth(('%d / %d'):format(asset.hp,asset.maxHp))
            fill:set_image_color(72,210,205,255)
        elseif showingEnemy then
            local tMax = stats.targetMax or 162
            local tVal = math.max(0, math.min(bhp or 0, tMax))
            hpFraction = tMax > 0 and (tVal / tMax) or 0
            setName(stats.targetName or '巨蝎')
            setAtk(('%d'):format(stats.targetAtk or 18))
            setHealth(('%d / %d'):format(tVal, tMax))
            fill:set_image_color(230, 92, 82, 255)
        else
            hpFraction = heroCardHpFraction
            setName('建筑者')
            setAtk(('%d'):format(stats.heroAtk or 48))
            setHealth(('%d / %d'):format(hVal, heroMax))
            fill:set_image_color(255, 255, 255, 255)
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
        local showTower=activeCat=='guard'
        wallBtn:set_visible(showWall or showTower)
        wallTitle:set_visible(showWall)
        if showTower then
            local id=kind=='tower' and 4 or not wall.canBuild('tower') and 3 or downTower and 2 or hoverTower and 1 or 0
            wallBtn:set_image(images['tower'..id])
            setWallSub('')
        elseif showWall then
            local canW = wall.canBuild('wall')
            wallBtn:set_image(building == 'preview' and images.selected or images.button)
            wallTitle:set_text_color(canW and 242 or 154, canW and 246 or 170, canW and 250 or 181, 255)
            setWallSub(('%d 木 [Q] ×%d'):format(catalog.cost('wall'), count or 0))
            wallSubLbl:set_text_color(canW and 255 or 230, canW and 220 or 92, canW and 142 or 82, 255)
        else
            setWallSub('')
        end
        local q,action=wall.quote(),wall.action()
        local function actionSlot(i,text)
            local slot=emptyGrid[i]
            slot:set_image(text and images.button or images.field)
            if text then slot:set_image_color(255,255,255,255) else slot:set_image_color(100,115,125,78) end
            actionText[i]:set_text(text or '预留')
            if text then actionText[i]:set_text_color(255,220,142,255)
            else actionText[i]:set_text_color(154,170,181,130) end
        end
        canDemolish=asset and not building
        actionSlot(2,action and '取消'..action or q and '取消' or canDemolish and '拆除')
        actionSlot(3,q and '确认'..q.action)
        actionSlot(4,canDemolish and not q and '维修')
        setDockTip(q and q.action=='维修' and ('维修%s · %g 秒 · %d 木 · 补 %g 生命'):format(q.target.spec.name,q.seconds,q.cost,q.amount)
            or q and ('%s%s · %g 秒 · 预计返 %d 木'):format(q.action,q.target.spec.name,q.seconds,q.amount)
            or action and wall.status() or showTower and ('射击塔 %d 木 [Q] · 已建 %d'):format(catalog.cost('tower'),wall.count('tower')) or activeCat == 'defense' and '1-4 切类 · Q 选墙 · 零建材可查看' or '该分类暂未开放')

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

        local instruction = action and (action..'中 · 右键改令 · Esc 取消') or q and '右键取消确认' or aim and '请选择移动落点'
            or building=='preview' and kind=='tower' and ('左键落位 · %d 木 · 右键取消'):format(catalog.cost('tower'))
            or building == 'preview' and '左键落位预扣 · T 旋转 90° · Esc 取消'
            or building == 'work' and '施工中 · 右键撤单退还实付'
            or asset and asset.spec.damage and ('自有 · %s · 自动射击 · 射程 %d · %g 秒/击'):format(asset.state,asset.spec.radius,meme.interval(asset,asset.spec.interval))
            or asset and ('自有 · '..asset.state..' · 阻挡通行')
            or order == 'gather' and '采集中 · 右键移动打断'
            or ''
        setOrder(stats.arming and ('装'..stats.arming..' · 左键点墙、塔或建筑者 · 右键 / Esc 取消') or instruction)
        local who=asset and asset.spec.name or showingEnemy and (stats.targetName or '巨蝎') or '建筑者'
        inventory(('当前选中：%s   插槽：%s    |    %s'):format(who,stats.slot or '空',stats.inventory or ''))
        setNotice(notice and notice ~= instruction and notice or '')
    end

    return paint, blocked
end
