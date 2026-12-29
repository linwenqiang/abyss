-- Private deterministic branch coverage. Timers accelerated only at the two event boundaries.
do
    ecology.seed=17
    local R=require 'debug_registry'
    local pt=y3.point.create
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR t=%s %s',t,err) end
        end)
    end
    local function setup()
        require('camera_panel').show(false)
        assert(R.apply('hero.god',true))
        assert(R.apply('build.instant',true))
        assert(R.apply('build.remote',true))
    end
    local site=pt(-375,325)
    local h,u,w,k
    at(2,function()
        setup()
        h=explorer.hero
        h:set_point(pt(1000,825),false)
        camera.panTo(pt(-100,125))
        u=assert(birth('boss','ZC',{name='侧翼',x=275,y=125},1))
        k=tide.get(u)
        assert(wall.begin(explorer.player,h,'base'))
        assert(wall.place(site))
    end)
    at(2.7,function()
        w=assert(wall.at(site))
        w.hp=18
        trace('AGGRO bait=%d,%d',w.x,w.y)
        local before
        local start,x,y,moved,last
        y3.timer.loop(1/30,function(timer)
            if wall.valid(w) then
                if not before and (k.encounter.area or k.planted) then before=true;privateFrame(1) end
                return
            end
            local p=u:get_point()
            if not start then
                start,x,y=now(),p:get_x(),p:get_y()
                trace('AGGRO broken t=%.3f hp=%.1f x=%.1f y=%.1f locked=%s',start,w.hp,x,y,tostring(k.planted))
                privateFrame(2)
            end
            local d=((p:get_x()-x)^2+(p:get_y()-y)^2)^.5
            if d>1 and not moved then moved=now()-start end
            if not last and now()-start>=2 then last=d end
            if now()-start>=3 then
                trace('AGGRO after dt=%.3f moved=%.3f displacement=%.1f last=%.1f marching=%s locked=%s',now()-start,moved or -1,d,d-last,tostring(k.marching),tostring(k.planted))
                privateFrame(3)
                timer:remove()
                at(1.5,function() trace('ISOLATED_COMPLETE AGGRO') end)
            end
        end)
    end)
end
