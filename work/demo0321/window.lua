-- 窗口模式只在本图单人启动或 F8 时切换。请求成功并不代表引擎已执行。
local windowRequest,windowSerial='none',0
local function dimensions()
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local function screen(fn)
        if not fn then return 0 end
        local ok,n=pcall(fn)
        return ok and type(n)=='number' and n>0 and n or 0
    end
    return w or 0,h or 0,screen(y3.ui.get_screen_width),screen(y3.ui.get_screen_height)
end
local function fitWindow(toggle)
    if not y3.sync.isSingleMode() then return end
    windowSerial=windowSerial+1
    local id=windowSerial
    local mode=toggle and not exclusive and 'full_screen' or 'window_mode_full_screen'
    local ok=pcall(y3.ui.set_window_mode,player,mode)
    windowRequest=ok and mode or 'failed'
    if ok then exclusive=mode=='full_screen' end
    trace('WINDOW request=%s accepted=%s',mode,tostring(ok))
    y3.timer.wait(.85,function()
        if id~=windowSerial then return end
        local w,h,sw,sh=dimensions()
        trace('VIEW width=%d height=%d screen=%dx%d requested=%s',w,h,sw,sh,windowRequest)
        -- 仅当窗口已经和屏幕等宽、上下仍有窄边时，尝试一次全屏。
        -- 如果用户主动切换过、读不到屏高或多屏规格不同，不继续切换。
        if not toggle and not exclusive and sw>0 and sh>0 and math.abs(sw-w)<=2
            and sh-h>2 and sh-h<=sh*.12 then
            fitWindow(true)
        end
    end)
end
local function feedbackContext(index)
    local w,h,sw,sh=dimensions()
    local ctx=('round=%d stage=%s t=%.2f view=%dx%d screen=%dx%d request=%s action=%s build=%s walls=%d cores=%d wood=%d')
        :format(round,stage,now(),w,h,sw,sh,windowRequest,order,tostring(building),wall.count(),wall.count('core'),wall.wood())
    if index<=2 and camera.edgeReport then
        local ok,s=pcall(camera.edgeReport)
        if ok and type(s)=='string' and #s<=480 and s:match('^[ -~]+$') then ctx=ctx..' '..s end
    end
    return ctx
end

