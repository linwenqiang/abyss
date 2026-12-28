do
    ecology.seed=17
    local beast,k,start,x,y,untilTime,peak,hp,drift
    y3.timer.wait(2,function()
        require('camera_panel').show(false)
        privateFrame(1)
    end)
    y3.timer.wait(3,function()
        k=tide.create('fin')
        beast=spawnGroup(1,true,k,nil,{x=-60,y=105})
    end)
    y3.timer.loop(1/30,function(timer)
        local t=now()
        if k and k.planted and not start then
            start,untilTime,hp=t,k.planted,explorer.hero:get_hp()
            peak=k.windup and k.windup.due or 0
            x,y,drift=beast:get_point():get_x(),beast:get_point():get_y(),0
            move(y3.point.create(-860,105))
            trace('PLANTED start=%.3f peak=%.3f release=%.3f hp=%.1f',t,peak,untilTime,hp)
            privateFrame(2)
        end
        if start and t<untilTime then
            local p,h=beast:get_point(),explorer.hero:get_point()
            drift=math.max(drift,((p:get_x()-x)^2+(p:get_y()-y)^2)^.5)
            trace('ROOT t=%.3f drift=%.3f gap=%.1f hp=%.1f',t,drift,((p:get_x()-h:get_x())^2+(p:get_y()-h:get_y())^2)^.5,explorer.hero:get_hp())
        elseif start and t>=untilTime+.7 and hp then
            local p=beast:get_point()
            trace('RESUME drift=%.3f chase=%.1f hp=%.1f',drift,((p:get_x()-x)^2+(p:get_y()-y)^2)^.5,explorer.hero:get_hp())
            privateFrame(3)
            hp=nil
            explorer.hero:hold(explorer.hero:get_point())
            explorer.hero:set_hp(1)
        end
        if stage=='lose' or t>19 then
            timer:remove()
            y3.timer.wait(1,function()
                trace('FINAL stage=%s marks=%d',stage,#info.map.points)
                privateFrame(4)
            end)
            y3.timer.wait(2.5,function() trace('ISOLATED_COMPLETE SWING') end)
        end
    end)
end
