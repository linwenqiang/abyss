-- Same screen corner, two lenses, three independent meshes.
do
    ecology.seed=17
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local pt=y3.point.create
    local unit,player,old,new
    at(1.8,function()
        require('camera_panel').show(false)
        player=explorer.player
        old=y3.camera.create_camera(pt(0,0),3470,0,360,69,53.104)
        new=y3.camera.create_camera(pt(0,0),2250,0,360,81,75.244)
    end)
    at(2,function() trace('LIVING_BEGIN SKINS') end)
    for i,data in ipairs{{520027,134293102,1},{520021,134293101,1.5},{520028,134255819,.445}} do
        local t=2.2+(i-1)*5.4
        at(t,function()
            if unit then unit:remove() end
            unit=assert(y3.unit.create_unit(player,data[1],pt(-600,-255),50))
            unit:replace_model(data[2])
            unit:set_scale(data[3])
            unit:set_collision_radius(0)
            unit:set_blood_bar_type('无')
            unit:set_name_show_type('无')
            for _,s in ipairs{'无敌','禁止移动','无法被选中','无法被攻击','禁止普攻'} do unit:add_state(s) end
        end)
        for j,l in ipairs{{3470,2920,1720},{2250,2743,1526}} do
            local start=t+(j-1)*2.7
            at(start+.1,function()
                local lens=j==1 and old or new
                lens:apply(player,0)
                y3.camera.set_distance(player,l[1],0)
                y3.camera.linear_move_by_time(player,pt(-600-l[2]*.68,-255+l[3]*.68),0,0)
            end)
            at(start+.45,function()
                y3.camera.linear_move_by_time(player,pt(-600-l[2],-255+l[3]),.72,0)
            end)
            at(start+1.68,function()
                local a,b=y3.game.world_pos_to_camera_pos(unit:get_point())
                trace('SKIN %d %d %.2f %.2f %s',i,j,a,1440-b,unit:get_model())
                privateFrame(2*i+j-2)
            end)
        end
    end
    at(18.5,function() trace('LIVING_END');unit:remove() end)
    at(19.5,function() trace('ISOLATED_COMPLETE SKINS') end)
end
