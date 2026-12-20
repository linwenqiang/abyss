-- Only appended to the private copy after normal L0-L2 validation.
local function at(t,fn)
    y3.timer.wait(t,function()
        local ok,err=xpcall(fn,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',tostring(err)) end
    end)
end
local ui30=require 'camera_panel'
local function shot(name)
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local rw,rh=GameAPI.get_game_x_resolution(),GameAPI.get_game_y_resolution()
    trace('ISOLATED_FRAME %s %dx%d game_resolution=%dx%d wood=%d',name,w,h,rw,rh,wall.wood())
    assert(w==1672 and h==941,'native size mismatch')
    GameAPI.screenshot_func_for_lua('mcp_screenshots','PREFIX'..name,w,h)
end
local function press(x,y)
    ui30.sample={x/1672,1-y/941}
    ui30.press()
    assert(ui30.captured)
end
local function release()
    ui30.release()
    ui30.sample=nil
end
at(3.2,function()
    assert(ui30.collapsed and wall.wood()==2)
    shot('fold')
end)
at(3.7,function() command('F8') end)
at(4.4,function()
    assert(ui30.open and ui30.page=='tune')
    shot('tune')
end)
at(4.9,function() press(1360,212) end)
at(5.1,release)
at(5.7,function()
    assert(wall.wood()==12 and not building and order~='move')
    shot('wood')
end)
at(6.1,function() press(1180,246) end)
at(6.3,release)
at(7.0,function()
    assert(ui30.open and ui30.page=='camera')
    shot('camera')
end)
at(8.4,function() trace('ISOLATED_COMPLETE') end)
