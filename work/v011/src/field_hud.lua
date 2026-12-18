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
    local mode,currentStage,canStart,canWall,canCore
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

    -- 只填顶栏两侧的空位，给头像和太阳各留一格。计时与首伤的起点不同。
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
        local urgent=stage=='prep' and stats.eta<=5
        if urgent then statusLabel:set_text_color(255,160,112,255)
        else statusLabel:set_text_color(197,225,239,255) end
        detailLabel:set_text_color(197,225,239,255)
        if stage=='ready' or stage=='prep' then
            setRight(('东侧来敌 · %d 只巨蝎'):format(stats.total))
            if stage=='ready' then
                setLeft('按 1 或 3 选数量')
                setDetail('空格开始 · F8 试玩调试')
                setStatus(stats.delay==0 and '开局立即入场' or ('开局 %g 秒后入场'):format(stats.delay))
            else
                setLeft(mode and '准备中 · B 取消' or '准备中 · B 建造')
                setDetail(previous and ('上局首次受击 %.2f 秒'):format(previous/100)
                    or mode and '右键或 S 也可取消' or '右键移动 · 试试用墙挡路')
                setStatus(('%d 秒后入场'):format(math.max(0,math.ceil(stats.eta))))
            end
            return
        end
        setRight(('剩余巨蝎  %d / %d'):format(stats.alive,stats.total))
        setStatus(('累计回血  %g'):format(stats.heal))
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
        local n=widget(reset,'空节点',x,y,w,h,2).node
        bind(n,key,allowed)
        return n
    end
    local restart=button('R',0,0,254,55)
    label(restart,'R   重开',55,0,106,55,20)
    image(restart,images.reset_arrow,165,14,28,28,2)
    local function active() return currentStage=='prep' or currentStage=='fight' end
    local function basic() return active() and not mode end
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
    local move=action('M',0,54,basic)
    local stop=action('S',54,54,active)
    local strike=action('SPACE',108,84,function() return currentStage=='fight' and not mode end)
    local construct=action('B',192,62,active)
    local start=action('SPACE',0,254,function() return canStart end,19)
    local finish=label(reset,'',0,55,254,36,17)
    finish:set_text_color(255,218,143,255)

    local function listVisible() return mode=='menu' end
    local list=panel(image(root,134223882,0,99,322,202,70,'right'),listVisible)
    list:set_image_color(95,122,138,255)
    list:set_visible(false)
    bind(list)
    local title=label(list,'',0,154,322,48,18)
    local note=label(list,'',0,0,322,48,15)
    local function option(kind,key,y,allowed)
        local spec=catalog[kind]
        local row=image(list,134228775,12,y,298,44,2).node
        bind(row,key,function() return listVisible() and allowed() end)
        local entry=label(row,'',0,0,298,44,17)
        return function(wood,amount)
            local why=amount>=spec.max and '已建满' or wood<spec.cost and ('还差 %d 木'):format(spec.cost-wood)
            local cost=why or ('%d 木料 · %g 秒'):format(spec.cost,spec.seconds)
            row:set_image_color(why and 80 or 124,why and 84 or 165,why and 92 or 173,255)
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
            stats.total,stats.alive,math.floor(stats.elapsed),stage=='prep' and math.ceil(stats.eta) or '',stats.first or '',stats.previous or '',
            stats.heal,stats.delay,stats.seconds,tostring(stats.panel)},'|')
        if controls==oldControls then return end
        oldControls=controls
        mode,currentStage,canStart=building,stage,stage=='ready'
        progress(stage,stats,wood)
        move(aim and 'M 落点' or 'M 移动',aim or order=='move')
        stop(building and 'S 取消' or 'S 停止',order=='stop')
        strike('空格 攻击',order=='attack')
        construct(building and 'B 取消' or 'B 建造',building)
        start('空格 开始',true)
        finish:set_visible(not active() and not canStart)
        finish:set_text(stage=='win' and '胜利' or '倒下')
        list:set_visible(listVisible())
        local line,tip
        if listVisible() then
            title:set_text(('建造列表      木料 %d'):format(wood))
            canWall=wallRow(wood,count)
            canCore=coreRow(wood,cores)
            note:set_text(notice or '选好后点地扣木 · 取消退回')
        elseif building=='preview' then
            line=notice or '绿色可建'
            tip='左键落位 · 右键取消'
            if kind=='wall' then
                tip='T 转向 · 左键扣 1 木 · 右键取消'
            elseif kind=='core' then tip='左键扣 2 木 · 每秒回血 '..catalog.core.heal end
        elseif building=='work' then
            line,tip=notice or '走近施工','已扣木 · 右键、B 或 S 取消退回'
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
