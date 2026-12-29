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
    local pointer=require 'battle_layout'
    local site=pt(-75,125)
    local samples={}
    local function watch(name,u)
        samples[#samples+1]={name=name,u=u,n=0}
    end
    local function shot(i)
        local d=input.draft
        local w=assert(d.preview)
        local mask=''
        for j=1,#w.cells do mask=mask..(w.blockedCells and w.blockedCells[j] and 'R' or 'G') end
        if not w.blockedCells then mask='legacy' end
        trace('GRID shot=%d x=%d y=%d mask=%s reason=%s ghost=%s',i,w.x,w.y,mask,tostring(d.reason),tostring(d.ghost~=nil))
        if d.ghost then
            local p=d.ghost:get_point()
            trace('GHOST id=%d x=%.1f y=%.1f radius=%.1f scale=%.4f',d.ghost:get_id(),p:get_x(),p:get_y(),d.ghost:get_collision_radius(),d.ghost.measuredScale)
        end
        privateFrame(i)
    end
    local h,original,foe,boss
    at(2,function()
        setup()
        h=explorer.hero
        camera.panTo(site)
        pointer.cursor=pt(-68,117)
        command('Q')
    end)
    at(3,function() shot(1);if input.draft.ghost then watch('ghost',input.draft.ghost) end end)
    at(4,function() click('LEFT',{player=explorer.player,pointing_world_pos=pointer.cursor}) end)
    at(5,function()
        original=assert(wall.at(site))
        watch('base',original.unit)
        watch('hero',h)
        for i,n in ipairs(grove.nodes) do watch((n.rich and 'ore' or 'wood')..i,n.u) end
        pointer.cursor=pt(25,125)
        command('Q')
    end)
    at(6,function() shot(2) end)
    at(6.5,function()
        local wood=wall.wood()
        assert(not wall.place(pointer.cursor) and wall.wood()==wood)
        local ghost=input.draft.ghost
        click('RIGHT',{player=explorer.player,pointing_world_pos=pointer.cursor})
        assert(not input.draft and (not ghost or not ghost:is_exist()))
        trace('GRID right clean wood=%d',wood)
    end)
    at(7,function() pointer.cursor=pt(75,125);command('Q') end)
    at(8,function() shot(3) end)
    at(8.5,function()
        local ghost=input.draft.ghost
        command('ESCAPE')
        assert(not input.draft and (not ghost or not ghost:is_exist()))
        trace('GRID escape clean')
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=pointer.cursor})
    end)
    at(9,function()
        assert(wall.at(pointer.cursor))
        wall.addWood(40,'验收');tech.collect(24)
        for i=1,3 do command('STUDY'..i);command('STUDY'..i) end
        local p=pt(-525,125)
        pointer.cursor=p;command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=p})
    end)
    at(10,function()
        for i,p in ipairs{site,pt(75,125),pt(-525,125)} do
            local w=assert(wall.at(p))
            input.selected='base';wall.select(w);command('FORM'..i)
            assert(w.form==i)
            watch('form'..i,w.unit)
        end
        command('HERO')
        foe=assert(birth('fin','',{name='稳模',x=1900,y=125},1))
        boss=assert(birth('boss','ZC',{name='稳模',x=1500,y=325},1))
        watch('fin',foe);watch('boss',boss)
        for i,u in ipairs(enemies) do if u~=boss and u~=foe then watch('wild'..i,u) end end
        command('G',1)
    end)
    at(11,function() privateFrame(4) end)
    at(12,function()
        for _,u in ipairs{foe,boss} do if live(u) then tide.hurt(u,now()) end end
        require('combat_fx').shake(original,now())
        trace('GRID impact')
    end)
    at(15,function() privateFrame(5) end)
    at(17,function()
        for _,s in ipairs(samples) do
            trace('SCALE name=%s n=%d min=%.8f max=%.8f variance=%.12g writes=%d radius=%.4f..%.4f',s.name,s.n,s.lo or -1,s.hi or -1,(s.sum or 0)/math.max(1,s.n),s.u.scaleWrites or 0,s.rmin or 0,s.rmax or 0)
        end
        trace('ISOLATED_COMPLETE GRID')
    end)
    y3.ltimer.loop_frame(1,function()
        for _,s in ipairs(samples) do
            if live(s.u) then
                local v=assert(s.u.measuredScale,s.name)
                if s.n==0 then
                    trace('READBACK name=%s scale=%.6f model=%.6f radius=%.6f',s.name,v,s.u:get_scale(),s.u:get_collision_radius())
                end
                local radius=s.u:get_collision_radius()
                s.rmin,s.rmax=math.min(s.rmin or radius,radius),math.max(s.rmax or radius,radius)
                s.n=s.n+1
                s.lo,s.hi=math.min(s.lo or v,v),math.max(s.hi or v,v)
                local d=v-(s.mean or 0)
                s.mean=(s.mean or 0)+d/s.n
                s.sum=(s.sum or 0)+d*(v-s.mean)
            end
        end
    end)
end
