do
    ecology.seed=17
    y3.timer.wait(2,function()
        require('camera_panel').show(false)
        for i,j in ipairs{0,2,3,4,1} do
            local g=info.world.groups[j] or {x=-260,y=105,name='营地'}
            local function show()
                camera.panTo(y3.point.create(g.x,g.y))
                trace('AIR zone=%s x=%d y=%d',g.name,g.x,g.y)
            end
            y3.timer.wait(.1+2.1*(i-1),show)
        end
    end)
    y3.timer.wait(2.65,function() trace('LIVING_BEGIN') end)
    y3.timer.wait(13.7,function() trace('LIVING_END') end)
    for i,j in ipairs{0,2,3,4,1} do
        local t=14+(i-1)*1.6
        y3.timer.wait(t,function()
            local g=info.world.groups[j] or {x=-260,y=105}
            camera.panTo(y3.point.create(g.x,g.y))
        end)
        y3.timer.wait(t+.75,function() privateFrame(i) end)
    end
    y3.timer.wait(25,function() trace('ISOLATED_COMPLETE BIOMES') end)
end
