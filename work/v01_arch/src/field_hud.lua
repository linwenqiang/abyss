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
    local function bind(n,key,allowed,down)
        n:set_intercepts_operations(true)
        if n.add_local_event then
            n:add_local_event('左键-按下',function() consume();if down then down() end end)
            n:add_local_event('右键-按下',consume)
        end
        if key then
            n:add_fast_event('左键-按下',function()
                consume()
                if not allowed or allowed() then command(type(key)=='function' and key() or key) end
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
    -- 去掉 map_side（方案四极简轻框方形小地图）

    local top=panel(image(root,images.top,-362,0,724,48,50,'center',true))
    bind(top)
    image(top,images.sun,350,20,24,24,2)
    local topHero=image(top,nil,5,5,45,40,2).node
    local topEnemy=image(top,nil,454,5,45,40,2).node
    topHero:set_visible(false)
    topEnemy:set_visible(false)
    bind(topHero,'HERO')
    local function shortcut(x,key,title,w)
        local btn=panel(image(root,images.button,x,6,w,44,76,'right',true))
        bind(btn,key)
        local n=label(btn,title,0,0,w,44,18)
        return n
    end
    -- 右上角折叠态快捷细条：F8 调试 / F7 验收 + 物理拉开间距的 立即来敌 / 重开本局（无 R 键提示）
    shortcut(398,'F8','F8 调试',102)
    shortcut(290,'F7','F7 验收',102)
    shortcut(146,'INTERNAL_NEXT_WAVE','立即来敌',112)
    shortcut(8,'INTERNAL_RESET','重开本局',124)
    local stock=panel(image(root,images.button,160,8,202,119,56,'center'))
    bind(stock)
    local camp=label(stock,'活木 · 采木建墙',2,78,198,32,18)
    local setWood,woodLabel=shadow(stock,2,39,198,37,22)
    woodLabel:set_text_color(255,218,143,255)
    local setRate,rateLabel=shadow(stock,2,8,198,31,18)
    rateLabel:set_text_color(166,236,195,255)
    local function choosing() return currentStage=='ready' or currentStage=='prep' or currentStage=='rest' end
    local setTime=shadow(top,276,13,72,34,18)
    local setWave=shadow(top,376,13,86,34,17)
    local setLeft=shadow(top,56,24,216,24,17)
    local setDetail,detailLabel=shadow(top,56,2,216,22,16)
    local setRight=shadow(top,505,12,216,26,18)

    -- 中部提示仅为文字，不在地面新增透明面板。让指令、临时反馈和锁定原因各占一行。
    local prompts=widget(root,'空节点',-360,52,720,84,55,'center',true).node
    local setLock,lockLabel=shadow(prompts,0,56,720,28,18)
    lockLabel:set_text_color(255,214,144,255)
    local setOrder=shadow(prompts,0,28,720,28,19)
    local setNotice,noticeLabel=shadow(prompts,0,0,720,28,18)
    noticeLabel:set_text_color(150,240,228,255)
    local function secondsLeft(t) return math.max(0,math.ceil(t)) end
    local function progress(stage,stats,wood)
        local t=math.max(0,math.floor(stats.elapsed or 0))
        local wave=stats.wave or 1
        local totalWaves=stats.totalWaves or 3
        setTime(('%02d:%02d'):format(t//60,t%60))
        setWave(('第 %d/%d 波'):format(wave,totalWaves))
        setWood(('建材  %d'):format(wood or 0))
        local treeLeft=stats.woodStock
        setRate(treeLeft~=nil and (treeLeft>0 and ('活木 剩 %d/5'):format(treeLeft) or '活木 再生中') or '活木 5/5')
        camp:set_text(stats.heal and stats.heal>0 and ('营地 · 治疗 %d'):format(math.floor(stats.heal)) or 'V0.1 建材')
        local eta=stats.eta or stats.remaining
        if stage=='win' then
            setLeft('防线守住')
            setDetail('请在右上调试台重开')
            setRight(('波次 %d/%d'):format(wave,totalWaves))
        elseif stage=='lose' then
            setLeft('防线失守')
            setDetail('请在右上调试台重开')
            setRight(('波次 %d/%d'):format(wave,totalWaves))
        elseif stage=='rest' then
            setLeft('波间休整')
            setDetail(eta and ('倒计时 '..secondsLeft(eta)..' 秒') or '')
            setRight('东侧预警')
        elseif stage=='prep' or stage=='ready' then
            setLeft('准备中')
            setDetail(eta and ('倒计时 '..secondsLeft(eta)..' 秒') or '')
            setRight(('东侧预警 × %d'):format(stats.total or 1))
        else
            setLeft('余敌 '..(stats.alive or 0)..' 只')
            setDetail('第 '..wave..' 波交战中')
            setRight('东侧来敌')
        end
        local lock=stats.lock or ''
        setLock(stats.spawnPaused and (lock~='' and '已暂停刷怪 · '..lock or '已暂停刷怪') or lock)
    end

    local deck=panel(image(root,images.deck,-400,0,800,142,50,'center'))
    bind(deck)
    -- 沙盒当前没有可释放的技能或背包操作，战斗数据置于生命条正上方。
    local attributes=image(deck,images.button,183,61,364,66,3).node
    local heroFields={}
    for i,k in ipairs({3,4,6,7}) do
        heroFields[k]=shadow(attributes,2+180*((i-1)%2),i<=2 and 32 or 1,180,31,18)
    end
    -- 矩形裁切须在地图里预设。旧地图没有裁切节点时保持数值和交互。
    local function clip(id,x,y,w,h)
        local ok,n=pcall(y3.ui.get_ui,player,'CommandHUD.'..id)
        if not ok or not n then return end
        place(n,x-400,y,w,h,'center')
        n:set_z_order(51)
        n:set_intercepts_operations(false)
        return n
    end
    local face=clip('portrait_clip',35,2,140,124)
    local portrait=face and image(face,images.portrait,0,-8,140,140,1).node
        or image(deck,images.portrait,35,2,140,124,1).node
    bind(portrait,'HERO')

    local setName,name=shadow(deck,35,126,140,22,16)
    name:set_text_color(182,229,254,255)
    image(deck,images.health_frame,185,32,360,24,1)
    local bar=clip('hp_clip',187,34,356,20)
    local fill=image(bar or deck,images.health_fill,bar and 0 or 187,bar and 0 or 34,356,20,2).node
    local meter=widget(root,'空节点',-215,32,360,24,52,'center').node
    local setHealth=shadow(meter,0,0,360,24,16)
    local function updateFill()
        -- 左侧固定，分数为 0 时隐藏，避免部分渲染器把宽度 0 还原成原图宽。
        local target=bar or fill
        target:set_visible(hpFraction>0)
        if hpFraction>0 then target:set_ui_size(356*scale*hpFraction,20*scale) end
    end

    -- 选择详情不替换受控英雄的血条。指令和说明与地面输入使用同一组热区。
    local inspecting=false
    local strip=panel(image(root,images.button,-400,144,800,68,60,'center'),function() return inspecting end)
    bind(strip)
    local fields={}
    for i=1,8 do
        local draw,n=shadow(strip,5+(i-1)%4*198,i<=4 and 33 or 3,196,30,i<=4 and 20 or 18)
        if i==1 then n:set_text_color(255,218,143,255)
        elseif i==5 then n:set_text_color(152,236,213,255) end
        fields[i]=draw
    end
    local pad=panel(image(root,images.button,6,4,414,208,65,'right'))
    bind(pad)
    local tip=shadow(pad,4,168,406,36,18)
    local cells={}
    local hover,tipText
    local function explain()
        local c=hover and cells[hover]
        tip(c and c.key and c.help or tipText or '')
    end
    for i=1,6 do
        local c={}
        cells[i]=c
        local n=image(pad,images.button,9+133*((i-1)%3),i<=3 and 89 or 10,129,75,2).node
        c.btn=n
        c.title=label(n,'',2,25,125,41,21)
        c.keycap=label(n,'',3,3,123,27,17)
        c.keycap:set_text_color(255,216,136,255)
        bind(n,function() return c.key end,function() return c.key~=nil end,function() c.down=true;c.look() end)
        local function look()
            n:set_image(c.down and images.button_down or hover==i and images.button_hover or c.active and images.selected or images.button)
        end
        c.look=look
        if n.add_local_event then
            n:add_local_event('鼠标-移入',function() hover=i;look();explain() end)
            n:add_local_event('鼠标-移出',function() if hover==i then hover=nil end;c.down=false;look();explain() end)
            n:add_local_event('左键-抬起',function() c.down=false;look() end)
        end
    end
    local function slot(i,key,title,hot,help,lit,dim)
        local c=cells[i]
        if c.key~=key then c.down=false end
        c.key,c.help,c.active=key,help,lit
        c.btn:set_visible(key~=nil)
        if not key then return end
        c.title:set_text(title)
        c.title:set_text_color(dim and 190 or 241,dim and 157 or 248,dim and 148 or 251,255)
        c.keycap:set_text(hot)
        c.look()
    end
    local plans={{'wall','Q','封锁通道（3×3）'}}
    local function listVisible() return mode=='menu' or mode=='preview' or mode=='work' end
    local actions=panel(image(root,images.button,6,216,414,46,65,'right'),listVisible)
    bind(actions)
    local function extra(x,k)
        local n=image(actions,images.button,x,2,132,42,2).node
        local text=label(n,'',0,0,132,42,18)
        bind(n,k)
        return function(str) n:set_visible(str~=nil);text:set_text(str or '') end
    end
    local leave=extra(5,'B')
    local turn=extra(141,'T')
    local walk=extra(277,'M')
    local function commands(stage,order,selected,aim,kind,stats,wood)
        actions:set_visible(not not listVisible())
        if listVisible() then
            local work=mode=='work'
            leave(work and '撤单退木' or '收起 B')
            turn(kind=='wall' and mode=='preview' and '旋转 T' or nil)
            walk(not work and (aim and '取消移动 M' or '移动 M') or nil)
            tipText=work and '施工中 · 右键撤单退木' or aim and '左键移动 · 保留建造栏'
                or mode=='preview' and '左键落位预扣 · T 转向 · 右键撤预览' or '1 工事 · 选藤木墙 [Q]'
            for i,row in ipairs(plans) do
                local id,k,desc=table.unpack(row)
                local a=catalog[id]
                local price=a.cost
                local duration=a.seconds
                local ok,why=wall.canBuild(id)
                local help=why or ('%s · %g秒 · %d/%d'):format(desc,duration,wall.count(id),a.max)
                if work then help='施工中，按右键撤单全额退木' end
                slot(i,k,a.name,k..'  '..price..' 木',help,kind==id,work or not ok)
            end
            for i=2,6 do slot(i) end
        elseif stage=='win' or stage=='lose' then
            tipText=stage=='win' and '防线守住 · 请在右上调试台重开' or '防线失守 · 请在右上调试台重开'
            slot(1,'INTERNAL_RESET','重开本局','调试台','清空本局重新开始')
            for i=2,6 do slot(i) end
        else
            tipText=aim and '右键取消指令' or order=='gather' and '采集中 · 右键移动打断'
                or order=='attack' and (stats.lock or '攻击中') or order=='move' and '移动中 · S 停止'
                or order=='stop' and '已停止' or '英雄指令'
            slot(1,'M','移动','M','左键指定移动位置',aim==true or order=='move')
            slot(2,'S','停止','S','停止移动、攻击或采集',order=='stop')
            slot(3,'B','建造','B','打开工事建造栏',false)
            slot(4,'Q','藤木墙','Q  1木','直接进入藤木墙落点预览',false,not wall.canBuild('wall'))
            if choosing() then
                slot(5,'INTERNAL_NEXT_WAVE','立即来敌','调试','跳过准备/休整倒计时',false,false)
            else
                slot(5,'SPACE','攻击','空格','攻击选中或最近的敌人',order=='attack')
            end
            if selected=='hero' then slot(6,'F8','调试台','F8','镜头、参数与对局调试')
            else slot(6,'HERO','选回英雄','F1','查看建筑者属性') end
        end
        explain()
    end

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

            setName(hero:get_name())
        end
        if maximum then
            hp=math.max(0,math.min(hp,maximum))
            if hp/maximum~=hpFraction then hpFraction=hp/maximum; updateFill() end
            setHealth(('%d / %d'):format(hp,maximum))
        end
        mode,currentStage=building,stage
        inspecting=selected~='hero' and hp>0
        strip:set_visible(inspecting)
        if inspecting then for i,draw in ipairs(fields) do draw(stats.card[i] or '') end end
        local heroData=stats.heroCard or stats.card or {}
        for k,draw in pairs(heroFields) do draw(heroData[k] or '') end
        local controls=table.concat({stage,order,selected,tostring(aim),tostring(building),notice or '',wood,kind or '',tostring(healing),
            stats.total or 1,stats.alive or 0,math.floor(stats.elapsed or 0),stats.delay or 0,stats.heal or 0,stats.wave or 1,
            stats.eta and secondsLeft(stats.eta) or '',stats.woodStock or 0,tostring(stats.spawnPaused)},'|')
        if controls==oldControls then return end
        oldControls=controls
        progress(stage,stats,wood)
        commands(stage,order,selected,aim,kind,stats,wood)
        local instruction
        if stats.confirmExit then instruction='再次点击确认退出，Esc 取消'
        elseif aim=='gather' then instruction='请选择活木'
        elseif aim=='strike' then instruction='请选择敌人'
        elseif aim then instruction='请选择移动落点'
        end
        setOrder(instruction or '')
        setNotice(notice and notice~=instruction and notice or '')
    end
    return paint,blocked
end
