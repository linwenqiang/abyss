-- Isolated optical test. Independent point markers identify the ground, never
-- a child of the plate or the unit socket. No private code in the shipped map.
do
    ecology.seed=PROBE_SEED
    local player,site,actors,marks=nil,y3.point.create(-75,125),{},{}
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local function mark(id,p,unit)
        local tags=require 'world_tags'
        local m=tags.open(player,p)
        tags.caption(m,'+',0,22,{255,0,255})
        marks[#marks+1]=m
        actors[#actors+1]={id=id,u=unit,x=p:get_x(),y=p:get_y()}
        trace('PLATE %s %.2f %.2f',id,p:get_x(),p:get_y())
    end
    at(2,function()
        player=explorer.player
        require('camera_panel').show(false)
        local R=require 'debug_registry'
        for _,key in ipairs{'hero.god','monster.god','build.showHealth','build.instant'} do assert(R.apply(key,true)) end
        info.nextSurvey=math.huge
        clearEnemies()
        command('Q')
        click('LEFT',{player=player,pointing_world_pos=site})
    end)
    at(2.6,function()
        local w=assert(wall.at(site))
        local hero=explorer.hero
        hero:add_state('禁止移动')
        mark('hero',hero:get_point(),hero)
        mark('base',y3.point.create(w.x,w.y))
        for _,a in ipairs{{'fin',-810,-330,'E'},{'ram',-435,-330},{'bell',-30,-330},
                           {'sac',390,-330},{'eel',790,-330},{'boss',550,270,'ZC'},{'core',-740,295}} do
            local id=a[1]
            local k=tide.create(id=='core' and 'bell' or id,a[4])
            if id=='core' then k.core=true end
            local u=spawn(enemy,k.core and 520033 or species[id],a[2],a[3],90,k.size,k.hp,0,k)
            enemies[#enemies+1]=u
            u:add_state('禁止移动')
            u:add_state('无敌')
            u:set_collision_radius(0)
            mark(id,u:get_point(),u)
        end
        refresh()
    end)
    local function check()
        for _,a in ipairs(actors) do
            if a.u then
                local p=a.u:get_point()
                assert(a.u:is_alive() and math.abs(p:get_x()-a.x)<1 and math.abs(p:get_y()-a.y)<1,a.id)
            end
        end
    end
    at(3,function() trace('LIVING_BEGIN PLATE') end)
    for j,z in ipairs{5500,4200,1800} do
        local start=3.05+(j-1)*5.5
        at(start,function()
            assert(camera.setOption('distance',z))
            y3.camera.linear_move_by_time(player,y3.point.create(0,0),0,0)
        end)
        local x,y=0,0
        for i,d in ipairs{{1,0},{0,1},{-1,-1},{1,-1},{-1,0},{0,-1},{1,1},{-1,1}} do
            x,y=x+d[1]*480,y+d[2]*545
            local a,b=x,y
            at(start+.32+(i-1)*.61,function()
                check()
                assert(camera.zoomState()==z)
                trace('TRACK %d %d %.3f %d %d',z,i,now(),a,b)
                y3.camera.linear_move_by_time(player,y3.point.create(a,b),.61,0)
            end)
        end
        at(start+1.48,function() privateFrame(2*j-1) end)
        at(start+4.22,function() privateFrame(2*j) end)
    end
    at(19.55,function()
        check()
        trace('LIVING_END')
        for _,m in ipairs(marks) do require('world_tags').close(m) end
    end)
    at(20.4,function() trace('ISOLATED_COMPLETE PLATE') end)
end
