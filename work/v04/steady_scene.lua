-- Private recording. Real commands and unit damage, with a reproducible seed.
do
    ecology.seed=17
    local R=require 'debug_registry'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local pt=y3.point.create
    local site,other=pt(-75,125),pt(225,125)
    local function place(p)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=p})
        assert(input.building=='work','order not accepted')
    end
    local boss,b
    at(2,function()
        require('camera_panel').show(false)
        assert(R.apply('hero.god',true))
        assert(R.apply('monster.god',true))
        assert(R.apply('build.showHealth',true))
        info.nextSurvey=math.huge
        clearEnemies()
        trace('LIVING_BEGIN zoom=%d',camera.zoomState())
        for i,n in ipairs(grove.nodes) do trace('RESOURCE id=%d x=%.1f y=%.1f',i,n.p:get_x(),n.p:get_y()) end
    end)
    at(2.3,function() place(site) end)
    at(4.6,function()
        assert(wall.at(site))
        command('STUDY1')
        assert(math.abs(wall.seconds()-1.2)<.01)
        place(other)
    end)
    at(5.24,function()
        click('RIGHT',{player=explorer.player,pointing_world_pos=other})
        assert(not input.building and not wall.at(other))
        trace('CANCEL_CLEAN')
    end)
    at(5.7,function() place(other) end)
    local dirs={{1,0},{0,1},{-1,-1},{1,-1},{-1,0},{0,-1},{1,1},{-1,1}}
    local x,y=-260,105
    for i,d in ipairs(dirs) do
        at(5.8+(i-1)*.62,function()
            x,y=x+d[1]*570,y+d[2]*620
            trace('PAN %d x=%d y=%d',i,x,y)
            y3.camera.linear_move_by_time(explorer.player,pt(x,y),.62,0)
        end)
    end
    at(10.95,function()
        assert(wall.at(other))
        info.world.groups[1].alert=true
        local k=tide.create('boss','ZC')
        boss=assert(spawnGroup(1,false,k,nil,{x=55,y=105}))
        b=k.encounter
        b.index,b.next=2,now()
        refresh()
    end)
    for i=1,5 do
        at(11.25+i*.42,function()
            trace('SURGE before=%s',tostring(b.energy))
            if b.energy then require('depth').hit(boss,now(),i==5 and 90 or 9,{},explorer.hero) end
        end)
    end
    at(14.35,function()
        trace('LIVING_END')
        for i=1,14 do camera.wheel(-1) end
    end)
    at(15.35,function() trace('NEAR zoom=%s',camera.zoomState());command('INTERNAL_RESET') end)
    at(17.4,function()
        if not y3.scene_ui or not grove.nodes[1].tag then return end
        local n=grove.nodes[1]
        n.left=1
        assert(grove.devour(n.p,now(),3))
        assert(n.left==0)
        local ore
        for _,o in ipairs(grove.nodes) do if o.rich then ore=o;break end end
        ore.left=1
        assert(grove.devour(ore.p,now(),3))
        local old=ore.tag
        at(.96,function()
            assert(not ore.tag and not old.scene and n.tag.s:find('再生'))
            trace('DEPLETION_CLEAN')
        end)
        assert(R.apply('build.instant',true))
        place(site)
    end)
    at(18,function()
        if not grove.nodes[1].tag then return end
        local w=assert(wall.at(site))
        wall.select(w)
        assert(wall.request('拆除',explorer.player,explorer.hero))
        assert(wall.confirm(wall.quote()))
    end)
    at(23,function()
        if grove.nodes[1].tag then
            assert(not wall.at(site))
            trace('DISMANTLE_CLEAN')
        end
    end)
    at(23.4,function() trace('ISOLATED_COMPLETE ANCHOR') end)
    for i,t in ipairs{3.34,5.52,7.33,9.25,12.33,15.15,17.1} do
        at(t,function() privateFrame(i) end)
    end
end
