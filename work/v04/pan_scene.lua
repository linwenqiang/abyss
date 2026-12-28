do
    ecology.seed=17
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local point=y3.point.create
    local limit=require('buildings').limit
    at(2,function()
        require('camera_panel').show(false)
        camera.panTo(point(-3300,0))
        for _,v in ipairs{3500,4100,4900,5000,5500,6000} do
            local p=point(v,0)
            trace('LIMIT x=%d actual=%.0f terrain=%s collision=%s',v,p:get_x(),tostring(y3.game.get_point_texture(p)),tostring(y3.ground.get_collision(p)))
        end
    end)
    at(3,function() privateFrame(1) end)
    at(4.5,function()
        trace('LIVING_BEGIN')
        y3.camera.linear_move_by_time(explorer.player,point(3300,0),10.5,0)
    end)
    at(16.6,function() trace('LIVING_END') end)
    at(17,function() privateFrame(2) end)
    for i,d in ipairs{{1,0},{0,1},{-1,0},{0,-1},{1,1},{-1,1},{-1,-1},{1,-1}} do
        local t=18+(i-1)*1.6
        at(t,function() camera.panTo(point(limit*d[1],limit*d[2])) end)
        at(t+.75,function() privateFrame(i+2) end)
    end
    at(34,function() trace('ISOLATED_COMPLETE PAN') end)
end
