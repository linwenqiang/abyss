-- V0.1 标准试玩调试台（2 页收口：对局调试 / 镜头与窗口）。
-- 已按制作人拍板废弃「验收清单 F7（通过/未通过）」勾选页。
-- 所有位置相对左上角，以同一比例换算到 CommandHUD 的左下原点，默认锚定右上区避免遮挡左下小地图与右下建造栏。
local M = { open = false, page = 'tune', collapsed = false, captured = false }
local images = require 'ui_images'
local tune = require 'tune'

local player, action, mouse, window, bg
local nodes, tabs, ticks, tracks, trial = {}, {}, {}, {}, {}
local iconFold, iconSaved, feedback, undo, undoIcon, undoLabel
local speedLabel, speedHit, rail, edge, follow, diagnostic, display, help, phaseLabel, go
local camera, readback, message, saved, low, high, canUndo
local edit, drag, hover, finished
local blockUntil = -1
local left, top, scale, screen, bodyH
local PANEL_W, PANEL_H, HEAD_H = 496, 420, 48

local bright = { 242, 246, 250 }
local dim    = { 189, 202, 211 }
local off    = { 121, 136, 142 }
local green  = { 166, 236, 128 }
local amber  = { 255, 196, 130 }
local cyan   = { 125, 231, 232 }

local function now() return y3.game.current_game_run_time() end
local function clamp(v, l, h) return math.max(l, math.min(v, h)) end
local function consume() blockUntil = now() + .09 end

local function texture(o, name)
    if o.image == name then return end
    o.n:set_image(assert(images[name], name))
    o.image = name
end

local function label(o, str, color)
    str = tostring(str or '')
    if str ~= o.str then
        o.str = str
        o.n:set_text(str)
        if o.shadow then o.shadow:set_text(str) end
    end
    if color and color ~= o.color then
        o.color = color
        o.n:set_text_color(color[1], color[2], color[3], 255)
    end
end

local function visible(o, v)
    if o.visible ~= v then
        o.n:set_visible(v)
        if o.shadow then o.shadow:set_visible(v) end
        o.visible = v
    end
end

local function layoutNode(o)
    o.n:set_ui_size(o.w * scale, o.h * scale)
    o.n:set_pos((o.x + o.w / 2) * scale, (bodyH - o.y - o.h / 2) * scale)
    if o.size then
        local px = math.max(1, math.floor(o.size * scale + .5))
        o.n:set_font_size(px)
        if o.shadow then
            o.shadow:set_ui_size(o.w * scale, o.h * scale)
            o.shadow:set_pos((o.x + o.w / 2 + 1) * scale, (bodyH - o.y - o.h / 2 - 1) * scale)
            o.shadow:set_font_size(px)
        end
    end
end

local function box(o, x, y, w, h)
    if o.x == x and o.y == y and o.w == w and o.h == h then return end
    o.x, o.y, o.w, o.h = x, y, w, h
    layoutNode(o)
end

local function move(x, y)
    local maxW = math.max(0, screen - PANEL_W * scale)
    left = clamp(x, 0, maxW)
    -- 顶部保留快捷栏，底部严格高于右下建造栏（232+14 基准）
    local minTop = 58 * scale
    local maxTop = math.max(minTop, 1080 - 290 - bodyH * scale)
    top = clamp(y, minTop, maxTop)
    bg:set_pos(left, 1080 - top - bodyH * scale)
end

local function layout(ww, wh)
    local width = ww and wh and ww > 0 and wh > 0 and ww * 1080 / wh or screen or 1920
    local height = M.collapsed and HEAD_H or PANEL_H
    if width == screen and bodyH == height then return end
    local s = math.min(1080 / 942, width / 596)
    local x = left and (left / scale) or (width / s - PANEL_W - 14)
    local y = top and (top / scale) or 96
    screen, bodyH, scale = width, height, s
    bg:set_image(M.collapsed and images.header or images.panel)
    bg:set_image_color(255, 255, 255, 224)
    bg:set_ui_size(PANEL_W * scale, height * scale)
    move(x * scale, y * scale)
    for _, o in ipairs(nodes) do layoutNode(o) end
end

local function localPoint(mx, my)
    if mx and my then return (mx * screen - left) / scale, ((1 - my) * 1080 - top) / scale end
end

local function inside(o, x, y)
    return x and y and x >= o.x and x <= o.x + o.w and y >= o.y and y <= o.y + o.h
end

function M.blocked(mx, my, ww, wh)
    if M.captured or now() <= blockUntil then return true end
    if not M.open then return false end
    layout(ww, wh)
    local x, y = localPoint(mx, my)
    if not x then return hover ~= nil end
    return x >= 0 and x <= PANEL_W and y >= 0 and y <= bodyH
end

local function node(kind, page, x, y, w, h, z)
    local n = bg:create_child(kind)
    n:set_anchor(.5, .5)
    n:set_intercepts_operations(false)
    n:set_z_order(z or 2)
    n:set_visible(false)
    local o = { n = n, page = page, x = x, y = y, w = w, h = h, visible = false }
    nodes[#nodes + 1] = o
    return o
end

local function image(page, name, x, y, w, h, z)
    local o = node('图片', page, x, y, w, h, z or 2)
    texture(o, name)
    return o
end

local function icon(page, name, x, y)
    return image(page, 'icon_' .. name, x - 14, y - 14, 28, 28, 4)
end

local function text(page, str, x, y, w, size, color, center)
    local o = node('文本', page, x, y - size / 2 - 4, w, size + 8, 12)
    o.size = size
    local sh = bg:create_child('文本')
    sh:set_anchor(.5, .5)
    sh:set_intercepts_operations(false)
    sh:set_z_order(11)
    sh:set_visible(false)
    sh:set_text_color(0, 0, 0, 220)
    sh:set_text_alignment(center and '中' or '左', '中')
    o.shadow = sh
    o.n:set_text_alignment(center and '中' or '左', '中')
    label(o, str, color or bright)
    return o
end

local function buttonState(o)
    if not o or not o.button then return end
    if o.disabled then
        texture(o, 'button')
        o.n:set_image_color(255, 255, 255, 115)
        if o.title then label(o.title, o.name, off) end
        return
    end
    o.n:set_image_color(255, 255, 255, 255)
    local active = (drag and drag.hit == o and not drag.moved)
    local hov = (hover == o)
    texture(o, active and 'button_down' or hov and 'button_hover' or 'button')
    if o.title then label(o.title, o.name, hov and cyan or bright) end
end

local function hoverAt(o)
    if hover == o then return end
    local prev = hover
    hover = o
    buttonState(prev)
    buttonState(o)
end

local function visit()
    hoverAt(nil)
    if M.page ~= 'tune' and M.page ~= 'camera' then M.page = 'tune' end
    layout(window())
    for _, o in ipairs(nodes) do
        visible(o, o.page == 'header' or (not M.collapsed and (o.page == 'all' or o.page == M.page)))
    end
    texture(iconFold, M.collapsed and 'icon_expand' or 'icon_collapse')
    for page, selected in pairs(tabs) do
        visible(selected, not M.collapsed and page == M.page)
    end
end

local function status(str, ok)
    visible(iconSaved, ok == true)
    label(feedback, str or '', ok == true and green or ok == false and amber or dim)
end

local phaseNames = {
    ready = '准备中', prep = '准备中', rest = '波间休整',
    fight = '交战中', win = '防线守住', lose = '防线失守',
}
local function refreshTrial()
    local dbg = _G.AbyssV01Debug and _G.AbyssV01Debug.state and _G.AbyssV01Debug.state() or nil
    if dbg then
        local stageName = dbg.spawnPaused and '已暂停刷怪' or (phaseNames[dbg.stage] or '准备中')
        local txt = ('第 %d/%d 波 · %s · 建材 %d'):format(
            dbg.wave or 1, dbg.totalWaves or 3, stageName, dbg.wood or 0
        )
        label(phaseLabel, txt, cyan)
    else
        label(phaseLabel, '对局状态就绪', dim)
    end
    for key, row in pairs(trial) do
        local values, selected = tune.scale(key)
        if drag and drag.track == key and drag.last then selected = drag.last end
        selected = clamp(selected or 1, 1, #values)
        label(row.value, tostring(values[selected]) .. ' 秒', cyan)
        for i, mark in ipairs(row) do
            local active = (selected == i)
            local d = active and 24 or 12
            box(mark.dot, mark.x - d / 2, row.y - d / 2, d, d)
            texture(mark.dot, active and 'tick_active' or 'tick')
            label(mark.title, tostring(values[i]), active and bright or dim)
        end
    end
end

local function refresh()
    if not M.open or not camera then return end
    if M.page == 'tune' then
        if drag and drag.track then status('松开生效 · Esc 取消')
        else status(tune.feedback()) end
    elseif edit then
        status('回车确认 · Esc 取消')
    elseif drag and drag.track then
        status('预览中 · Esc 取消')
    else
        status(message, saved)
    end
    if M.collapsed then return end
    local undoable = (M.page == 'tune') and tune.canUndo() or canUndo
    label(undoLabel, '撤销', undoable and dim or off)
    undoIcon.n:set_image_color(255, 255, 255, undoable and 255 or 100)
    visible(undo, undoable)
    if M.page == 'tune' then
        refreshTrial()
    else
        local enabled = camera.edge == 1
        texture(edge, enabled and 'switch_on' or 'switch_off')
        texture(follow, camera.follow == 1 and 'switch_on' or 'switch_off')
        label(speedLabel, '推边速度', enabled and bright or off)
        visible(speedHit, enabled)
        local alpha = enabled and 255 or 95
        rail.n:set_image_color(255, 255, 255, alpha)
        for i, t in ipairs(ticks) do
            local active = camera.speed == i - 1
            local side = active and 24 or 12
            box(t.dot, t.x - side / 2, 184 - side / 2, side, side)
            texture(t.dot, active and 'tick_active' or 'tick')
            t.dot.n:set_image_color(255, 255, 255, alpha)
            label(t.title, t.name, enabled and (active and bright or dim) or off)
        end
        for key, t in pairs(tracks) do
            local f = key == 'distance' and (camera.distance - low) / math.max(1, high - low) or camera.center_ms / 600
            local offset = clamp(f, 0, 1) * t.w
            visible(t.fill, offset > 0)
            if offset > 0 then box(t.fill, t.x, t.y - 5, math.min(t.w, offset + 2), 10) end
            box(t.knob, t.x + offset - t.d / 2, t.y - t.d / 2, t.d, t.d)
            local typing = edit and edit.key == key
            local value = key == 'distance' and tostring(camera.distance) or ('%.2f 秒'):format(camera.center_ms / 1000)
            label(t.value, typing and (edit.raw .. '|') or value, typing and cyan or bright)
        end
        local w, h = window()
        label(diagnostic, ('读回视距 %s  ·  窗口 %d×%d'):format(readback > 0 and tostring(readback) or '-', w or 0, h or 0), dim)
        visible(help, edit ~= nil)
        if edit then
            label(help, edit.key == 'distance' and ('范围 %d 至 %d'):format(low, high) or '0 至 0.60 秒，每档 0.05 秒')
        end
    end
end

function M.paint(p, actual, msg, ok, min, max, undoable)
    camera, readback, message, saved, low, high, canUndo = p, actual or 0, msg, ok, min or 100, max or 4200, undoable
    refresh()
end

function M.typing() return edit ~= nil end

function M.key(key)
    if not edit then return end
    local raw = edit.raw
    if key == 'ENTER' or key == 'NUM_ENTER' then
        local value, k = tonumber(raw), edit.key
        edit = nil
        if value then action(k, k == 'distance' and value or value * 1000) end
    elseif key == 'BACKSPACE' then
        edit.raw = raw:sub(1, -2)
    elseif key == 'PERIOD' or key == 'NUM_PERIOD' then
        if edit.key == 'center_ms' and not raw:find('.', 1, true) then
            edit.raw = raw == '' and '0.' or raw .. '.'
        end
    else
        local digit = key:match('_(%d)$')
        if digit and ((edit.key == 'distance' and #raw < 4)
            or (edit.key == 'center_ms' and (raw == '' or raw:match('^%d%.%d?$')))) then
            edit.raw = raw .. digit
        end
    end
    refresh()
end

function M.cancel()
    if not edit and not drag then return false end
    local prev = drag
    drag, edit, M.captured = nil, nil, false
    if prev then
        consume()
        finished = prev.hit
        buttonState(prev.hit)
        if prev.title then move(prev.left, prev.top) end
        if prev.title or prev.track then action('cancel') end
    end
    refresh()
    return true
end

function M.show(flag, page)
    M.cancel()
    M.open = flag
    hoverAt(nil)
    if flag then
        if page == 'tune' or page == 'camera' then M.page = page
        elseif M.page ~= 'tune' and M.page ~= 'camera' then M.page = 'tune' end
        M.collapsed = false
        visit()
        refresh()
    end
    if bg then bg:set_visible(flag) end
end

local function activate(o)
    local k = o.key
    if o.disabled then return end
    if o.tab then
        M.page = o.tab
        visit()
    elseif o.field then
        edit = { key = o.field, raw = '' }
    elseif k == 'fold' then
        M.collapsed = not M.collapsed
        visit()
    elseif k == 'immediate' then
        if _G.AbyssV01Debug and _G.AbyssV01Debug.command then
            _G.AbyssV01Debug.command('INTERNAL_NEXT_WAVE')
        else
            tune.immediate()
        end
    elseif k and k:sub(1, 9) == 'INTERNAL_' then
        if _G.AbyssV01Debug and _G.AbyssV01Debug.command then
            _G.AbyssV01Debug.command(k)
        end
    elseif M.page == 'tune' and (k == 'undo' or k == 'defaults') then
        tune.commit(k)
    elseif k then
        action(k)
    end
    refresh()
end

local function updateDrag(mx, my)
    local d = drag
    local x, y = localPoint(mx, my)
    if not x or not d then return end
    if d.title then
        move(mx * screen - d.x * scale, (1 - my) * 1080 - d.y * scale)
    elseif trial[d.track] then
        local row = trial[d.track]
        local i = clamp(math.floor((x - row.x) / row.gap + .5) + 1, 1, #row)
        if d.last ~= i then d.last = i; refresh() end
    elseif d.track then
        local t = tracks[d.track]
        local f = t and clamp((x - t.x) / t.w, 0, 1) or clamp((x - 246) / 192, 0, 1)
        local v = d.track == 'speed' and math.floor(f * 3 + .5)
            or d.track == 'distance' and math.floor(low + f * (high - low) + .5)
            or math.floor(f * 12 + .5) * 50
        if d.last ~= v then d.last = v; action('preview', v) end
    elseif not d.moved and (not inside(d.hit, x, y) or math.abs(x - d.x) > 8 or math.abs(y - d.y) > 8) then
        d.moved = true
        buttonState(d.hit)
    end
end

function M.release()
    if not drag then return end
    consume()
    updateDrag(mouse())
    local d = drag
    drag, M.captured = nil, false
    finished = d.hit
    buttonState(d.hit)
    if trial[d.track] and d.last then tune.commit(d.track, d.last) end
    if d.title or d.track then action('commit')
    elseif not d.moved then activate(d.hit) end
end

function M.step(mx, my, ww, wh)
    local width = screen
    layout(ww, wh)
    if screen ~= width then
        if drag then M.cancel() end
        refresh()
    end
    if drag then
        updateDrag(mx, my)
        return
    end
    local x, y = localPoint(mx, my)
    local best
    if x and y then
        for i = #nodes, 1, -1 do
            local o = nodes[i]
            if o.visible and o.hotspot and not o.disabled and inside(o, x, y) then
                best = o
                break
            end
        end
    end
    hoverAt(best)
end

local function bind(n, o)
    n:set_intercepts_operations(true)
    if not n.add_local_event then return end
    n:add_local_event('右键-按下', consume)
    n:add_local_event('左键-按下', function()
        consume()
        if not o or not M.open or not o.visible or o.disabled then return end
        local mx, my = mouse()
        local x, y = localPoint(mx, my)
        if not x then return end
        drag = { hit = o, x = x, y = y, title = o.titleDrag, track = o.track, left = left, top = top }
        M.captured = true
        buttonState(o)
        if o.track then
            action('begin', o.track)
            updateDrag(mx, my)
        end
    end)
    n:add_local_event('左键-抬起', function()
        if drag and drag.hit == o then M.release() end
    end)
end

local function hit(page, x, y, w, h, key)
    -- 透明空节点热区，不绘制任何底色，避免遮挡下方文字、页签与滑轨刻度
    local o = node('空节点', page, x, y, w, h, 8)
    o.key, o.hotspot = key, true
    bind(o.n, o)
    return o
end

local function button(page, key, str, x, y, w, h, size)
    local o = image(page, 'button', x, y, w, h, 3)
    o.key, o.name, o.button = key, str, true
    o.title = text(page, str, x, y + h / 2, w, size or 15, nil, true)
    o.hotspot = true
    bind(o.n, o)
    return o
end

local function slider(key, x, y, w, d, fw)
    image('camera', 'track', x, y - 5, w, 10, 4)
    local fill = image('camera', 'fill', x, y - 5, w, 10, 5)
    local knob = image('camera', 'thumb', x - d / 2, y - d / 2, d, d, 6)
    hit('camera', x - 8, y - 16, w + 16, 32).track = key
    image('camera', 'field', 480 - fw, y - 15, fw, 30)
    hit('camera', 480 - fw, y - 15, fw, 30).field = key
    tracks[key] = {
        x = x, y = y, w = w, d = d, fill = fill, knob = knob,
        value = text('camera', '', 480 - fw, y, fw, 14, nil, true),
    }
end

local function buildCamera()
    for _, y in ipairs({ 106, 154, 218, 266, 314 }) do image('camera', 'line', 142, y, 338, 1) end
    text('camera', '视距', 142, 80, 64, 15)
    text('camera', '推边', 142, 130, 80, 15)
    speedLabel = text('camera', '推边速度', 142, 184, 86, 15)
    text('camera', '回中时间', 142, 242, 86, 15)
    text('camera', 'F1 跟随', 142, 290, 96, 15)
    slider('distance', 214, 80, 188, 24, 62)
    slider('center_ms', 226, 242, 174, 20, 66)
    edge = image('camera', 'switch_on', 424, 116, 52, 26)
    follow = image('camera', 'switch_on', 424, 276, 52, 26)
    hit('camera', 418, 112, 64, 34, 'edge')
    hit('camera', 418, 272, 64, 34, 'follow')
    rail = image('camera', 'rail', 246, 182, 192, 4, 4)
    for i, name in ipairs({ '原生', '慢', '中', '快' }) do
        local x = 246 + 64 * (i - 1)
        ticks[i] = {
            x = x, name = name,
            dot = image('camera', 'tick', x - 6, 178, 12, 12, 6),
            title = text('camera', name, x - 24, 202, 48, 13, nil, true),
        }
    end
    speedHit = hit('camera', 226, 166, 232, 48)
    speedHit.track = 'speed'
    diagnostic = text('camera', '', 142, 336, 236, 13, dim)
    help = text('camera', '', 142, 356, 230, 13, cyan)
    button('camera', 'defaults', '恢复默认', 376, 326, 104, 34, 14)
end

local function buildTrial()
    local function scaleRow(key, name, x, y, gap)
        local row = { x = x, y = y, gap = gap }
        trial[key] = row
        text('tune', name, 142, y - 34, 160, 15)
        image('tune', 'field', 404, y - 48, 76, 28)
        row.value = text('tune', '', 404, y - 34, 76, 15, cyan, true)
        local values = tune.scale(key)
        image('tune', 'rail', x, y - 2, (#values - 1) * gap, 4, 4)
        for i, v in ipairs(values) do
            local cx = x + gap * (i - 1)
            row[i] = {
                x = cx,
                dot = image('tune', 'tick', cx - 6, y - 6, 12, 12, 6),
                title = text('tune', tostring(v), cx - gap / 2, y + 19, gap, 13, dim, true),
            }
        end
        hit('tune', x - gap / 2, y - 16, gap * #values, 46).track = key
    end
    phaseLabel = text('tune', '', 142, 74, 338, 14, cyan)
    button('tune', 'INTERNAL_ADD_WOOD', '+10 建材', 142, 98, 108, 36, 14)
    button('tune', 'INTERNAL_HEAL_HERO', '回满血', 258, 98, 108, 36, 14)
    button('tune', 'INTERNAL_TOGGLE_GOD', '无敌开关', 374, 98, 106, 36, 14)
    button('tune', 'INTERNAL_TOGGLE_SPAWN', '暂停/继续刷怪', 142, 144, 164, 36, 14)
    button('tune', 'INTERNAL_CLEAR_ENEMIES', '一键清怪', 316, 144, 164, 36, 14)
    image('tune', 'line', 142, 198, 338, 1)
    scaleRow('seconds', '施工时长', 162, 260, 32)
    image('tune', 'line', 142, 304, 338, 1)
    go = button('tune', 'immediate', '立即来敌', 142, 320, 160, 36, 14)
    button('tune', 'defaults', '恢复默认', 316, 320, 164, 36, 14)
end

function M.build(owner, dispatch, getMouse, getWindow)
    player, action, mouse, window = owner, dispatch, getMouse, getWindow
    nodes, tabs, ticks, tracks, trial = {}, {}, {}, {}, {}
    bg = y3.ui.get_ui(player, 'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0, 0)
    bg:set_z_order(100)
    bind(bg)
    icon('header', 'settings', 30, 24)
    text('header', '试玩调试台', 56, 24, 140, 19)
    iconSaved = icon('header', 'check', 304, 24)
    feedback = text('header', '', 322, 24, 86, 13, dim)
    iconFold = icon('header', 'collapse', 428, 24)
    icon('header', 'close', 470, 24)
    hit('header', 1, 0, 404, HEAD_H).titleDrag = true
    hit('header', 406, 0, 42, HEAD_H, 'fold')
    hit('header', 450, 0, 46, HEAD_H, 'close')
    for _, v in ipairs({
        { 'tune', '对局调试', 82, 58, 48 },
        { 'camera', '镜头与窗口', 136, 112, 48 },
    }) do
        local page = v[1]
        tabs[page] = image('all', 'selected', 6, v[4], 124, v[5], 1)
        icon('all', page == 'tune' and 'settings' or 'camera', 26, v[3])
        text('all', v[2], 46, v[3], 82, 15)
        hit('all', 6, v[4], 124, v[5]).tab = page
    end
    image('all', 'line', 6, 368, 484, 1)
    undoIcon = icon('all', 'undo', 28, 392)
    undoLabel = text('all', '撤销', 48, 392, 64, 14, dim)
    undo = hit('all', 10, 374, 96, 36, 'undo')
    button('all', 'window', '切换全屏', 248, 374, 108, 36, 14)
    button('all', 'restart', '重开本局', 368, 374, 114, 36, 14)
    buildTrial()
    buildCamera()
end

return M
