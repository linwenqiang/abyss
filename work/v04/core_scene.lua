do
    ecology.seed=17
    local R=require 'debug_registry'
    local pt=y3.point.create
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local h,u,k,origin,tree,nearest,side
    local function right(p,unit)
        trace('CORE RIGHT t=%.3f click=%.1f,%.1f',now(),p:get_x(),p:get_y())
        click('RIGHT',{player=explorer.player,pointing_world_pos=p,unit=unit})
    end
    local function report(label)
        local a=clock.get(h)
        trace('CORE %s t=%.3f phase=%s hp=%.1f enemy=%.1f ai=%s',label,now(),a and a.phase or '-',h:get_hp(),u:get_hp(),k.ai)
    end
    at(2,function()
        require('camera_panel').show(false)
        h=explorer.hero
        for i,n in ipairs(grove.nodes) do
            if not n.group then trace('CORE TREE i=%d x=%.1f y=%.1f',i,n.p:get_x(),n.p:get_y()) end
        end
        trace('VIEW DEFAULT %.2f %.2f %.2f %.2f',camera.viewport(16/9))
        privateFrame(1)
    end)
    at(3,function()
        R.apply('monster.frozen',true)
        R.apply('monster.disarmed',true)
        k=tide.create('ram')
        u=assert(spawnGroup(1,true,k,nil,{x=-90,y=105}))
        right(u:get_point(),u)
        report('start')
    end)
    at(3.17,function() report('cancel-before');right(pt(-510,105)) end)
    at(3.9,function() report('cancel-after') end)
    at(4.5,function() right(u:get_point(),u) end)
    local observed=false
    y3.timer.loop(1/30,function(timer)
        if now()>8 then timer:remove();return end
        if now()>4.5 and not observed and (clock.get(h) or {}).phase=='WINDUP' then
            observed=true
            report('second-start')
            privateFrame(2)
            at(.18,function() report('second-before') end)
            at(.43,function() report('second-after');command('S') end)
        end
    end)
    at(6.7,function() privateFrame(3) end)
    at(7.7,function()
        R.apply('monster.clear')
        command('S')
        tree=grove.nodes[1].p
        origin=h:get_point()
        local x,y=tree:get_x()-origin:get_x(),tree:get_y()-origin:get_y()
        local d=(x*x+y*y)^.5
        local goal=pt(tree:get_x()+x/d*340,tree:get_y()+y/d*340)
        nearest,side=9999,0
        right(goal)
        y3.timer.loop(1/30,function(timer)
            local p=h:get_point()
            local cross=math.abs((p:get_x()-tree:get_x())*y-(p:get_y()-tree:get_y())*x)/d
            nearest=math.min(nearest,dist(p,tree))
            side=math.max(side,cross)
            if now()>11.4 then
                timer:remove()
                trace('CORE ROUTE min=%.1f side=%.1f endGap=%.1f',nearest,side,dist(p,goal))
            end
        end)
    end)
    at(8.83,function() privateFrame(4) end)
    at(11.6,function()
        right(tree)
        camera.panTo(pt(-1250,105))
        for i=1,5 do camera.wheel(-1) end
    end)
    at(13,function()
        trace('CORE ZOOM zoom=%.1f gather=%s',camera.zoomState(),tostring(grove.isHarvesting()))
        trace('VIEW ZOOM %.2f %.2f %.2f %.2f',camera.viewport(16/9))
        privateFrame(5)
    end)
    at(13.6,function() right(pt(-260,105)) end)
    at(15.6,function()
        command('S')
        camera.panTo(pt(-260,105))
        R.apply('monster.disarmed',false)
        R.apply('monster.frozen',false)
        k=tide.create('fin')
        u=assert(spawnGroup(1,true,k,nil,{x=185,y=105}))
    end)
    at(16.73,function() right(pt(-260,750)) end)
    at(16.97,function() command('S') end)
    local started,release,anchor,face,drift,turn
    y3.timer.loop(1/30,function(timer)
        local t=now()
        if t<16 then return end
        if t>22 then timer:remove();return end
        if not started and k.ai=='CHASE' and k.destination then
            local q=k.destination
            trace('CORE SENSE t=%.3f hero=%.1f,%.1f waypoint=%.1f,%.1f',t,h:get_point():get_x(),h:get_point():get_y(),q:get_x(),q:get_y())
        end
        if not started and k.planted then
            started,release,anchor,face,drift,turn=t,k.planted,u:get_point(),u:get_facing(),0,0
            local p=h:get_point()
            local r=dist(p,anchor)
            right(pt(p:get_x()-390,p:get_y()))
            privateFrame(6)
        end
        if started and t<release then
            drift=math.max(drift,dist(anchor,u:get_point()))
            turn=math.max(turn,math.abs((u:get_facing()-face+180)%360-180))
            trace('CORE LOCK t=%.3f drift=%.3f turn=%.3f gap=%.1f hp=%.1f ai=%s',t,drift,turn,dist(h:get_point(),u:get_point()),h:get_hp(),k.ai)
        elseif started and t>release+.45 then
            trace('CORE CHASE t=%.3f moved=%.1f hp=%.1f ai=%s',t,dist(anchor,u:get_point()),h:get_hp(),k.ai)
            command('S')
            h:set_hp(1)
            timer:remove()
        end
    end)
    at(24,function()
        trace('CORE END stage=%s marks=%d',stage,#info.map.points)
        privateFrame(7)
    end)
    at(27,function() trace('ISOLATED_COMPLETE CORE') end)
end
