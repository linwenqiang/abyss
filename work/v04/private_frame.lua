-- 仅拼接到私桌副本。引擎图序号、逻辑秒、开拓者坐标、镜头焦点和视距来自同一次调用。
local function privateFrame(i,inspect)
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
    local u=explorer.hero:get_point()
    if inspect then inspect(i,c) end
    trace('P0SIZE %d %d %d',i,w,h)
    trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),explorer.hero:get_id(),u:get_x(),u:get_y(),
        c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
    GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
end
