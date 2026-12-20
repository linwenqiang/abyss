-- Appended to the isolated copy only. Never simulate keyboard or mouse events.
local function at(t,fn)
    y3.timer.wait(t,function()
        local ok,err=xpcall(fn,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',tostring(err)) end
    end)
end
local function shot(name)
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    trace('ISOLATED_FRAME %s %dx%d wood=%d hp=%d',name,w,h,wall.wood(),hp(hero))
    GameAPI.screenshot_func_for_lua('mcp_screenshots','PREFIX'..name,w,h)
end
local function point(x,y) return y3.point.create(x,y) end
local function interact(button,site)
    click(button,{player=player,pointing_world_pos=site})
end
local function buildAt(kind,site)
    command(kind=='tower' and 'KEY_3' or 'KEY_1')
    command('Q')
    assert(wall.kind()==kind,'wrong preview')
    interact('LEFT',site)
    assert(building=='work','site rejected')
end
