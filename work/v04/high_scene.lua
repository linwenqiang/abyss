-- Only appended to an isolated build. No user input, no settings writes.
do
    ecology.seed=17
    local R=require 'debug_registry'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function apply(id,v) assert(R.apply(id,v),id) end
    local function shot(i)
        trace('TIDE camera=%d alive=%d',i,#enemies)
        privateFrame(i)
    end
    local site=y3.point.create(-75,125)
    local function prepare(key)
        apply('game.defaults')
        -- 居民在重开时一次就位。
        apply('build.instant',true)
        apply('build.baseHp',1500)
        apply('build.showHealth',true)
        apply('hero.god',true)
        apply('monster.god',true)
        require('camera_panel').show(false)
        if key=='Z' then apply('game.thorn') end
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=site})
        at(.5,function()
            if key then command(key,1) end
            wall.select(nil)
            assert(wall.at(site))
        end)
    end
    local function add(id,x,y)
        return assert(spawnGroup(1,true,tide.create(id),nil,{x=x,y=y}))
    end
    at(2,function() prepare('X') end)
    at(2.75,function()
        for i=1,6 do assert(camera.wheel(1)) end
    end)
    at(4,function()
        local z=camera.zoomState()
        assert(z==5500,z)
        trace('HIGH distance=%s engine=%s',z,y3.camera.get_attr_integer('focus_distance'))
    end)
    at(3,function() shot(1) end)
    at(5,function()
        for _,g in ipairs(info.world.groups) do g.alert=true;g.lastContact=now()+30 end
        for i=1,30-#enemies do add(({'fin','ram','bell','sac','eel'})[1+i%5],-1000+i%6*230,-600+math.floor(i/6)*265) end
        trace('LOAD_BEGIN count=%d',#enemies)
    end)
    at(7,function()
        local ns=python.debug_ns_timestamp
        local start=ns()
        local last,dt,startProfile=start,{},{}
        y3.ltimer.loop_frame(1,function(timer)
            local cur=ns()
            dt[#dt+1]=(cur-last)/1e6
            startProfile[#dt]=string.format('%.3f,%.3f,%.3f,%.3f,%.3f',dt[#dt],wall.profileDecor or 0,wall.profileDefense or 0,wall.packCost or 0,require('spacing').cost or 0)
            last=cur
            if #dt==480 then
                timer:remove()
                for i=1,#dt,20 do trace('COST %s',table.concat(startProfile,';',i,i+19)) end
                table.sort(dt)
                trace('LOAD_END count=%d frames=%d hz=%.3f p95=%.2f p99=%.2f max=%.2f',#enemies,#dt,#dt*1e9/(cur-start),dt[456],dt[476],dt[480])
            end
        end)
    end)
    at(24,function()
        command('INTERNAL_RESET')
        assert(#enemies==15 and not tide.boss and not info.world.groups[1].alert and not require('depth').pending())
        trace('ISOLATED_COMPLETE TIDE')
    end)
end
