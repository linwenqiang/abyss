-- V4 战场沿用 CommandHUD 坐标引擎，底栏居中，轮盘贴右。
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
    -- Both roots stay hidden until the initial state has been painted.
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

    local radar=require 'battle_map'
    local updateMap=radar.new(root)
    local mapPad=image(root,images.white,24,24,176,176,55).node
    mapPad:set_image_color(11,35,42,255)
    bind(mapPad)
    local crowded=false
    local crowd=panel(image(root,images.header,14,212,196,25,58),function() return crowded end)
    bind(crowd)
    local setCrowd=shadow(crowd,1,1,194,22,13)

    -- Convert #29 top-left design coordinates once. Children inherit the
    -- existing CommandHUD scale, including narrow and ultrawide windows.
    local ui = require 'ui29'
    local function character(id)
        local r = ui.panels[id]
        local wrap = widget(root,'空节点',r.x,r.y,r.w,r.h,52,nil,true).node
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
                if part.key=='card' then
                    -- Register in root space, leaving the F1 party reserve transparent.
                    local hot={}
                    hot.x,hot.top=r.x+part.x,true
                    hot.y,hot.w,hot.h=r.y+part.y,part.w,part.h
                    regions[#regions+1]=hot
                    bind(b.node,'F1')
                elseif part.key=='portrait' then
                    bind(b.node,'HERO')
                end
            end
        end
        return pictures,setters
    end
    local heroPics,heroText=character('F1')
    local setHcHp=heroText[2]
    local data=require 'ui_v4'
    local geometry=require 'battle_layout'
    local art=data.atlas
    local function sprite(name,z,x,y,w,h,right)
        local a=assert(art[name],name)
        local dx,dy,bw,bh,align=geometry.rect(x or a.x,y or a.y,w or a.w,h or a.h,right or a.right)
        local b=image(root,a.id,dx,dy,bw,bh,z,align)
        b.node:set_ui_9_enable(false)
        return b.node
    end
    local function caption(parent,x,y,w,h,size,z)
        local edge=label(parent,'',x+1,y-1,w,h,size,(z or 8)-1)
        local t=label(parent,'',x,y,w,h,size,z or 8)
        edge:set_text_color(3,12,25,255)
        t:set_text_color(255,240,215,255)
        local old
        return function(value)
            if old==value then return end
            old=value
            edge:set_text(tostring(value))
            t:set_text(tostring(value))
        end
    end
    local frame=sprite('hud_bottom_frame',52)
    local portrait=sprite('portrait_builder',53)
    local emblem=image(portrait,art.wheel_vortex_core.id,43,25,62,62,4).node
    local setName=caption(portrait,1,97,73,22,14)
    local setAtk=caption(portrait,98,0,46,20,13)
    local setClass=caption(portrait,83,97,72,22,13)
    local track=sprite('bar_bottom_track',54)
    local clip=widget(track,'空节点',2,2,364,10,2).node
    if GameAPI.set_layout_clipping_enable then GameAPI.set_layout_clipping_enable(player.handle,clip.handle,true) end
    local fill=image(clip,art.bar_bottom_fill_green.id,0,0,364,10,1).node
    local setHealth=caption(track,0,-2,368,18,12)
    sprite('icon_essence_purple',54)
    sprite('icon_element_cyan',54)
    local setWood=caption(frame,300,13,110,20,15)
    local setTrees=caption(frame,458,13,132,20,15)
    local function updateBars()
        local card=heroPics.cardLife
        card.node:set_visible(heroCardHpFraction>0)
        card.node:set_ui_size(card.w*scale*heroCardHpFraction,card.h*scale)
        clip:set_visible(hpFraction>0)
        clip:set_ui_size(364*scale*hpFraction,10*scale)
        if not GameAPI.set_layout_clipping_enable then fill:set_ui_size(364*scale*hpFraction,10*scale) end
    end

    local function states(n,w,h,key)
        local function layer(id,z)
            return image(n,art[id].id,0,0,w,h,z).node
        end
        local hover=layer('slot_hover_highlight',3)
        local active=layer('slot_selected_cyan',4)
        local disabled=layer('slot_disabled_mask',5)
        local enabled,over,down,selected
        local function refresh()
            hover:set_visible(enabled and over or false)
            active:set_visible(enabled and (down or selected) or false)
            if selected then
                local alpha=math.floor(205+50*math.sin(y3.game.current_game_run_time()*5))
                active:set_image_color(255,255,255,alpha)
            end
            disabled:set_visible(not enabled)
            n:set_image_color(255,255,255,down and 160 or 255)
        end
        if key then
            bind(n,key,function() return enabled end,function() down=enabled;refresh() end)
            n:add_local_event('鼠标-移入',function() over=true;refresh() end)
            n:add_local_event('鼠标-移出',function() over,down=false,false;refresh() end)
            n:add_local_event('左键-抬起',function() down=false;refresh() end)
        end
        return function(ok,on)
            enabled,selected=ok,on
            if not ok then down=false end
            n:set_intercepts_operations(ok and key~=nil or false)
            refresh()
        end
    end
    local actions,slots,updatePetal={},{},{}
    local badges=meme.badges
    local pageButton=sprite('slot_item_bg',54,table.unpack(data.actions[2]))
    local setPage
    if meme.pages()>1 then
        bind(pageButton,'BAG_PAGE')
        setPage=caption(pageButton,0,0,66,64,12)
    end
    for i,a in ipairs(catalog.actions) do
        local x,y,w,h=table.unpack(data.actions[a.cell or i])
        local n=sprite(a.art,54,x,y,w,h)
        local state=states(n,w,h,a.key)
        local title=caption(n,0,0,w,20,13)
        local hotkey=caption(n,0,h-20,20,20,12)
        local cost=caption(n,w-24,h-20,24,20,12)
        actions[i]=function(selected,building,kind,q)
            local key=catalog.actionKey(a,selected,building,q)
            n:set_visible(a.kind~=nil or not (q or wall.action()))
            n:set_image(key and art[a.art].id or art.slot_item_bg.id)
            state(key~=nil,a.kind and kind==a.kind)
            hotkey(key and a.key or '')
            title(key and a.name or '')
            cost(key and a.kind and catalog.cost(a.kind) or '')
        end
    end
    local function decision(index,command)
        local n=sprite('slot_item_bg',55,table.unpack(data.actions[index]))
        local title=caption(n,0,0,66,64,13)
        bind(n,command,function() return command=='CONFIRM' and wall.quote() or
            command=='CANCEL_ACTION' and (wall.quote() or wall.action()) end)
        return function(text)
            n:set_visible(text~=nil)
            title(text or '')
        end
    end
    local confirm=decision(3,'CONFIRM')
    local cancel=decision(4,'CANCEL_ACTION')
    for i,r in ipairs(data.inventory) do
        local x,y,w,h=table.unpack(r)
        local n=sprite('slot_item_bg',54,x,y,w,h)
        local state=states(n,w,h,function() return 'PICK_'..meme.pageKey(i) end)
        local icon=image(n,art[badges[meme.keys[1]]].id,5,4,28,28,6).node
        local count=caption(n,32,17,65,18,12)
        local hint=caption(n,32,2,65,16,10)
        slots[i]=function(arming)
            local k=meme.pageKey(i)
            icon:set_visible(k~=nil)
            if not k then state(false,false);count('');hint('');return end
            if icon.lastBadge~=k then icon:set_image(art[badges[k]].id);icon.lastBadge=k end
            local picked=arming==meme.name(k)
            state(meme.bag[k]>0,picked)
            count(meme.name(k)..' ×'..meme.bag[k])
            hint(picked and '已选 · 待装' or k..' '..(meme.catalog[k].full or '选中装入'))
        end
    end
    sprite('wheel_outer_frame',52)
    local core=sprite('wheel_vortex_core',53)
    sprite('wheel_energy_ring',54)
    local setSlots=caption(core,0,17,98,20,13)
    local setWheelTitle=caption(sprite('wheel_title_plate',53),0,0,211,29,14)
    for _,s in ipairs(data.sockets) do
        local petal=sprite(('wheel_petal_%02d'):format(s.index),55)
        local x,y=table.unpack(s.center)
        local lock=sprite('wheel_lock_icon',58,x-8,y-9)
        do
            local glow=sprite('wheel_petal_glow_cyan',56,x-32,y-25)
            local badge=sprite(badges.Z,57,x-12,y-19,24,24,true)
            local title=caption(petal,0,4,64,18,11,10)
            updatePetal[s.v4_index]=function(target,arming)
                if target and not meme.slots(target)[s.v4_index].open then target=nil end
                local k=target and meme.slots(target)[s.v4_index].item
                lock:set_visible(not target)
                glow:set_visible(not not target)
                glow:set_image(k and meme.catalog[k].base.reflect and not arming and art.wheel_petal_glow_amber.id or art.wheel_petal_glow_cyan.id)
                badge:set_visible(k~=nil and k~=false)
                if k and badge.lastBadge~=k then badge:set_image(art[badges[k]].id);badge.lastBadge=k end
                local active=target and not target.enemy and (target.activeSlot or 1)==s.v4_index
                local titleText=arming and '装入' or k and meme.name(k) or target and target.enemy and '空' or tostring((s.v4_index+4)%10)
                title(target and ((active and '◆ ' or '')..titleText) or '')
            end
        end
    end

    -- 3. 顶中：极简生态潮汐条（520×44，平滑暗底 header，避免竖线切字）
    local top = panel(image(root, images.header, -260, 8, 520, 44, 52, 'center', true))
    bind(top)
    local eventVisible,bossVisible=false,false
    local eventPanel=panel(image(root,images.header,143,8,373,64,53,nil,true),function() return eventVisible end)
    bind(eventPanel)
    local eventStripe=image(eventPanel,images.white,4,7,3,50,2).node
    local setEvent,eventLabel=shadow(eventPanel,10,30,357,28,17)
    local setEventHint=shadow(eventPanel,10,6,357,24,15)
    local bossPanel=panel(image(root,images.header,-260,54,520,48,75,'center',true),function() return bossVisible end)
    bind(bossPanel)
    local bossFill=image(bossPanel,art.hp_fill_red.id,6,3,508,9,2).node
    local energy=y3.ui.get_ui(player,'CommandHUD.Surge')
    energy:set_intercepts_operations(false)
    energy:set_z_order(76)
    place(energy,-254,102,508,10,'center',true)
    energy:set_visible(false)
    local setBoss,bossLabel=shadow(bossPanel,0,13,520,32,19)
    bossLabel:set_text_color(255,198,100,255)
    image(top, images.sun, 14, 10, 24, 24, 2)
    local setTidePhase = shadow(top, 44, 6, 104, 32, 16)
    local setTideClock, tideClockLbl = shadow(top, 148, 6, 56, 32, 17)
    tideClockLbl:set_text_color(255, 224, 144, 255)
    local setTideWave, tideWaveLbl = shadow(top, 208, 6, 182, 32, 15)
    tideWaveLbl:set_text_color(197, 225, 239, 255)
    local early=image(top,images.button,394,5,120,34,4).node
    bind(early,'EARLY')
    caption(early,0,0,120,34,15)('提前开波 空格')
    local tech=require 'research'
    local lab={rows={},tips={},visible=false}
    do
        local function button(x,y,w,key,show,tip)
            local b=image(root,images.button,x,y,w,40,79,'right',true)
            bind(panel(b,show),key)
            local write=shadow(b.node,0,0,w,40,16)
            lab.tips[#lab.tips+1]={box=b,tip=tip,show=show}
            return function(title)
                b.node:set_visible(show())
                write(title)
            end
        end
        lab.toggle=button(72,9,217,'TECH',function() return lab.visible end,
            {'营地科研 · 深渊晶髓','潮坑、晶簇与首领掉落晶髓','建成一座构筑后可用活木科研、升阶','晶髓可选，每颗兑换 3 活木'})
        lab.trade=button(14,197,275,'TRADE',function() return lab.visible and tech.open end,
            {'一次兑换全部晶髓','每颗换 3 活木 · 无需科研','晶髓来自潮坑、晶簇与首领'})
        local help={
            {'工时缩短 40%，扩槽费用七五折','高研 · 相邻 540 内每 10 秒获 30 护盾','堡垒耐久三倍，减伤 45%，受击震荡'},
            {'双槽链弧多跳一次，爆囊半径增至 285','高研 · 链弧再加一跳，汲能截断翻倍','棱塔射程 +480，伤害 ×2.2，可断蓄力'},
            {'开拓者移动速度 +60','高研 · 每份晶髓增至 3，扩展暖光视野','中枢 760 内邻塔减伤 20%，每秒修 6','射击间隔缩短 28%，采集间隔缩短 35%'}}
        for i=1,3 do
            local tip={tech.names[i],'Ⅰ · 2 活木 · 需建成至少 1 座构筑',help[i][1],
                'Ⅱ · 4 活木 · 需'..tech.names[i]..'Ⅰ',help[i][2],'解锁'..tech.forms[i]}
            local formTip={tech.forms[i]..' · 4 活木','需'..tech.names[i]..'Ⅱ · 选中空闲基础构筑','保留全部模因槽',table.unpack(help[i],3)}
            local y=59+46*(i-1)
            lab.rows[i]=button(14,y,275,'STUDY'..i,function() return lab.visible and tech.open end,tip)
            local function show() return lab.forms end
            local dx,dy,w,h,align=geometry.rect(574+144*(i-1),726,140,50)
            local box=image(root,images.button,dx,dy,w,h,57,align)
            local ready=false
            bind(panel(box,show),'FORM'..i,function() return show() and ready end)
            lab.tips[#lab.tips+1]={box=box,tip=formTip,show=show}
            local title,heading=shadow(box.node,0,24,w,24,16)
            local status,detail=shadow(box.node,0,3,w,21,14)
            title(tech.forms[i]..' · 4木')
            lab.rows[i+3]=function(level,wood)
                box.node:set_visible(show())
                ready=level==2 and wood>=4
                box.node:set_image_color(ready and 145 or 116,ready and 255 or 125,ready and 220 or 138,255)
                heading:set_text_color(ready and 255 or 191,ready and 224 or 199,ready and 146 or 206,255)
                detail:set_text_color(ready and 114 or 184,ready and 253 or 194,ready and 215 or 205,255)
                status(level<2 and '需'..tech.names[i]..' II' or ready and '点击升阶' or '活木不足')
            end
        end
    end
    local setTideDir, tideDirLbl = shadow(top, 396, 6, 112, 32, 14)
    tideDirLbl:set_text_color(255, 156, 97, 255)

    -- 4. 右上角：镜头与窗口设置，和科研共用右上区域
    local gearBtn = panel(image(root, images.button, 14, 10, 44, 38, 76, 'right', true))
    bind(gearBtn, 'INTERNAL_CAMERA')
    image(gearBtn, images.gear, 10, 7, 24, 24, 2)

    -- 中部轻量操作提示（仅文字，无多余面板）
    local prompts = widget(root, '空节点', -300, 56, 600, 56, 55, 'center', true).node
    local setOrder = shadow(prompts, 0, 28, 600, 26, 18)
    local loot=image(root,images.header,-273,124,546,36,78,'center',true)
    local setLoot,lootLabel=shadow(loot.node,0,0,546,36,19)
    lootLabel:set_text_color(255,211,96,255)
    local setNotice, noticeLabel = shadow(prompts, 0, 0, 600, 26, 17)
    noticeLabel:set_text_color(150, 240, 228, 255)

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

    local tips=require 'tooltip'
    local card=image(root,images.white,0,0,tips.width,tips.height,120).node
    card:set_image_color(8,20,31,248)
    card:set_visible(false)
    local tipIcon=image(card,nil,14,0,27,27,3).node
    tipIcon:set_ui_9_enable(false)
    local stripe=image(card,images.white,0,0,3,tips.height,1).node
    stripe:set_image_color(73,211,198,255)
    local lines={}
    for i=1,6 do
        local n=label(card,'',17,0,tips.width-30,30,i==1 and 21 or 15,2)
        n:set_text_alignment('左','中')
        if i==1 then n:set_text_color(255,213,130,255)
        elseif i==6 then n:set_text_color(113,240,219,255) end
        lines[i]=n
    end
    local function layout()
        local w, h = y3.ui.get_window_width(), y3.ui.get_window_height()
        if not w or not h or w <= 0 or h <= 0 then w, h = 1920, 1080 end
        if w == windowW and h == windowH then return end
        windowW, windowH = w, h
        scale = geometry.scale(w,h)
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

    local function cursor()
        local x, y
        if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
            x, y = number(GameAPI.get_local_role_ui_x_per()), number(GameAPI.get_local_role_ui_y_per())
        end
        if (not x or not y) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
            x, y = player:get_mouse_ui_x_percent(), player:get_mouse_ui_y_percent()
        end
        if type(x)=='number' and type(y)=='number' then return x,y end
    end
    mapPad:add_fast_event('左键-按下',function()
        consume()
        local x,y=cursor()
        if x and not require('camera02').blocked() then
            require('camera02').panTo(radar.unproject(x*width,y*height))
        end
    end)
    local function blocked()
        if y3.game.current_game_run_time() <= untilTime then return true end
        local x,y=cursor()
        if not x then return false end
        layout()
        x, y = x * width, y * height
        for _, b in ipairs(regions) do
            if (not b.active or b.active()) and x >= b.left and x <= b.left + b.w
                and y >= b.bottom and y <= b.bottom + b.h then
                return true
            end
        end
        return geometry.hit(x,y,width)
    end

    local hoverCarrier,hoverQuote,hoverAction,hoverArming
    local worldTip
    local function updateTooltip(world)
        if world~=nil then worldTip=world end
        layout()
        local carrier,q,action,stage=hoverCarrier,hoverQuote,hoverAction,currentStage
        local x,y=cursor()
        local tip=x and stage~='win' and stage~='lose' and tips.read(x*width,y*height,width,carrier,q,action,hoverArming)
        if x then
            for _,row in ipairs(lab.tips) do
                local b=row.box
                if row.show() and x*width>=b.left and x*width<=b.left+b.w and y*height>=b.bottom and y*height<=b.bottom+b.h then tip=row.tip;break end
            end
        end
        local isWorld=not tip and worldTip and x and stage~='win' and stage~='lose'
        if isWorld then tip=worldTip end
        card:set_visible(not not tip)
        if tip then
            if tip.affordable then lines[1]:set_text_color(113,240,219,255)
            else lines[1]:set_text_color(255,213,130,255) end
            local h=#tip*31+20
            local left,bottom=tips.anchor(x*width,width,height,h,isWorld and y*height,require('structure_health').layout)
            tipIcon:set_visible(tip.badge~=nil)
            if tip.badge then
                tipIcon:set_image(art[tip.badge].id)
                tipIcon:set_pos(14*scale,(h-39)*scale)
            end
            card:set_pos(left*scale,bottom*scale)
            card:set_ui_size(tips.width*scale,h*scale)
            stripe:set_ui_size(3*scale,h*scale)
            for i,n in ipairs(lines) do
                n:set_visible(tip[i]~=nil)
                if tip[i] then
                    n:set_pos((i==1 and tip.badge and 48 or 17)*scale,(h-10-i*31)*scale)
                    n:set_text(tip[i])
                end
            end
        end
    end

    local function secondsLeft(t) return math.max(0, math.ceil(t)) end

    local function paint(stage, order, selected, hp, bhp, aim, hunting, building, count, notice, wood, cores, kind, healing, hero, beast, stats)
        layout()
        stats = stats or {}
        currentStage=stage
        updateMap(scale,stats.map,width,height)
        crowded=stats.world~=nil or stats.map and stats.map.total>12
        crowd:set_visible(not not crowded)
        if crowded then
            local n=stats.map.enemyCounts
            setCrowd(stats.world and '绿林 金坑 青晶 红脉' or ('普通 %d   精英 %d   首领 %d'):format(n.enemy,n.elite,n.boss))
        end
        eventVisible=stats.event~=nil
        eventPanel:set_visible(eventVisible)
        if stats.event then
            local e=stats.event
            eventStripe:set_image_color(e.color[1],e.color[2],e.color[3],255)
            eventLabel:set_text_color(e.color[1],e.color[2],e.color[3],255)
            local p=stats.map and stats.map.event
            setEvent(p and (p.arrow..' '..p.direction..'侧'..e.title:sub(#e.direction+1)) or e.title)
            setEventHint(e.hint)
        end

        -- 左上主角竖卡（常驻）
        local heroMax = stats.heroMax or 320
        local hVal = math.max(0, math.min(hp or 0, heroMax))
        heroCardHpFraction = heroMax > 0 and (hVal / heroMax) or 0
        setHcHp(('%d / %d'):format(hVal, heroMax))

        -- V4 底栏原位切换目标
        local showingEnemy = (selected == 'enemy' and beast and beast:is_exist() and beast:is_alive())
        local asset=stats.asset
        portrait:set_image(asset and (art.portrait_wall or art.portrait_builder).id or showingEnemy and art.slot_item_bg.id or art.portrait_builder.id)
        emblem:set_visible(not not showingEnemy)
        if showingEnemy then
            local key=stats.enemy and meme.slots(stats.enemy)[1].item
            emblem:set_image(art[meme.badges[key] or 'wheel_vortex_core'].id)
        end
        setClass(asset and '建筑' or showingEnemy and '敌方' or '建造')
        if asset then
            hpFraction=asset.hp/asset.maxHp
            setName(asset.form and tech.forms[asset.form] or asset.spec.name)
            local e=meme.effects(asset)
            setAtk(e.shoot and tostring(asset.spec.damage) or e.pulse and tostring(e.pulse) or '—')
            setHealth(('%d / %d'):format(math.ceil(asset.hp),asset.maxHp))
            fill:set_image_color(255,255,255,255)
        elseif showingEnemy then
            local tMax = stats.targetMax or 162
            local tVal = math.max(0, math.min(bhp or 0, tMax))
            hpFraction = tMax > 0 and (tVal / tMax) or 0
            setName(stats.targetName or '深渊怪')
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
        lab.visible=stats.world~=nil and stage=='fight'
        lab.forms=not not (lab.visible and selected=='base' and asset and asset.hp>0
            and not (asset.form or asset.job or building or wall.quote() or wall.action()))
        lab.trade(('全部兑换    %d 晶髓  →  %d 活木'):format(tech.ore,tech.ore*3))
        lab.toggle(('科研  ·  活木 %d   晶髓 %d'):format(wood or 0,tech.ore))
        for i=1,3 do
            local level=tech.level[i]
            lab.rows[i](tech.names[i]..({'  Ⅰ 2木·需1座','  Ⅱ 4木·需Ⅰ','  ◆ 已完成'})[level+1])
            lab.rows[i+3](level,wood or 0)
        end
        if stats.world then
            local zone=stats.world
            local s=zone.tide
            setTidePhase(stage=='win' and '母脉已破' or stage=='lose' and '探索失败' or s and s.core and '能量聚集' or s and s.boss and '首领攻营' or '深渊探索')
            setTideClock(s and (s.done..' / 3') or '')
            setTideWave(zone.closed and '本局结束' or s and s.boss and (s.done==2 and '母脉霸主' or '反哺潮 · 防守营地') or s and ('%s %ds'):format(s.core and '破壳倒计时' or '下次聚集',math.max(0,math.ceil((s.core and s.due or s.next)-y3.game.current_game_run_time()))) or '')
            early:set_visible(false)
            setTideDir(stage=='win' and '三潮已破' or ('警觉 %d'):format(zone.active))
        else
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
        local waiting=stage=='prep' or stage=='rest'
        early:set_visible(waiting)
        local view=stats.map
        setTideDir(stage=='fight' and view and view.enemy and (view.arrow..' '..view.direction..'侧来敌') or '')

        end
        local q,action=wall.quote(),wall.action()
        confirm(q and '确认'..q.action)
        cancel(q and '取消' or action and '取消'..action)
        setWood('活木  '..(wood or 0))
        setTrees(('深渊晶髓 %d'):format(tech.ore))
        for _,update in ipairs(actions) do update(selected,building,kind,q) end
        if setPage then setPage(('翻页 %d/%d'):format(meme.page,meme.pages())) end
        for _,update in ipairs(slots) do update(stats.arming) end
        if stats.panel or building or stats.arming then worldTip=nil end
        local carrier=stats.enemy or asset or selected=='hero' and meme.hero
        for _,update in ipairs(updatePetal) do update(carrier,stats.arming) end
        hoverCarrier,hoverQuote,hoverAction,hoverArming=carrier,q,action,stats.arming
        updateTooltip()
        setSlots(showingEnemy and '只读' or carrier and (meme.count(carrier)..' / '..meme.capacityOf(carrier)..' 槽') or '不可装入')
        bossVisible=stats.boss~=nil and stage=='fight'
        bossPanel:set_visible(bossVisible)
        require('world_tags').progress(energy,bossVisible and stats.energy or nil,.08)
        if stats.boss then
            setBoss(stats.boss)
            bossFill:set_ui_size(508*scale*stats.fraction,9*scale)
        end

        -- 居中胜负结算条
        local ended = (stage == 'win' or stage == 'lose')
        resultCard:set_visible(ended)
        if ended then
            setResTitle(stage == 'win' and (stats.authority and '获得深渊权能' or '防线守住') or '防线失守')
            resTitleLbl:set_text_color(stage == 'win' and 166 or 230, stage == 'win' and 236 or 92, stage == 'win' and 128 or 82, 255)
            local sec = math.max(0, math.floor(stats.elapsed or 0))
            setResMeta(stats.world and stats.world.tide and ('已破 %d / 3 潮 · %02d:%02d'):format(stats.world.tide.done,sec // 60,sec % 60) or stats.world and ('已破 %d 群落 · %02d:%02d'):format(stats.world.cleared,sec // 60,sec % 60) or ('波次 %d/%d · 用时 %02d:%02d'):format(wave, totalWaves, sec // 60, sec % 60))
            setResTip('按 F8 打开调试台，点击「重开本局」')
        end

        local instruction = action and (action..'中 · 右键 / Esc 取消') or q and '右键取消确认' or aim and '请选择移动落点'
            or building == 'preview' and ('左键建造 · T 旋转 · 右键取消  |  装疾锋后射程 %g'):format(catalog.runtime.base.radius)
            or building == 'work' and '施工中 · 右键撤单退还实付'
            or asset and meme.description(asset)
            or order == 'gather' and '采集中 · 右键移动打断'
            or ''
        if stats.boss and not (q or action or building) then instruction='' end
        prompts:set_pos((width/2-300)*scale,(height-(stats.boss and 116 or 56)-56)*scale)
        setOrder(stats.arming and ('装'..stats.arming..' · 5～0 或点目标装入 · 右键 / Esc 取消') or instruction)
        local who=asset and (asset.form and tech.forms[asset.form] or asset.spec.name) or showingEnemy and (stats.targetName or '深渊怪') or '建筑者'
        setWheelTitle(showingEnemy and '敌方模因 · 击杀掠夺' or who..' · '..(asset and meme.count(asset)<=2 and meme.role(asset) or '模因槽'))
        if q then
            setOrder(('%s%s · %g 秒 · %s · 点击确认，右键取消'):format(q.action,q.target.spec.name,q.seconds/(q.action=='维修' and meme.rate(true) or 1),
                q.action=='维修' and ('%d 木 · 补 %g 生命'):format(q.cost,q.amount) or ('预计返 %d 木'):format(q.amount)))
        end
        local left=meme.reward and meme.untilTime-y3.game.current_game_run_time() or 0
        loot.node:set_visible(left>0)
        setLoot(left>0 and meme.reward or '')
        if left>0 then loot.node:set_pos(loot.left*scale,(height-(stats.boss and 210 or 162)+5*(2-left))*scale) end
        setNotice(notice and notice ~= instruction and notice or '')
    end

    return paint, blocked, updateTooltip
end
