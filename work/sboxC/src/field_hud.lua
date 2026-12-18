local catalog = require 'buildings'
local images = require 'ui_images'
local wall = require 'wall'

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
    local mode,currentStage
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

    -- 入口固定在左上，右侧资源独占一块，木材不受旧版中央窄格限制。
    local function shortcut(x,key,title)
        local btn=panel(image(root,images.button,x,5,110,38,10,nil,true))
        bind(btn,key)
        label(btn,title,0,0,110,38,17)
    end
    shortcut(92,'F7','F7 记录')
    shortcut(208,'F8','F8 对象')
    local stock=panel(image(root,images.button,10,4,390,42,10,'right',true))
    bind(stock)
    local setWood,woodLabel=shadow(stock,4,0,210,42,19)
    woodLabel:set_text_color(255,218,143,255)
    local setRate,rateLabel=shadow(stock,214,0,172,42,17)
    rateLabel:set_text_color(166,236,195,255)
    local function choosing() return currentStage=='ready' end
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

    local setTime=shadow(top,276,13,72,34,18)
    local setWave=shadow(top,376,13,72,34,17)
    local setLeft=shadow(top,56,24,216,24,17)
    local setDetail,detailLabel=shadow(top,56,2,216,22,16)
    local setRight=shadow(top,505,24,216,24,18)
    local setStatus,statusLabel=shadow(top,505,2,216,22,16)
    statusLabel:set_text_color(197,225,239,255)
    -- 中部提示仅为文字，不在地面新增透明面板。让指令、临时反馈和锁定原因各占一行。
    local prompts=widget(root,'空节点',-360,52,720,84,15,'center',true).node
    local setLock,lockLabel=shadow(prompts,0,56,720,28,18)
    lockLabel:set_text_color(255,214,144,255)
    local setOrder=shadow(prompts,0,28,720,28,19)
    local setNotice,noticeLabel=shadow(prompts,0,0,720,28,18)
    noticeLabel:set_text_color(150,240,228,255)
    local function secondsLeft(t) return math.max(0,math.ceil(t)) end
    local function progress(stage,stats,wood)
        local t=math.max(0,math.floor(stats.elapsed or 0))
        setTime(('%02d:%02d'):format(t//60,t%60))
        setWave(('第%d波'):format(stats.wave or 1))
        setWood(('木材  %d'):format(wood))
        local rate=math.floor((stats.woodRate or 0)*10+.5)/10
        setRate(('自动 +%g 木/分'):format(rate))
        for _,update in ipairs(counts) do update(stats.total) end
        local enemy=stats.enemy or '来敌'
        local eta=stats.remaining
        detailLabel:set_text_color(197,225,239,255)
        if choosing() then
            setRight('')
            setStatus('')
            setLeft(('%s×%d  1-5 改数量'):format(enemy,stats.total))
            if eta then
                setDetail(('%d 秒后入场 · 空格跳过'):format(secondsLeft(eta)))
                if eta<=5 then detailLabel:set_text_color(255,160,112,255) end
            else
                setDetail(stats.delay>0 and ('空格开始 · 等待 %g 秒'):format(stats.delay) or '空格开始 · 立即入场')
            end
        elseif stage=='fight' then
            setLeft(('存活  %d 只'):format(stats.alive))
            setDetail(stats.next and ('下一波还有 %d 秒'):format(secondsLeft(stats.next)) or '右键点怪切换目标')
            setRight(enemy)
            setStatus(('累计回血  %g'):format(stats.heal or 0))
        else
            setLeft('英雄倒下')
            setDetail('R 重开')
            setRight(('存活  %d 只'):format(stats.alive))
            setStatus(enemy)
        end
        local lock=stats.lock or ''
        setLock(stats.pause and (lock~='' and '已暂停出怪 · '..lock or '已暂停出怪') or lock)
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
    local space=action('SPACE',108,84,active)
    local construct=action('B',192,62,active)
    local finish=label(reset,'',0,55,254,36,17)
    finish:set_text_color(255,218,143,255)

    -- 最窄布局下底栏右侧还剩 436，菜单、底板与地面保留独立命中区域。
    local function listVisible() return active() and (mode=='menu' or mode=='preview' or mode=='work') end
    local function canChoose() return listVisible() and mode~='work' end
    local list=panel(image(root,images.panel,0,99,388,452,70,'right'),listVisible)
    list:set_visible(false)
    bind(list)
    local setTitle=shadow(list,8,402,372,48,19)
    local setGuide,guide=shadow(list,4,26,380,24,16)
    guide:set_text_color(187,222,230,255)
    local setTip=shadow(list,4,2,380,22,15)
    local rows={}
    local function option(kind,key,purpose)
        local spec=catalog[kind]
        local row=image(list,images.button,10,346-58*#rows,368,54,2).node
        bind(row,key,canChoose)
        local hot=label(row,key,4,0,42,54,22)
        hot:set_text_color(255,218,143,255)
        local title=label(row,spec.name,48,26,166,26,18)
        local effect=label(row,purpose,48,2,166,24,15)
        title:set_text_alignment('左','中')
        effect:set_text_alignment('左','中')
        effect:set_text_color(187,222,230,255)
        local cost=label(row,'',215,26,146,26,17)
        local state=label(row,'',215,2,146,24,15)
        local previous
        rows[#rows+1]=function(wood,current)
            local used=wall.count(kind)
            local price=catalog.free and 0 or spec.cost
            local duration=catalog.instant and 0 or spec.seconds
            local selected=current==kind and mode~='menu'
            local status=selected and mode=='work' and '施工中'
                or used>=spec.max and '已建满'
                or price>wood and ('差 %d 木'):format(price-wood)
            local stamp=table.concat({used,spec.max,price,duration,tostring(selected),status or ''},'|')
            if stamp==previous then return end
            previous=stamp
            row:set_image(selected and images.selected or images.button)
            if selected then title:set_text_color(166,255,221,255)
            else title:set_text_color(239,244,252,255) end
            local fee=price==0 and '免费' or ('%d 木'):format(price)
            local time=duration==0 and '即建' or ('%g 秒'):format(duration)
            cost:set_text(fee..' · '..time)
            state:set_text(status or ('%d / %d'):format(used,spec.max))
            if status and status~='施工中' then state:set_text_color(255,161,128,255)
            else state:set_text_color(166,236,195,255) end
        end
    end
    option('wall','Q','挡路迫使敌人绕行')
    option('core','W','附近持续回血')
    option('station','E','靠活木自动采集')
    option('tower','D','远程单体射击')
    option('trap','G','群体减速与伤害')
    option('burst','V','范围攻击多名敌人')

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
        enemyIcon=actor(topEnemy,beast,stage~='ready' and bhp>0,enemyIcon)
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
        mode,currentStage=building,stage
        if listVisible() then
            for _,row in ipairs(rows) do row(wood,kind) end
        end
        local controls=table.concat({stage,order,tostring(aim),tostring(building),notice or '',wood,kind or '',tostring(healing),
            stats.total,stats.alive,math.floor(stats.elapsed or 0),stats.delay,stats.heal or 0,stats.wave or 1,stats.enemy or '',
            stats.remaining and secondsLeft(stats.remaining) or '',stats.next and secondsLeft(stats.next) or '',
            stats.lock or '',stats.orderText or '',stats.queue or 0,stats.woodRate or 0,tostring(stats.pause)},'|')
        if controls==oldControls then return end
        oldControls=controls
        progress(stage,stats,wood)
        move(aim and 'M 落点' or 'M 移动',aim or order=='move')
        stop(building and 'S 取消' or 'S 停止',order=='stop')
        space(choosing() and (stats.remaining and '空格 跳过' or '空格 开始') or '空格 攻击',choosing() or order=='attack')
        construct(building=='work' and 'B 取消' or building and 'B 收起' or 'B 建造',building)
        finish:set_visible(not active())
        finish:set_text('英雄倒下')
        list:set_visible(listVisible())
        if listVisible() then
            setTitle(('建造     木材 %d     队列 %d'):format(wood,stats.queue or 0))
            if aim then
                setGuide('左键点地移动 · 再按 M 取消')
            elseif mode=='work' then
                setGuide('Shift + 左键追加同种建筑')
            elseif mode=='preview' then
                setGuide(kind=='wall' and '左键放置 · T 转向 · Shift 排队' or '左键放置 · Shift 排队')
            else
                setGuide('点击建筑或按快捷键选择')
            end
            setTip(mode=='work' and '右键取消施工' or '右键取消 · B 收起')
        end
        local instruction=stats.orderText
        if not instruction or instruction=='' then
            if aim then instruction='左键选择移动落点 · 再按 M 取消'
            elseif choosing() and not stats.remaining and not building then instruction='右键西侧活木采集 → B 建造 → 空格开始'
            elseif healing and active() then instruction='治疗核心范围内'
            end
        end
        setOrder(instruction or '')
        setNotice(notice and notice~=instruction and notice or '')
    end
    return paint,blocked
end
