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

    local boss,k
    local pt=y3.point.create
    local function actor(u,name)
        local p=u:get_point()
        local x,y=y3.game.world_pos_to_camera_pos(p)
        local kind=tide.get(u)
        trace('LUMA id=%d kind=%s world=%.3f,%.3f screen=%.3f,%.3f yaw=%.2f pose=%s outline=%d',u:get_id(),name,p:get_x(),p:get_y(),x,1440-y,u:get_facing(),kind and kind.pose or '-',kind and kind.outline or -1)
    end
    at(2,function() prepare('X') end)
    at(3,function()
        trace('LUMA time=%.4f',y3.game.get_day_night_time())
        actor(explorer.hero,'hero')
        actor(assert(wall.at(site)).unit,'tower')
        for _,u in ipairs(enemies) do
            local kind=tide.get(u)
            if kind.home and kind.home.index==2 then actor(u,kind.id) end
        end
        shot(1)
    end)
    at(3.25,function()
        info.nextSurvey=math.huge
        info.world.groups[1].alert=true
        k=tide.create('boss','ZC')
        boss=assert(spawnGroup(1,false,k,nil,{x=-640,y=105}))
        k.encounter.index,k.encounter.next=2,3.5
        refresh()
    end)
    at(4.8,function()
        assert(k.encounter.energy)
        actor(boss,'charge')
        shot(2)
    end)
    at(5.8,function() require('depth').hit(boss,now(),90,{},explorer.hero) end)
    at(6.45,function()
        assert(k.exposed and k.exposed>now())
        actor(boss,'exposed')
        shot(3)
    end)
    local limit=require('buildings').limit
    for i,d in ipairs{{1,0},{0,1},{-1,0},{0,-1},{1,1},{-1,1},{-1,-1},{1,-1}} do
        local t=7.3+(i-1)*1.65
        at(t,function() camera.panTo(pt(limit*d[1],limit*d[2])) end)
        at(t+.8,function() shot(i+3) end)
    end
    local wood,ore
    at(21.1,function()
        for _,n in ipairs(require('grove').nodes) do
            if n.rich then ore=ore or n else wood=wood or n end
        end
        assert(wood and ore)
        camera.panTo(wood.p)
        y3.camera.set_distance(explorer.player,1250,0)
    end)
    local function base(i,n)
        local x,y=y3.game.world_pos_to_camera_pos(n.p)
        trace('FOOT %d %.2f %.2f %.2f %.2f',i,x,1440-y,n.p:get_x(),n.p:get_y())
        shot(i)
    end
    at(22,function() base(12,wood) end)
    at(22.8,function() camera.panTo(ore.p) end)
    at(23.7,function() base(13,ore) end)
    at(24.5,function() camera.panTo(pt(-4800,0)) end)
    at(25.4,function() shot(14) end)
    at(26.2,function()
        camera.panTo(pt(-260,105))
        y3.camera.set_distance(explorer.player,2150,0)
    end)
    local function fly(p,t) y3.camera.linear_move_by_time(explorer.player,p,t,0) end
    at(27,function() trace('LIVING_BEGIN') fly(wood.p,1.65) end)
    at(28.7,function() fly(ore.p,4.5) end)
    at(33.25,function()
        local x,y=ore.p:get_x(),ore.p:get_y()
        fly(pt(x>0 and 4850 or -4850,y>0 and 4350 or -4350),2.65)
    end)
    at(36,function()
        fly(pt(-260,105),4.75)
        trace('RETURN_TO_CAMP')
    end)
    at(41.6,function() trace('LIVING_END') end)
    at(42.5,function() trace('ISOLATED_COMPLETE TOUR') end)
end
