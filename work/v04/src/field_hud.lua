-- V0.1 融合版 A 战斗界面：沿用 sboxC3 实机验证稳态的 place/widget/layout 坐标引擎
-- （图稿 1672×941，Y3 坐标原点左下，纵向固定 1080，宽屏将两翼推向边缘）。
-- V4 动作、背包与对象槽盘共用此缩放和点击保护。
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
    local currentStage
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
            if not top and part.text=="建筑者" then y=y-17;z=48 end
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
                if not top and (part.key=='inventory' or part.key=='skill' or part.key=='passive'
                    or part.key=='pouch' or part.key=='side0' or part.key=='side1') then
                    b.node:set_visible(false)
                end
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
    local setOrder = shadow(prompts, 0, 28, 600, 26, 18)
    local setNotice, noticeLabel = shadow(prompts, 0, 0, 600, 26, 17)
    noticeLabel:set_text_color(150, 240, 228, 255)

    -- 底栏覆盖层与 03 同一锚点。只给按钮注册热区，六瓣之间留给场景。
    local deck=widget(root,'空节点',-400,0,800,151,56,'center').node
    local buttons,items,petals={},{},{}
    local function cell(parent,x,y,w,h,key,align)
        local b=image(parent,images.field,x,y,w,h,57,align)
        if align then panel(b) end
        local c={node=b.node,base=align and images.side0 or w==87 and images.skill or images.inventory}
        c.title=label(c.node,'',0,0,w,h,15,4)
        c.sub=label(c.node,'',0,0,w,h//2,13,4)
        c.sub:set_text_color(125,255,219,255)
        bind(c.node,function() return c.key end,function() return c.key~=nil end)
        c.key=key
        return c
    end
    local function style(c,text,key,active,gold)
        c.key=key
        local first,second=text:match('^([^\n]+)\n(.+)$')
        c.title:set_text(first or text)
        c.title:set_pos(0,second and (c.base==images.skill and 12 or 8)*scale or 0)
        c.sub:set_text(second or '')
        c.node:set_image((active or c.base==images.side0 and key) and images.side1 or c.base)
        local tint=key and 255 or 184
        c.node:set_image_color(tint,tint,tint,255)
        if not key then c.title:set_text_color(128,144,156,220)
        elseif active then c.title:set_text_color(130,255,222,255)
        elseif gold then c.title:set_text_color(255,196,100,255)
        else c.title:set_text_color(121,230,255,255) end
    end
    for i=1,4 do buttons[i]=cell(deck,185+(i-1)*91,60,87,64) end
    for i=1,6 do
        items[i]=cell(deck,553+(i-1)%2*105,88-((i-1)//2)*38,103,36)
        style(items[i],'')
    end
    local setWood=shadow(deck,185,6,360,26,15)
    local disk=image(root,images.passive,82,75,100,100,55,'right').node
    local counter=image(disk,images.header,20,17,60,21,4).node
    local tally=shadow(counter,0,0,60,21,14)
    local caption=image(root,images.header,24,241,216,30,55,'right').node
    local title=shadow(caption,0,0,216,30,16)
    for i=1,6 do
        local angle=(i-1)*math.pi/3
        petals[i]=cell(root,100-85*math.sin(angle),102+87*math.cos(angle),64,46,nil,'right')
        style(petals[i],'')
    end
    local function renderDeck(asset,selected,stats,building,kind,wood)
        local q,action=wall.quote(),wall.action()
        local slot=asset or selected=='hero' and meme.hero
        local can=building~='work'
        for i=1,4 do style(buttons[i],'') end
        if q then
            style(buttons[1],'确认'..q.action,'CONFIRM',true)
            style(buttons[2],'取消','CANCEL_ACTION')
        elseif action then
            style(buttons[4],'取消'..action,'CANCEL_ACTION')
        elseif asset then
            style(buttons[3],'R  维修',asset.hp<asset.maxHp and 'R')
            style(buttons[4],'D  拆除','D',false,true)
        elseif slot then
            for i,k in ipairs({'wall','tower'}) do
                local key=i==1 and 'Q' or 'W'
                local name=i==1 and '藤木墙' or '射击塔'
                style(buttons[i],key..'  '..name..'\n'..catalog.cost(k)..' 木',
                    can and wall.canBuild(k) and key,kind==k,true)
            end
        end
        for i,k in ipairs({'Z','X'}) do
            local held=stats.arming==meme.name(k)
            style(items[i],meme.name(k)..' ×'..meme.bag[k]..(held and '\n已选·待装' or ''),
                meme.bag[k]>0 and 'PICK_'..k,held,i==1)
        end
        title((asset and asset.spec.name or slot and '建筑者' or '未选载体')..' · 模因槽')
        tally(slot and (slot.socket and '1 / 1' or '0 / 1') or '—')
        local item=slot and meme.slots(slot)[1].item
        style(petals[1],stats.arming and (item and '替换' or '装入') or item and meme.name(item) or '＋',
            slot and 'SOCKET',stats.arming~=nil,item=='Z')
        setWood(q and ('%s · %g 秒 · %s %g 木'):format(q.action,q.seconds,q.action=='维修' and '消耗' or '返还',q.action=='维修' and q.cost or q.amount)
            or ('建材  %d 木     ·     活木  %d / 5'):format(wood or 0,stats.woodStock or 0))
        return q,action
    end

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
        currentStage = stage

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
            deckPics.portrait.node:set_image(asset.kind=='tower' and images.tower0 or images.pouch)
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

        local q,action=renderDeck(asset,selected,stats,building,kind,wood)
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
        setOrder(stats.arming and ('装'..stats.arming..' · 点亮槽装入 · 右键 / Esc 取消') or instruction)
        setNotice(notice and notice ~= instruction and notice or '')
    end

    return paint, blocked
end
