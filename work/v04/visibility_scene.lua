-- Only the guarded private copy receives this scene.
do
    ecology.seed=PROBE_SEED
    local player
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local pt=y3.point.create
    local probe
    local function move(x,y,t)
        y3.camera.linear_move_by_time(player,pt(x,y),t,0)
    end
    at(2,function()
        player=explorer.player
        local R=require 'debug_registry'
        assert(R.apply('hero.god',true))
        assert(R.apply('monster.god',true))
        require('camera_panel').show(false)
        trace('LIVING_BEGIN zoom=%s seed=%d count=%d',camera.zoomState(),ecology.seed,#enemies)
        for i,n in ipairs(grove.nodes) do trace('RESOURCE id=%d x=%.1f y=%.1f model=%d',i,n.p:get_x(),n.p:get_y(),n.u:get_model()) end
    end)
    at(2.3,function()
        command('Q')
        click('LEFT',{player=player,pointing_world_pos=pt(-75,125)})
        trace('LAND state=%s',input.building)
    end)
    local dirs={{1,0},{0,1},{-1,-1},{1,-1},{-1,0},{0,-1},{1,1},{-1,1}}
    local x,y=-260,105
    for i,d in ipairs(dirs) do
        at(5.8+(i-1)*.62,function()
            x,y=x+d[1]*570,y+d[2]*620
            trace('PAN %d x=%d y=%d',i,x,y)
            move(x,y,.62)
        end)
    end
    local function shot(i)
        local g=y3.camera.get_attr_integer
        trace('VIEW shot=%d count=%d far=%s eye=%s',i,#enemies,g('far'),g('focus_distance'))
        privateFrame(i)
    end
    at(3.35,function() shot(1) end)
    at(9.2,function() shot(2) end)
    -- Constant skin and coordinate. No patrol or destruction can affect this witness.
    at(11,function()
        probe=assert(y3.unit.create_unit(player,520028,pt(-650,105),50))
        probe:replace_model(134293116)
        probe:set_scale(1.42)
        probe:set_collision_radius(0)
        probe:set_blood_bar_type('无')
        probe:set_name_show_type('无')
        for _,s in ipairs{'无敌','禁止移动','无法被选中','无法被攻击'} do probe:add_state(s) end
    end)
    local k
    at(10.8,function() k=camera.zoomState()/5500 end)
    at(11.08,function()
        y3.ltimer.loop_frame(1,function(timer)
            if not probe or not probe:is_exist() then timer:remove();return end
            local a,b=y3.game.world_pos_to_camera_pos(probe:get_point())
            local f=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
            if a and b then trace('SCAN %.3f %.2f %.2f %.2f %.2f',now(),a,b,f:get_x(),f:get_y()) end
        end)
    end)
    for i,d in ipairs{{-1,-1},{1,-1},{1,1},{-1,1}} do
        local t=11.2+(i-1)*2.15
        local function corner(f) return -650-d[1]*k*f*(d[2]<0 and 2743 or 2000),105-d[2]*k*f*(d[2]<0 and 1526 or 494) end
        at(t,function() local a,b=corner(.65);move(a,b,0) end)
        at(t+.15,function() local a,b=corner(1);move(a,b,.63) end)
        at(t+.91,function()
            local p=probe:get_point()
            local x,y=y3.game.world_pos_to_camera_pos(p)
            trace('WITNESS %d model=%s u=%.2f v=%.2f x=%.1f y=%.1f',i,probe:get_model(),x,y,p:get_x(),p:get_y())
            shot(i+2)
        end)
    end
    at(19.1,function() trace('LIVING_END');probe:remove() end)
    at(20.1,function() trace('ISOLATED_COMPLETE VISIBILITY') end)
end
