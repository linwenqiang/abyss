local catalog = require 'buildings'
local images = require 'ui_images'

-- 图稿 1672×941，Y3 的坐标原点在左下，纵向固定为 1080。
-- 采用同一组布局数据做显示和命中。宽屏仅把两翼推向边缘。
local function number(v)
    if type(v)=='number' then return v end
    if v and y3.helper and y3.helper.tonumber then
        local ok,n=pcall(y3.helper.tonumber,v)
        if ok and type(n)=='number' then return n end
    end
end

return function(player, command)
    local function ui(path)
        return assert(y3.ui.get_ui(player,path),path)
    end
    y3.ui.set_prefab_ui_visible(player,true)
    ui('GameHUD'):set_visible(true)
    ui('GameHUD.main'):set_pos(921,-1200)
    for _,name in ipairs({'player_attr_list','hero_list','game_time','bag','store','tips_node','setting_btn'}) do
        ui('GameHUD.'..name):set_visible(false)
    end
    for _,name in ipairs({'compact','stock','block'}) do
        ui('CommandHUD.'..name):set_visible(false)
    end

    local root=ui('CommandHUD')
    local nodes,regions={},{}
    local width,height,scale,windowW,windowH
    local hpFraction=1
    local mode,currentStage,canWall,canCore,seconds
    local untilTime=-1
    local function consume()
        untilTime=y3.game.current_game_run_time()+.035
    end
    -- 所有界面文字、装饰都透给自己的按钮，按钮再拦截地面和单位。
    local function bind(n,key,allowed)
        n:set_intercepts_operations(true)
        if n.add_local_event then
            n:add_local_event('左键-按下',consume)
            n:add_local_event('右键-按下',consume)
        end
        if key then
            n:add_fast_event('左键-按下',function()
                consume()
                if not allowed or allowed() then command(key) end
            end)
        end
    end
    -- 根级节点可选居中、右对齐或贴顶。子节点保持父组件局部坐标。
    local function place(n,x,y,w,h,align,top)
        n:set_anchor(0,0)
        n:set_visible(true)
        local box={node=n,x=x,y=y,w=w,h=h,align=align,top=top}
        nodes[#nodes+1]=box
        return box
    end
    local function widget(parent,kind,x,y,w,h,z,align,top)
        local n=parent:create_child(kind)
        n:set_intercepts_operations(false)
        n:set_z_order(z)
        return place(n,x,y,w,h,align,top)
    end
    local function image(parent,id,x,y,w,h,z,align,top)
        local b=widget(parent,'图片',x,y,w,h,z,align,top)
        if id then b.node:set_image(id) end
        return b
    end
    local function panel(b,visible)
        regions[#regions+1]=b
        b.active=visible
        return b.node
    end
    local function label(parent,text,x,y,w,h,size,z)
        local b=widget(parent,'文本',x,y,w,h,z or 5)
        b.font=size
        local n=b.node
        n:set_text_alignment('中','中')
        n:set_text_color(239,244,252,255)
        n:set_text(text)
        return n
    end
    local function shadow(parent,x,y,w,h,size)
        local back=label(parent,'',x+1,y-1,w,h,size,5)
        back:set_text_color(0,0,0,245)
        local front=label(parent,'',x,y,w,h,size,6)
        local old
        return function(str)
            if old~=str then
                old=str
                back:set_text(str)
                front:set_text(str)
            end
        end,front
    end

    -- 真实小地图和视野框仍由 type 16 控件负责，边框不盖在它上面。
    local map=panel(place(ui('GameHUD.mini_map'),0,0,214,214))
    map:set_ui_9_enable(false)
    map:set_image(images.map_border)
    ui('GameHUD.mini_map.pin_btn'):set_visible(false)
    ui('GameHUD.mini_map.notice_btn'):set_visible(false)
    place(ui('GameHUD.mini_map.mini_map_o'),6,6,202,202)
    place(ui('GameHUD.mini_map.mini_map_o.mini_map_1'),0,0,202,202)
    bind(panel(image(root,images.map_side,214,0,50,196,10)))

    local top=panel(image(root,images.top,-362,0,724,48,10,'center',true))
    bind(top)
    image(top,images.sun,350,20,24,24,2)
    local topHero=image(top,nil,5,5,45,40,2).node
    local topEnemy=image(top,nil,454,5,45,40,2).node
    topHero:set_visible(false)
    topEnemy:set_visible(false)
    bind(topHero,'HERO')
    bind(panel(image(root,images.gear,50,8,32,32,10,nil,true)),'F8')

    -- 左侧直接显示两项实际设置。整个底图都是 F8 入口，文字不另占热区。
    local tuning=panel(image(root,images.button,92,5,312,38,10,nil,true))
    bind(tuning,'F8')
    local setTuning=shadow(tuning,0,0,312,38,17)

    -- 开战前，顶栏右侧原有五格各对应一个数量。来敌后让回敌方头像和战果。
    local function choosing() return currentStage=='ready' or currentStage=='prep' end
    local counts={}
    for i=1,5 do
        local key='KEY_'..i
        local btn=image(top,images.button,454+55*(i-1),6,46,38,3).node
        bind(btn,key,choosing)
        local text=label(btn,i..'只',0,0,46,38,18)
        counts[i]=function(index)
            btn:set_visible(choosing())
            if not choosing() then return end
            if i==index then
                btn:set_image(images.selected)
                text:set_text_color(166,255,221,255)
            else
                btn:set_image(images.button)
                text:set_text_color(224,233,248,255)
            end
        end
    end

    -- 计时从按下空格开始，首伤从巨蝎入场开始。
    local setTime=shadow(top,276,13,72,34,19)
    local setWood,woodLabel=shadow(top,376,13,72,34,19)
    woodLabel:set_text_color(255,218,143,255)
    local setLeft=shadow(top,56,24,216,24,19)
    local setDetail,detailLabel=shadow(top,56,3,216,22,17)
    local setRight=shadow(top,505,24,216,24,19)
    local setStatus,statusLabel=shadow(top,505,3,216,22,17)
    local function centis(t) return math.floor(t*100+.5) end
    local function progress(stage,stats,wood)
        local t=math.max(0,math.floor(stats.elapsed))
        setTime(('%02d:%02d'):format(t//60,t%60))
        setWood(('%d 木'):format(wood))
        local previous=stats.previous and centis(stats.previous)
        setTuning(('F8 调工时 %g 秒 · 来敌等待 %g 秒'):format(stats.seconds,stats.delay))
        for _,update in ipairs(counts) do update(stats.total) end
        statusLabel:set_text_color(197,225,239,255)
        detailLabel:set_text_color(197,225,239,255)
        if choosing() then
            setRight('')
            setStatus('')
            if stage=='ready' then
                setLeft(stats.delay==0 and '可先建造 · 空格放怪' or '空格开始倒计时')
                local delay=stats.delay==0 and '立即' or ('等 %g 秒'):format(stats.delay)
                setDetail(('东侧 %d 只巨蝎 · %s'):format(stats.total,delay))
            else
                setLeft(('东侧 %d 只巨蝎'):format(stats.total))
                setDetail(('%d 秒后入场 · 空格跳过'):format(math.max(0,math.ceil(stats.eta))))
                if stats.eta<=5 then detailLabel:set_text_color(255,160,112,255) end
            end
            return
        end
        setRight(('剩余巨蝎  %d / %d'):format(stats.alive,stats.total))
        setStatus(stats.lock and (stats.lock..(stats.heal==0 and ' · 右键换怪' or (' 回血%g'):format(stats.heal)))
            or stage=='fight' and stats.heal==0 and not mode and not aim and '右键点怪切换目标'
            or ('累计回血  %g'):format(stats.heal))
        if not stats.first then
            setLeft(stage=='win' and '全程未受击' or '尚未受击')
            setDetail(previous and ('上局首次受击 %.2f 秒'):format(previous/100) or '从巨蝎入场算起')
            return
        end
        local first=centis(stats.first)
        setLeft(('首次受击  %.2f 秒'):format(first/100))
        if previous then
            -- 先把两局各自舍入到显示精度，同一时间不会出现「晚 0.00 秒」。
            local delta=first-previous
            if delta>0 then
                setDetail(('比上局晚 %.2f 秒'):format(delta/100))
                detailLabel:set_text_color(166,236,128,255)
            elseif delta<0 then
                setDetail(('比上局早 %.2f 秒'):format(-delta/100))
                detailLabel:set_text_color(255,163,151,255)
            else
                setDetail('与上局相同')
            end
        else
            setDetail('从巨蝎入场算起')
        end
    end

    local deck=panel(image(root,images.deck,-400,0,800,142,10,'center'))
    bind(deck)
    -- 英雄技能、物品和背包只使用底板原有的空槽。
    -- 矩形裁切须在地图里预设。旧地图没有裁切节点时保持数值和交互。
    local function clip(id,x,y,w,h)
        local ok,n=pcall(y3.ui.get_ui,player,'CommandHUD.'..id)
        if not ok or not n then return end
        place(n,x-400,y,w,h,'center')
        n:set_z_order(11)
        n:set_intercepts_operations(false)
        return n
    end
    local face=clip('portrait_clip',35,2,140,124)
    local portrait=face and image(face,images.portrait,0,-8,140,140,1).node
        or image(deck,images.portrait,35,2,140,124,1).node
    bind(portrait,'HERO')
    image(face or deck,images.attack,face and 97 or 132,face and 104 or 106,16,16,2)
    local setPower=shadow(face or deck,face and 112 or 147,face and 100 or 102,28,23,15)
    local setName,name=shadow(deck,35,126,140,22,16)
    name:set_text_color(182,229,254,255)
    image(deck,images.health_frame,185,32,360,24,1)
    local bar=clip('hp_clip',187,34,356,20)
    local fill=image(bar or deck,images.health_fill,bar and 0 or 187,bar and 0 or 34,356,20,2).node
    local meter=widget(root,'空节点',-215,32,360,24,12,'center').node
    local setHealth=shadow(meter,0,0,360,24,16)
    local function updateFill()
        -- 左侧固定，分数为 0 时隐藏，避免部分渲染器把宽度 0 还原成原图宽。
        local target=bar or fill
        target:set_visible(hpFraction>0)
        if hpFraction>0 then target:set_ui_size(356*scale*hpFraction,20*scale) end
    end

    -- 右下板上行容纳基本命令，下行才是重开按钮。文字不吃点击。
    local reset=panel(image(root,images.reset,0,0,254,91,10,'right'))
    bind(reset)
    local function button(key,x,y,w,h,allowed)
        -- 命中层沿用控制台的非零透明度图片，防止引擎忽略无内容的空节点。
        local n=image(reset,images.button,x,y,w,h,2).node
        n:set_image_color(255,255,255,1)
        bind(n,key,allowed)
        return n
    end
    local restart=button('R',0,0,254,55)
    label(restart,'R   重开',55,0,106,55,20)
    image(restart,images.reset_arrow,165,14,28,28,2)
    local function active() return choosing() or currentStage=='fight' end
    local function action(key,x,w,allowed,size)
        local btn=button(key,x,55,w,36,allowed)
        local caption=label(btn,'',0,0,w,36,size or 14)
        return function(text,on)
            btn:set_visible(allowed())
            caption:set_text(text)
            if on then caption:set_text_color(255,210,122,255)
            else caption:set_text_color(224,233,248,255) end
        end
    end
    local move=action('M',0,54,function() return active() and mode~='work' end)
    local stop=action('S',54,54,active)
    local space=action('SPACE',108,84,function() return choosing() or currentStage=='fight' and not mode end)
    local construct=action('B',192,62,active)
    local finish=label(reset,'',0,55,254,36,17)
    finish:set_text_color(255,218,143,255)

    local function listVisible() return mode=='menu' or mode=='preview' or mode=='work' end
    local list=panel(image(root,images.panel,0,99,322,248,70,'right'),listVisible)
    list:set_visible(false)
    bind(list)
    local setDuration=shadow(list,62,195,198,42,19)
    local function adjust(key,x,mark,changeable)
        local btn=image(list,images.button,x,195,48,42,2).node
        local text=label(btn,mark,0,0,48,42,24)
        bind(btn,key,function() return listVisible() and changeable() end)
        return function()
            if changeable() then text:set_text_color(186,243,244,255)
            else text:set_text_color(103,117,122,255) end
        end
    end
    local decrease=adjust('TIME_DOWN',12,'−',function() return seconds>.5 end)
    local increase=adjust('TIME_UP',262,'+',function() return seconds<5 end)
    local title=label(list,'',0,152,322,40,17)
    local note=label(list,'',3,24,316,26,16)
    local guide=label(list,'',3,2,316,24,15)
    guide:set_text_color(187,222,230,255)
    local function option(kind,key,y,allowed)
        local spec=catalog[kind]
        local row=image(list,images.button,12,y,298,44,2).node
        bind(row,key,function() return listVisible() and mode~='work' and allowed() end)
        local entry=label(row,'',0,0,298,44,17)
        return function(wood,amount,current)
            local why=amount>=spec.max and '已建满' or wood<spec.cost and ('还差 %d 木'):format(spec.cost-wood)
            local selected=kind==current
            local cost=selected and mode=='work' and ('已扣 %d 木'):format(spec.cost)
                or why or ('%d 木料 · %g 秒'):format(spec.cost,seconds)
            row:set_image(selected and images.selected or images.button)
            if selected then entry:set_text_color(166,255,221,255)
            elseif why or mode=='work' then entry:set_text_color(161,172,180,255)
            else entry:set_text_color(239,244,252,255) end
            entry:set_text(('%s   %s     %s'):format(key,spec.name,cost))
            return not why
        end
    end
    local wallRow=option('wall','Q',51,function() return canWall end)
    local coreRow=option('core','E',107,function() return canCore end)
    local hintVisible=false
    local hint=panel(image(root,134223882,0,99,322,76,70,'right'),function() return hintVisible end)
    hint:set_image_color(95,122,138,255)
    hint:set_visible(false)
    bind(hint)
    local headline=label(hint,'',0,34,322,38,17)
    local help=label(hint,'',0,3,322,34,15)
    help:set_text_color(217,224,237,255)

    local function layout()
        local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        if not w or not h or w<=0 or h<=0 then w,h=1920,1080 end
        if w==windowW and h==windowH then return end
        windowW,windowH=w,h
        scale=math.min(1080/941,w*1080/h/1672)
        width,height=w*1080/h/scale,1080/scale
        for _,b in ipairs(nodes) do
            b.left=b.align=='center' and width/2+b.x or b.align=='right' and width-b.x-b.w or b.x
            b.bottom=b.top and height-b.y-b.h or b.y
            b.node:set_ui_size(b.w*scale,b.h*scale)
            b.node:set_pos(b.left*scale,b.bottom*scale)
            if b.font then b.node:set_font_size(math.floor(b.font*scale+.5)) end
        end
        updateFill()
    end
    layout()
    local function blocked()
        if y3.game.current_game_run_time()<=untilTime then return true end
        local x,y
        if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
            x,y=number(GameAPI.get_local_role_ui_x_per()),number(GameAPI.get_local_role_ui_y_per())
        end
        if (not x or not y) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
            x,y=player:get_mouse_ui_x_percent(),player:get_mouse_ui_y_percent()
        end
        if type(x)~='number' or type(y)~='number' then return false end
        layout()
        x,y=x*width,y*height
        for _,b in ipairs(regions) do
            if (not b.active or b.active()) and x>=b.left and x<=b.left+b.w
                and y>=b.bottom and y<=b.bottom+b.h then return true end
        end
        return false
    end
    local heroIcon,enemyIcon,maximum,oldControls
    local function actor(n,u,alive,old)
        local id=alive and u and u:is_exist() and u:get_icon()
        if id~=old then
            if id then n:set_image(id) end
            n:set_visible(not not id)
        end
        return id
    end
    local function paint(stage,order,selected,hp,bhp,aim,hunting,building,count,notice,wood,cores,kind,healing,hero,beast,stats)
        layout()
        -- 选中敌方时，底栏始终反映指令实际发往的英雄。
        heroIcon=actor(topHero,hero,hp>0,heroIcon)
        enemyIcon=actor(topEnemy,beast,bhp>0,enemyIcon)
        if hero and hero:is_exist() then
            local max=hero:get_attr('最大生命')
            if max>0 then maximum=math.ceil(max) end
            setPower(('%g'):format(hero:get_attr('物理攻击')))
            setName(hero:get_name())
        end
        if maximum then
            hp=math.max(0,math.min(hp,maximum))
            if hp/maximum~=hpFraction then hpFraction=hp/maximum; updateFill() end
            setHealth(('%d / %d'):format(hp,maximum))
        end
        local controls=table.concat({stage,order,tostring(aim),tostring(building),count,notice or '',wood,cores,kind or '',tostring(healing),
            stats.total,stats.alive,stats.lock or '',math.floor(stats.elapsed),stage=='prep' and math.ceil(stats.eta) or '',stats.first or '',stats.previous or '',
            stats.heal,stats.delay,stats.seconds,tostring(stats.panel)},'|')
        if controls==oldControls then return end
        oldControls=controls
        mode,currentStage,seconds=building,stage,stats.seconds
        progress(stage,stats,wood)
        move(aim and 'M 落点' or 'M 移动',aim or order=='move')
        stop(building and 'S 取消' or 'S 停止',order=='stop')
        space(stage=='ready' and (stats.delay==0 and '空格 放怪' or '空格 计时')
            or stage=='prep' and '空格 跳过' or '空格 攻击',choosing() or order=='attack')
        construct(building=='work' and 'B 取消' or building and 'B 收起' or 'B 建造',building)
        finish:set_visible(not active())
        finish:set_text(stage=='win' and '胜利' or '倒下')
        list:set_visible(listVisible())
        local line,tip
        if listVisible() then
            setDuration(('施工时长  %g 秒'):format(seconds))
            decrease()
            increase()
            title:set_text(('建造列表    木料 %d    墙 %d / %d'):format(wood,count,catalog.wall.max))
            canWall=wallRow(wood,count,kind)
            canCore=coreRow(wood,cores,kind)
            if building=='work' then
                note:set_text(notice or '走近施工')
                guide:set_text(stage=='fight' and '右键取消退木 · 再点怪攻击' or '右键、B 或 S 取消并退木')
            elseif aim then
                note:set_text('左键点地移动 · 保留建造列表')
                guide:set_text('再按 M 取消移动选点')
            elseif building=='preview' then
                note:set_text(notice or '绿色可建')
                local place=kind=='wall' and '左键落墙 · T 转向' or '左键放核心'
                guide:set_text(place..(stage=='fight' and ' · 右键点怪攻击' or ' · M 移动 · 右键取消'))
            else
                note:set_text(notice or '点选建筑，左键落位后扣木')
                guide:set_text(stage=='fight' and 'M 移动 · 右键点怪攻击' or 'M 移动 · 右键、B 或 S 收起')
            end
        elseif aim and active() then
            line,tip='左键选择移动落点','再按 M 取消'
        elseif active() and notice then
            line,tip=notice,'右键移动 · B 建造'
        elseif stage=='fight' and healing then
            line,tip='核心内 · 受伤后每秒回 '..catalog.core.heal,'右键点地移动 · 右键点敌人攻击'
        end
        hintVisible=line~=nil
        hint:set_visible(hintVisible)
        if line then headline:set_text(line); help:set_text(tip) end
    end
    return paint,blocked
end
