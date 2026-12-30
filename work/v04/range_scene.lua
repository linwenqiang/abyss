-- Original 5500 lens, measured at two azimuths. Range in world centimetres.
do
    ecology.seed=17
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local pt=y3.point.create
    local unit,player,lens
    at(1.8,function()
        require('camera_panel').show(false)
        player=explorer.player
        unit=assert(y3.unit.create_unit(player,520028,pt(-650,105),50))
        unit:replace_model(134293116)
        unit:set_scale(1.42)
        unit:set_collision_radius(0)
        unit:set_blood_bar_type('无')
        unit:set_name_show_type('无')
        for _,s in ipairs{'无敌','禁止移动','无法被选中','无法被攻击'} do unit:add_state(s) end
        lens=y3.camera.create_camera(pt(-260,105),3470,0,360,69,53.104)
        lens:apply(player,0)
        y3.camera.set_distance(player,3470,0)
    end)
    at(2.35,function() trace('LIVING_BEGIN RANGE') end)
    local pitch=math.rad(69)
    local cy=3470*math.cos(pitch)
    local cz=3470*math.sin(pitch)
    for j,y in ipairs({1720,1500}) do
        for i=0,30 do
            local r=4960+i*12
            local dx=math.sqrt(r*r-cz*cz-(cy+y)^2)
            local t=2.7+(j-1)*7.5+i*.23
            at(t,function()
                y3.camera.linear_move_by_time(player,pt(-650+dx,105+y),0,0)
            end)
            at(t+.13,function()
                local p=unit:get_point()
                local a,b=y3.game.world_pos_to_camera_pos(p)
                local f=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
                local dist=math.sqrt((p:get_x()-f:get_x())^2+(cy+f:get_y()-p:get_y())^2+cz*cz)
                trace('RANGE %d %.2f %.2f %.2f %.3f %s',j,dist,a,1440-b,now(),unit:get_model())
                if i==3 or i==16 or i==28 then privateFrame((j-1)*3+(i==3 and 1 or i==16 and 2 or 3)) end
            end)
        end
    end
    at(17.8,function() trace('LIVING_END');unit:remove() end)
    at(18.6,function() trace('ISOLATED_COMPLETE RANGE') end)
end
