-- Demo02 · 211071 巨蝎的右键拾取与落点反馈。
local M = {}

-- 鼠标点落在地面，钳子却离地。单人镜头下以钳高平面的两个基向量
-- 反推点击在该平面的位置。多人时避免把本地镜头数据用于同步命令。
local function on_claw_plane(origin, point, scale)
    if not y3.sync.isSingleMode() then return end
    local project = y3.game.world_pos_to_camera_pos
    local x, y, z = origin:get_x(), origin:get_y(), origin:get_z()
    local h, step = z + 72 * scale, 100 * scale
    local ox, oy = project(y3.point.create(x, y, h))
    local ax, ay = project(y3.point.create(x + step, y, h))
    local bx, by = project(y3.point.create(x, y + step, h))
    local px, py = project(y3.point.create(point:get_x(), point:get_y(), z))
    ax, ay, bx, by = ax - ox, ay - oy, bx - ox, by - oy
    px, py = px - ox, py - oy
    local det = ax * by - ay * bx
    if math.abs(det) < 0.001 then return end
    local dx = step * (px * by - py * bx) / det
    local dy = step * (py * ax - px * ay) / det
    -- 有效投影虽远也必须据此判空，不能回退到较近的地面坐标。
    return y3.point.create(x + dx, y + dy, z)
end

-- 以模型向前为纵轴。左右钳分别判定，中间留出可走的空地。
local function shape(origin, point, facing, scale)
    local dx, dy = point:get_x() - origin:get_x(), point:get_y() - origin:get_y()
    local distance = math.sqrt(dx*dx + dy*dy) / scale
    if distance < 18 then return 'body' end
    local angle = math.rad(origin:get_angle_with(point) - facing)
    local front = distance * math.cos(angle)
    local side = math.abs(distance * math.sin(angle))
    if (front / 115)^2 + (side / 96)^2 <= 1 then return 'body' end
    if ((front - 122) / 78)^2 + ((side - 119) / 61)^2 <= 1
        or ((front - 180) / 51)^2 + ((side - 83) / 41)^2 <= 1
        or ((front - 225) / 54)^2 + ((side - 117) / 48)^2 <= 1
        or ((front - 58) / 59)^2 + ((side - 133) / 52)^2 <= 1
        or ((front - 76) / 43)^2 + ((side - 76) / 46)^2 <= 1 then
        return 'claw'
    end
end

-- 普通“鼠标-按下”给 point，“鼠标-按下单位”只给 unit，可传到第五参。
function M.hit(unit, point, player, scale, picked)
    if not unit or not unit:is_exist() or not unit:is_alive() then return false, 'invalid' end
    if picked then return picked:get_id() == unit:get_id(), 'native' end
    if not point then return false, 'no-point' end
    local origin, facing = unit:get_point(), unit:get_facing()
    scale = scale or unit:get_scale()
    if not scale or scale <= 0 then scale = 1 end
    local dx, dy = point:get_x() - origin:get_x(), point:get_y() - origin:get_y()
    local r2 = (dx*dx + dy*dy) / (scale*scale)
    if r2 > 365^2 then return false, 'ground' end
    if r2 <= 89^2 then return true, 'body' end
    local ok, projected = pcall(on_claw_plane, origin, point, scale)
    if ok and projected then
        local part = shape(origin, projected, facing, scale)
        if part then return true, 'projected-' .. part end
    else
        local part = shape(origin, point, facing, scale)
        if part then return true, part end
    end
    return false, 'ground'
end

-- 草地上的浅色粒子在部分画质下难辨，叠加四枚向中心收拢的亮色指针。
-- 原生投影不可用时只显示世界粒子。
local arrows
local function pulse(player,point,t)
    if not player or not y3.ui or not y3.ui.get_ui then return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    if not arrows then
        local list={}
        for i,glyph in ipairs({'▼','▲','▶','◀','◆'}) do
            for layer=1,2 do
                local n=root:create_child('文本')
                n:set_visible(false)
                n:set_anchor(.5,.5)
                n:set_intercepts_operations(false)
                n:set_z_order(60+layer)
                n:set_ui_size(64,64)
                n:set_text_alignment('中','中')
                n:set_font_size((i==5 and 18 or 27)+(layer==1 and 6 or 0))
                if layer==1 then n:set_text_color(9,64,46,255)
                else n:set_text_color(176,255,212,255) end
                n:set_text(glyph)
                list[#list+1]=n
            end
        end
        arrows=list
    end
    -- 移镜时逐帧重新投影，不使用上一帧镜头中心或固定距离。
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local ok,u,v=pcall(y3.game.world_pos_to_camera_pos,point)
    if not (ok and u and v and wh>0 and u>=0 and v>=0 and u<=ww and v<=wh) then
        for _,n in ipairs(arrows) do n:set_visible(false) end
        return
    end
    local k=1080/wh
    local x,y=u*k,v*k
    local r=9+51*(1-t)^1.25
    for i,offset in ipairs({{0,r*.76},{0,-r*.76},{-r,0},{r,0},{0,0}}) do
        for layer=1,2 do
            local n=arrows[2*i-2+layer]
            n:set_pos(x+offset[1],y+offset[2])
            n:set_visible(true)
        end
    end
end

local active

function M.clear()
    if arrows then for _,n in ipairs(arrows) do n:set_visible(false) end end
    local last = active
    active = nil
    if not last then return end
    if last.timer then pcall(last.timer.remove, last.timer) end
    if last.fx then pcall(last.fx.remove, last.fx) end
end

-- 101492 已用于 AbyssV3 的地面标记。先显示整圈，随后收向实际移动目标。
local function start_marker(point,player)
    local steps, start, finish = 13, 0.90, 0.14
    local fx = y3.particle.create {
        type = 101492, target = point, scale = start, height = 3,
        time = 0.8, immediate = true,
    }
    if not fx or (fx.get_handle and not fx:get_handle()) then return nil, 'missing-fx' end
    local marker = { fx = fx }
    active = marker
    pcall(pulse,player,point,0)
    marker.timer = y3.timer.count_loop(0.035, steps, function(_, tick)
        if active ~= marker then return end
        if tick >= steps then
            marker.timer = nil  -- count_loop 自行回收已执行完毕的计时器
            M.clear()
            return
        end
        pcall(pulse,player,point,tick/steps)
        local s = finish + (start - finish) * (1 - tick / steps)^1.4
        if not pcall(fx.set_scale, fx, s, s, s) then M.clear() end
    end, 'Demo02 move marker')
    return fx, '101492'
end

function M.mark(point, player)
    M.clear()
    if not point then return nil, 'no-point' end
    local ok, fx, detail = pcall(start_marker, point,player)
    if ok then return fx, detail end
    M.clear()
    return nil, tostring(fx)
end

return M
