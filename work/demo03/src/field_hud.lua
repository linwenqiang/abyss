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
    local oldHint
    local lastHp, lastStage, lastOrder, lastAim
    return function(stage, order, selected, hp, bhp, aim, hunting,building,placed,notice)
        local title=building and '左键  建墙' or stage=='field' and 'B  放置藤墙'
            or stage=='fight' and (placed and '藤墙防线' or '空地交战') or 'R  再来一局'
        local sub=building and (notice or '绿色可建 · 右键取消') or '按住 F1 跟随'
        local bottom=building and '建好即来敌' or 'F8  镜头设置'
        if oldHint~=title..sub..bottom then
            top:set_text(title)
            mid:set_text(sub)
            low:set_text(bottom)
            oldHint=title..sub..bottom
        end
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
