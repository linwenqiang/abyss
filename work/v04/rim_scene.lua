-- Isolated inputs only. Every walk begins with one documented placement, then uses normal movement.
do
    local layout=require 'battle_layout'
    local R=require 'debug_registry'
    local point=y3.point.create
    layout.probe={.5,.5}
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function focus()
        return y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
    end
    at(2,function()
        assert(R.apply('game.pause',true))
        require('camera_panel').show(false)
    end)
    for i,d in ipairs({{1,0},{0,1},{-1,0},{0,-1},{1,1},{-1,1},{-1,-1},{1,-1}}) do
        local t=3+(i-1)*2
        at(t,function()
            layout.probe={.5,.5}
            camera.panTo(point(d[1]*3100,d[2]*3100))
        end)
        at(t+.35,function()
            layout.probe={.5+d[1]*.498,.5-d[2]*.498}
        end)
        at(t+1.4,function()
            trace('RIM %d %s',i,camera.edgeReport())
            privateFrame(i)
        end)
    end
    at(22,function() trace('ISOLATED_COMPLETE RIM') end)
end
