-- 沿用工程中现有头像和命令图标，四个命令共用键盘与按钮回调。
return function(player,command)
    y3.ui.set_prefab_ui_visible(player,true)
    for _,id in ipairs({'GameHUD','CommandHUD.compact','CommandHUD.stock'}) do
        local n=y3.ui.get_ui(player,id)
        if n then n:set_visible(false) end
    end
    local nodes={}
    local function get(path,hit)
        if not nodes[path] then
            local n=assert(y3.ui.get_ui(player,'CommandHUD.block'..(path=='' and '' or '.'..path)),path)
            n:set_intercepts_operations(hit==true)
            nodes[path]=n
        end
        return nodes[path]
    end
    local block=get('',true)
    block:set_visible(true)
    -- 整条面板左右锚定。沿用编辑器的边距，手设 x 会移动左边界。
    get('band_bg'):set_visible(true)
    for _,k in ipairs({'wall','tower','enemy'}) do get(k):set_visible(false) end
    for _,k in ipairs({'hero','bezel','sword','health','hp','attack','title','heading','hint','detail','commands'}) do
        get(k):set_visible(true)
    end
    -- 复用原图已验证的首行，其余八个位置留空，不改变网格尺寸、边距或布局。
    for i=5,12 do get(('commands.slot%02d'):format(i)):set_visible(false) end
    local actions={{'back','R','重开'},{'move','M','移动'},{'attack','SPACE','放出巨蝎'},{'stop','S','停下'}}
    local function bind(i,a)
        local base=('commands.slot%02d.'):format(i)
        local function slot(s,hit) return get(base..s,hit) end
        if i==1 then slot('wall'):set_visible(false) end
        if i==2 then slot('tower'):set_visible(false) end
        local icon=slot(i==1 and 'build' or a[1])
        if i==1 then icon:set_image(134231491) end
        icon:set_visible(true)
        for _,name in ipairs({'cell_bg','click'}) do
            local n=slot(name,name=='click')
            n:set_visible(true)
            -- 背景与透明按钮四边贴合，随单元格拉伸。
        end
        local key=slot('key')
        key:set_visible(true)
        key:set_text(a[2]=='SPACE' and '空格' or a[2])
        key:set_font_size(15)
        local label=slot('caption')
        label:set_visible(true)
        label:set_text(a[3])
        slot('click',true):add_fast_event('左键-按下',function() command(a[2]) end)
    end
    for i,a in ipairs(actions) do bind(i,a) end
    local last
    return function(stage,order,selected,hp,bhp,aim,hunting)
        local sig=table.concat({stage,order,selected,hp,bhp,tostring(aim),tostring(hunting)},'/')
        if last==sig then return end
        last=sig
        local mon=selected=='enemy'
        local max=mon and 162 or 160
        local cur=mon and bhp or hp
        get('hero'):set_visible(not mon)
        get('enemy'):set_visible(mon)
        get('title'):set_text(mon and '巨蝎  ·  敌对' or '下潜者')
        get('attack'):set_text(mon and '攻击力   18' or '攻击力   36')
        get('health'):set_max_progress_bar_value(max)
        get('health'):set_current_progress_bar_value(cur,0)
        get('hp'):set_text(('%d  /  %d'):format(cur,max))
        local finished=stage=='win' or stage=='loss'
        local title,hint,detail='来自深渊  ·  训练场','右键点地移动，左键查看单位','准备好后，按空格放出巨蝎'
        if stage=='fight' then
            title=order=='attack' and '锁定巨蝎' or (hunting and '巨蝎正在追击' or '巨蝎出现了')
            hint='右键身体或钳子进攻，点地撤离'
            detail=('下潜者   %d      /      巨蝎   %d'):format(hp,bhp)
        end
        if order=='stop' then title='已停下   ·   暂停自动反击' end
        if aim then title='选择落点'; hint='左键点地移动，再按 M 取消' end
        if finished then
            title=stage=='win' and '巨蝎已击倒' or '下潜者已倒下'
            hint='按 R 回到空地'
            detail='来自深渊  ·  训练场'
        end
        get('heading'):set_text(title)
        get('hint'):set_text(hint)
        get('detail'):set_text(detail)
        get('commands.slot03.caption'):set_text(stage=='field' and '放出巨蝎' or '进攻')
        for i=1,4 do
            local bright=(i==1 and finished) or (i==2 and aim) or (i==3 and not finished and (stage=='field' or order=='attack')) or (i==4 and order=='stop')
            local bg=get(('commands.slot%02d.cell_bg'):format(i))
            if bright then bg:set_image_color(255,187,100,255)
            elseif finished then bg:set_image_color(110,128,128,160)
            else bg:set_image_color(255,255,255,255) end
        end
    end
end
