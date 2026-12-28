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
    for i,probe in ipairs({{.50,.008},{.066,.0005},{.906,.006},{.50,.054}}) do
        local t=2.5+(i-1)*3
        local last,first,steps,back,covered
        at(t,function()
            camera.panTo(point(-260,105))
            layout.probe={.5,.5}
        end)
        at(t+.38,function()
            first=focus():get_y()
            last,steps,back=first,0,0
            layout.probe=probe
            layout.down=i==4
            covered=onHud()
            trace('PROBE case=%d x=%.4f y=%.4f hud=%s arrow=%s',i,probe[1],probe[2],tostring(covered),tostring(layout.down))
        end)
        for j=1,15 do
            at(t+.38+j*.06,function()
                local y=focus():get_y()
                if y>last+.1 then steps=steps+1 elseif y<last-.1 then back=back+1 end
                trace('PAN case=%d sample=%d y=%.2f',i,j,y)
                last=y
            end)
        end
        at(t+1.32,function()
            trace('SOUTH case=%d from=%.1f to=%.1f steps=%d reverse=%d hud=%s %s',
                i,first,last,steps,back,tostring(covered),camera.edgeReport())
            layout.probe={.5,.5}
            layout.down=false
        end)
        at(t+1.65,function() privateFrame(i) end)
    end
    local routes={{-580,315,-875,-325,325},{45,355,-230,330,350},
                  {1575,-300,1300,1840,-310},{2125,325,1800,2425,325}}
    for i,v in ipairs(routes) do
        local t=15+(i-1)*4.8
        local hx,hy,sx,tx,y=table.unpack(v)
        local near,side,travel=9999,0,0
        at(t,function()
            explorer.hero:stop()
            explorer.hero:set_point(point(sx,y),false)
            camera.panTo(point(hx,hy))
            trace('SETUP case=%d start=%d,%d target=%d,%d',i,sx,y,tx,y)
        end)
        at(t+.30,function() move(point(tx,y)) end)
        for j=1,100 do
            at(t+.3+j/30,function()
                local q=explorer.hero:get_point()
                local x,b=q:get_x(),q:get_y()
                near=math.min(near,math.sqrt((x-hx)^2+(b-hy)^2))
                side=math.max(side,math.abs(b-y))
                travel=math.max(travel,x-sx)
                trace('WALK case=%d sample=%d x=%.2f y=%.2f',i,j,x,b)
            end)
        end
        at(t+1.2,function() privateFrame(4+i) end)
        at(t+3.85,function()
            local p=explorer.hero:get_point()
            trace('OBSTACLE case=%d near=%.2f side=%.2f travel=%.2f end=%.2f,%.2f',i,near,side,travel,p:get_x(),p:get_y())
        end)
    end
    at(35,function() trace('ISOLATED_COMPLETE TRAVERSE') end)
end
