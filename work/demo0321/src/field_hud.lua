local catalog=require 'buildings'
-- 复用 CommandHUD 的首三格与原生透明按钮。图标取自原图 slot02 至 slot04。
local actions = {
    {icon='build',  image=134277596, key='M',     caption='移动'},
    {icon='move',   image=134240046, key='SPACE', caption='放出巨蝎'},
    {icon='attack', image=134255889, key='S',     caption='停止'},
}

return function(player, command)
    local function ui(path)
        return assert(y3.ui.get_ui(player, path), path)
    end
    y3.ui.set_prefab_ui_visible(player, true)
    ui('GameHUD'):set_visible(true)
    ui('GameHUD.mini_map'):set_visible(true)
    -- 保留原生技能绑定，将系统底栏移出画面。
    ui('GameHUD.main'):set_pos(921, -1200)
    for _, name in ipairs({'player_attr_list', 'hero_list', 'game_time', 'bag', 'store', 'tips_node'}) do
        ui('GameHUD.' .. name):set_visible(false)
    end
    ui('CommandHUD.compact'):set_visible(false)
    ui('CommandHUD.stock'):set_visible(false)

    local function show(path, hit)
        local node = ui('CommandHUD.block.' .. path)
        node:set_intercepts_operations(hit == true)
        node:set_visible(true)
        return node
    end
    local function place(path, x, y, w, h, hit)
        local node = show(path, hit)
        node:set_anchor(0, 0)
        node:set_ui_size(w, h)
        node:set_pos(x - w/2, y - h/2)
        return node
    end

    local block = ui('CommandHUD.block')
    block:set_visible(true)
    block:set_intercepts_operations(true)
    -- 原底栏从小地图的右边缘伸到屏幕右端。以两者宽度和计算中心。
    local screen = block:get_width() + ui('GameHUD.mini_map'):get_width()
    if screen < 920 then screen = 1920 end
    block:set_anchor(0, 0)
    block:set_ui_size(920, 162)
    block:set_pos((screen - 920) / 2, 0)
    show('band_bg'):set_image_color(160, 181, 195, 255)
    for _, name in ipairs({'wall','tower','enemy','title','heading','hint','detail'}) do
        ui('CommandHUD.block.' .. name):set_visible(false)
    end
    place('bezel', 83, 81, 150, 150)
    local hero = place('hero', 83, 86, 94, 94, true)
    hero:add_fast_event('左键-按下', function() command('F1') end)
    place('sword', 176, 81, 30, 30)
    local power = place('attack', 222, 81, 48, 34)
    power:set_font_size(24)
    power:set_text('36')

    -- 原网格为 538×222，首排中心位于 (65,187)、(201,187)、(337,187)。
    -- 仅移动网格，保持格子、图标和透明按钮的原始尺寸与锚点。
    local grid = show('commands')
    grid:set_anchor(0, 0)
    grid:set_pos(259, -79)
    for i=4,12 do
        ui(('CommandHUD.block.commands.slot%02d'):format(i)):set_visible(false)
    end
    local backgrounds, captions = {}, {}
    local function bind(i, action)
        local slot = ('commands.slot%02d.'):format(i)
        backgrounds[i] = show(slot .. 'cell_bg')
        show(slot .. action.icon):set_image(action.image)
        local key = show(slot .. 'key')
        key:set_font_size(15)
        key:set_text(action.key == 'SPACE' and '空格' or action.key)
        captions[i] = show(slot .. 'caption')
        captions[i]:set_text(action.caption)
        show(slot .. 'click', true):add_fast_event('左键-按下', function()
            command(action.key)
        end)
    end
    ui('CommandHUD.block.commands.slot01.wall'):set_visible(false)
    ui('CommandHUD.block.commands.slot02.tower'):set_visible(false)
    for i, action in ipairs(actions) do bind(i, action) end

    local health = place('health', 460, 38, 402, 32)
    local number = place('hp', 460, 38, 402, 32)
    health:set_max_progress_bar_value(160)
    -- 利用原底栏右侧留白，提示不占用战场点击。
    local function hint(y,size,r,g,b)
        local n=block:create_child('文本')
        n:set_anchor(.5,.5)
        n:set_ui_size(210,38)
        n:set_pos(789,y)
        n:set_z_order(55)
        n:set_text_alignment('中','中')
        n:set_text_color(r,g,b,255)
        n:set_font_size(size)
        n:set_intercepts_operations(false)
        n:set_visible(true)
        return n
    end
    local top=hint(121,21,243,209,146)
    local mid=hint(81,18,213,235,226)
    local low=hint(41,18,185,209,220)
    -- 建造列表只显示有物料、能实际执行的建筑。使用底栏预留区域。
    local mode,remaining
    local buildButton=block:create_child('图片')
    buildButton:set_anchor(.5,.5)
    buildButton:set_ui_size(198,48)
    buildButton:set_pos(789,121)
    buildButton:set_z_order(51)
    buildButton:set_image(134228775)
    buildButton:set_image_color(118,151,164,255)
    buildButton:set_intercepts_operations(true)
    buildButton:add_fast_event('左键-按下',function()
        if not mode or mode=='menu' then command('B') end
    end)
    local list=block:create_child('图片')
    list:set_anchor(0,0)
    list:set_pos(522,182)
    list:set_z_order(70)
    list:set_ui_size(398,250)
    list:set_image(134223882)
    list:set_image_color(95,122,138,255)
    list:set_intercepts_operations(true)
    list:set_visible(false)
    local function line(parent,text,x,y,w,size)
        local t=parent:create_child('文本')
        t:set_anchor(.5,.5)
        t:set_pos(x,y)
        t:set_ui_size(w,size+12)
        t:set_z_order(3)
        t:set_text_alignment('中','中')
        t:set_text_color(242,230,195,255)
        t:set_font_size(size)
        t:set_intercepts_operations(false)
        t:set_text(text)
        t:set_visible(true)
        return t
    end
    local titleLine=line(list,'建造',199,218,378,23)
    local function option(kind,key,y)
        local spec=catalog[kind]
        local row=list:create_child('图片')
        row:set_anchor(.5,.5)
        row:set_pos(199,y)
        row:set_ui_size(366,58)
        row:set_z_order(2)
        row:set_image(134228775)
        row:set_intercepts_operations(true)
        row:set_visible(true)
        row:add_fast_event('左键-按下',function() if mode=='menu' then command(key) end end)
        local entry=line(row,'',183,29,352,20)
        return function(wood,amount)
            local why=amount>=spec.max and '已建满' or wood<spec.cost and '木料不足'
            local cost=why or ('%d 木料 · %g 秒'):format(spec.cost,spec.seconds)
            row:set_image_color(why and 80 or 124,why and 84 or 165,why and 92 or 173,255)
            entry:set_text(('%s    %s      %s'):format(key,spec.name,cost))
        end
    end
    local wallRow=option('wall','Q',86)
    local coreRow=option('core','E',154)
    line(list,'核心回复生命   ·   藤墙阻挡来敌',199,28,380,18)
    local oldHint
    local lastHp, lastStage, lastOrder, lastAim
    return function(stage, order, selected, hp, bhp, aim, hunting,building,count,notice,wood,cores,kind,healing)
        local title,sub,bottom='B   建造','F7  试玩清单','F8  调试控制台'
        if building=='menu' then
            title,sub,bottom='B  收起列表',notice or ('木料剩余 '..wood..' / '..catalog.initialWood),'右键取消'
        elseif building=='preview' then
            title,sub,bottom='左键  落位',notice or '绿色可建','右键取消'
            if kind=='wall' and count==0 then bottom='T 转向 · 右键取消'
            elseif kind=='core' then bottom='范围 '..catalog.core.radius..' · 每秒 +'..catalog.core.heal end
        elseif building=='work' then
            title,sub,bottom='建造中',notice or '走近施工','S 或右键中断'
        elseif stage=='field' and wood<catalog.initialWood then
            title=wood>0 and 'B 建造 · 余 '..wood..' 木' or '木料已用完'
            sub='空格  放出巨蝎'
            bottom='F7 清单  ·  F8 镜头'
        elseif stage~='field' then
            title=stage=='fight' and (count>0 and '藤墙防线' or '空地交战') or 'R  再来一局'
        end
        if healing then title='核心范围  +'..catalog.core.heal..' / 秒' end
        if mode~=building or remaining~=wood or oldHint~=title..sub..bottom then
            mode,remaining=building,wood
            buildButton:set_visible(stage=='field' and (not building or building=='menu') and wood>0)
            list:set_visible(building=='menu')
            if building=='menu' then
                titleLine:set_text('建造列表      木料 '..remaining..' / '..catalog.initialWood)
                wallRow(wood,count)
                coreRow(wood,cores)
            end
            top:set_text(title)
            mid:set_text(sub)
            low:set_text(bottom)
            oldHint=title..sub..bottom
        end
        grid:set_visible(not building)
        -- 命令始终发给主角，查看敌人时仍显示主角属性。
        if hp ~= lastHp then
            lastHp = hp
            health:set_current_progress_bar_value(hp, 0)
            number:set_text(('%d / 160'):format(hp))
        end
        if stage == lastStage and order == lastOrder and aim == lastAim then return end
        lastStage, lastOrder, lastAim = stage, order, aim
        local finished = stage == 'win' or stage == 'loss'
        local label = stage == 'field' and '放出巨蝎' or '攻击'
        if finished then label = stage == 'win' and '胜利 · R 重开' or '倒下 · R 重开' end
        captions[1]:set_text(aim and '选择落点' or '移动')
        captions[2]:set_text(label)
        local active = {aim or order == 'move', order == 'attack', order == 'stop'}
        for i, bg in ipairs(backgrounds) do
            if finished then bg:set_image_color(120, 135, 143, 200)
            elseif active[i] then bg:set_image_color(255, 187, 100, 255)
            else bg:set_image_color(255, 255, 255, 255) end
        end
    end
end
