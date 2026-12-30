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

    local nodes={}
    local function zone(p)
        local x,y=p:get_x(),p:get_y()
        if x>1590+125*math.sin(y/540) then return 3 end
        if y< -960+110*math.sin(x/410) and x> -1820+145*math.cos(y/600) then return 2 end
        return 1
    end
    local function target(i,n)
        local x,y=y3.game.world_pos_to_camera_pos(n.p)
        trace('FUSION_NODE shot=%d zone=%d x=%.2f y=%.2f screen=%.2f,%.2f model=%s left=%d',i,zone(n.p),n.p:get_x(),n.p:get_y(),x,1440-y,n.u:get_model(),n.left)
        shot(i)
    end
    at(21,function()
        for _,n in ipairs(grove.nodes) do
            local z=zone(n.p)
            local slot=z*2-(n.rich and 0 or 1)
            trace('UNIFIED slot=%d x=%.2f y=%.2f model=%s',slot,n.p:get_x(),n.p:get_y(),n.u:get_model())
            if not nodes[slot] or n.group and ({[3]=5,[4]=6,[5]=1,[6]=7})[slot]==n.group.index then nodes[slot]=n end
        end
    end)
    for i,p in ipairs{{-1830,-2940},{1660,-3230},{1560,2640}} do
        at(21.2+(i-1)*1.7,function() camera.panTo(pt(p[1],p[2])) end)
        at(22+(i-1)*1.7,function() shot(11+i) end)
    end
    for i=1,6 do
        local t=26.3+(i-1)*1.65
        at(t,function() camera.panTo(assert(nodes[i]).p) end)
        at(t+.76,function() target(i+14,nodes[i]) end)
    end
    at(36.3,function() camera.panTo(pt(-260,105)) end)
    local function glide(x,y,t)
        y3.camera.linear_move_by_time(explorer.player,pt(x,y),t,0)
    end
    at(37.2,function()
        if require('release_notes')[1]:find('10002') then trace('LIVING_BEGIN') end
        glide(-2280,-2130,3.0)
    end)
    at(40.25,function() glide(130,-4110,3.0) end)
    at(43.30,function() glide(3150,-3000,3.0) end)
    at(46.35,function() glide(4080,880,3.05) end)
    at(49.45,function() glide(-260,105,2.60) end)
    at(54.9,function() trace('LIVING_END') end)
    at(55.6,function()
        for _,n in ipairs(nodes) do
            for j=1,n.left do assert(grove.devour(n.p,now(),1)) end
            assert(n.left==0)
        end
    end)
    for i=1,6 do
        local t=56.4+(i-1)*1.65
        at(t,function() camera.panTo(nodes[i].p) end)
        at(t+.76,function() target(i+20,nodes[i]) end)
    end
    for i=1,3 do
        local t=71+(i-1)*1.65
        at(t,function() camera.panTo(nodes[2*i-1].p) end)
        at(t+.76,function()
            local n=nodes[2*i-1]
            assert(n.left>0)
            target(i+26,n)
        end)
    end
    at(78,function() trace('ISOLATED_COMPLETE FUSION') end)
end
