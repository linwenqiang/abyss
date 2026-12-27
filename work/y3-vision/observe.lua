local function after(t,fn)
    y3.timer.wait(t,function()
        local ok,e=xpcall(fn,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',e) end
    end)
end
local unit=assert(TARGET_UNIT)
local function view(p,d)
    y3.camera.set_moving_with_mouse(player,false)
    y3.camera.cancel_camera_follow_unit(player)
    y3.camera.set_distance(player,d,0)
    y3.camera.linear_move_by_time(player,p,0,0)
end
local function shot(i)
    local p=unit:get_point()
    local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
    trace('P0MODEL %d %d %d',i,unit:get_id(),unit:get_model())
    trace('P0SIZE %d %d %d',i,y3.ui.get_window_width(),y3.ui.get_window_height())
    trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,y3.game.current_game_run_time(),unit:get_id(),p:get_x(),p:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
    GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),2560,1440)
end
after(1,function() view(hero:get_point(),4200) end)
after(3,function() view(unit:get_point(),4200) end)
after(5,function() local p=unit:get_point(); view(y3.point.create(p:get_x(),p:get_y()+(OFFSET)),NEAR) end)
after(8,function() view(hero:get_point(),4200) end)
for i,t in ipairs({2,4,6.5,9}) do after(t,function() shot(i) end) end
after(11,function() trace('ISOLATED_COMPLETE') end)
