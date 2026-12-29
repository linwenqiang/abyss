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
    local h,u,w,k,prior
    local function prepare(x,y)
        setup()
        h=explorer.hero
        h:set_point(pt(x,y),false)
        camera.panTo(site)
        assert(wall.begin(explorer.player,h,'base'))
        assert(wall.place(site))
    end
    at(2,function() prepare(-610,325) end)
    at(2.5,function()
        w=assert(wall.at(site))
        u=assert(birth('boss','ZC',{name='拆除',x=165,y=325},1))
        k=tide.get(u)
        wall.select(w)
        assert(wall.request('拆除',explorer.player,h))
        assert(wall.confirm(wall.quote()))
        local mark
        y3.timer.loop(1/30,function(timer)
            if wall.valid(w) then
                local d=wall.decision(u)
                if not prior and d and d.target==w.id then
                    prior=true
                    trace('RELOCK dismantle before target=%d',d.target)
                    privateFrame(1)
                end
            elseif not mark then
                mark=now()
                trace('RELOCK dismantle removed hp=%.1f prior=%s',w.hp,tostring(prior))
            elseif now()-mark>=1 then
                local d=wall.decision(u)
                trace('RELOCK dismantle after target=%s marching=%s moving=%s',tostring(d and d.target),tostring(k.marching),tostring(u:is_moving()))
                privateFrame(2)
                timer:remove()
            end
            if now()>9 then timer:remove() end
        end)
    end)
    at(9.9,function()
        local a,b=u:get_point(),h:get_point()
        local gap=((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
        trace('RELOCK contact gap=%.1f moving=%s skill=%s attack=%s',gap,tostring(u:is_moving()),tostring(k.encounter.area~=nil),tostring(k.planted~=nil))
    end)
    at(10,function()
        reset()
        prepare(1000,825)
        wall.addWood(20,'验收')
        tech.collect(12)
        command('STUDY1');command('STUDY1')
    end)
    at(10.5,function()
        w=assert(wall.at(site))
        u=assert(birth('fin','',{name='升阶',x=150,y=325},1))
        k=tide.get(u)
        wall.select(w)
        privateFrame(3)
        y3.timer.loop(1/30,function(timer)
            if k.plantedTarget~=w then return end
            timer:remove()
            local clock=require 'attack_clock'
            local a=assert(clock.get(u))
            local old=w.unit
            input.selected='base'
            wall.select(w)
            command('FORM1')
            trace('RELOCK evolve form=%s same=%s locked=%s victim=%s seq=%d',tostring(w.form),tostring(old==w.unit),tostring(a.locked),tostring(a.victim),a.seq)
            at(3,function()
                local d=wall.decision(u)
                trace('RELOCK evolve after target=%s expected=%s hp=%.1f max=%.1f seq=%d',tostring(d and d.target),tostring(w.id),w.hp,w.maxHp,clock.get(u).seq)
                privateFrame(4)
            end)
        end)
    end)
    at(21,function() trace('ISOLATED_COMPLETE RELOCK') end)
end
