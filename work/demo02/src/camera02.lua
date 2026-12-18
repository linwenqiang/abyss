-- 9999 的角度由主控应用。英雄仅在开局、重开和主动回中时取样。
local M = {}
local LIMIT, DISTANCE = 3500, 2700
local player, getHero, bounds, anchor

local function clamp(v)
    return math.max(-LIMIT, math.min(LIMIT, v))
end

local function look(x, y)
    y3.camera.linear_move_by_time(player, y3.point.create(clamp(x), clamp(y)), 0, 0)
end

local function stopDrag()
    if not anchor then return end
    anchor = nil
    y3.camera.set_moving_with_mouse(player, true)
end

function M.panTo(point)
    if not player or not point then return end
    stopDrag()
    look(point:get_x(), point:get_y())
end

function M.center()
    if not player then return end
    stopDrag()
    local hero = getHero()
    if hero and hero:is_exist() then M.panTo(hero:get_point()) end
end

function M.reset()
    if not player then return end
    anchor = nil
    y3.camera.cancel_camera_follow_unit(player)
    y3.camera.enable_camera_move(player)
    y3.camera.limit_in_rectangle_area(player, bounds)
    y3.camera.set_moving_with_mouse(player, true)
    y3.camera.set_max_distance(player, 4200)
    y3.camera.set_distance(player, DISTANCE, 0)
    M.center()
end

function M.init(owner, heroGetter)
    if player then return end
    player, getHero = owner, heroGetter
    bounds = y3.area.create_rectangle_area(y3.point.create(0, 0), LIMIT*2, LIMIT*2)
    local function mine(d)
        return d.player and d.player:get_id() == player:get_id()
    end

    -- 单人使用同帧的本地焦点与鼠标落点。旧引擎用成对的同步事件与中心射线。
    local localFocus = y3.sync.isSingleMode() and GameAPI.get_local_player_camera_focus
    local prefix = localFocus and '本地-' or ''
    if not localFocus then y3.config.sync.camera = true end
    local function focus()
        if not localFocus then return y3.camera.get_camera_center_raycast(player) end
        local pos = localFocus()
        if pos then return y3.point.get_by_handle(pos) end
    end

    y3.game:event(prefix .. '鼠标-按下', 'MIDDLE', function(_, d)
        if not mine(d) or d.is_click_swallowed_by_ui or not d.pointing_world_pos then return end
        anchor = d.pointing_world_pos
        y3.camera.set_moving_with_mouse(player, false)
    end)
    y3.game:event(prefix .. '鼠标-移动', function(_, d)
        if not anchor or not mine(d) or not d.pointing_world_pos then return end
        local p, q = d.pointing_world_pos, focus()
        if not q then return end
        -- 把按下时的地面点留在指针下，避免累加已经由镜头抵消的位移。
        look(q:get_x() + anchor:get_x() - p:get_x(),
             q:get_y() + anchor:get_y() - p:get_y())
    end)
    y3.game:event(prefix .. '鼠标-抬起', 'MIDDLE', function(_, d)
        if mine(d) then stopDrag() end
    end)
    y3.game:event('玩家-点击小地图', '鼠标左键', function(_, d)
        if mine(d) then M.panTo(d.mini_map_touched_world_pos) end
    end)
end

return M
