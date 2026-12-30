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

    local limit=require('buildings').limit
    for i,d in ipairs{{0,0},{1,0},{0,1},{-1,0},{0,-1},{1,1},{-1,1},{-1,-1},{1,-1}} do
        local t=4.2+(i-1)*1.7
        local x,y=d[1]*limit,d[2]*limit
        if i==1 then x,y=-260,105 end
        at(t,function() camera.panTo(y3.point.create(x,y)) end)
        at(t+.86,function()
            local g=y3.camera.get_attr_integer
            local a=y3.game.world_pos_to_camera_pos(y3.point.create(x-500,y))
            local b=y3.game.world_pos_to_camera_pos(y3.point.create(x+500,y))
            trace('MAX_EYE shot=%d zoom=%.1f distance=%s x=%s y=%s far=%s span=%.4f',i,camera.zoomState(),g('focus_distance'),g('focus_x'),g('focus_y'),g('far'),b-a)
            shot(i)
        end)
    end
    at(20,function() camera.center();camera.toggle('tune') end)
    at(21,function() trace('CHECK_F8 open=%s',tostring(camera.expanded()));shot(10) end)
    at(22.5,function() trace('ISOLATED_COMPLETE WIDE') end)
end
