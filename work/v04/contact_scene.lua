-- 单个敌人直面开拓者，测原生普攻从出手到实际扣血。全程不移动用户输入。
do
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    for i,case in ipairs({{'bell',150},{'bell',630},{'ram',540},{'fin',410}}) do
        at(3+(i-1)*7,function()
            command('INTERNAL_RESET')
            require('camera_panel').show(false)
            arrival=now()
            local u=assert(spawnGroup(1,true,tide.create(case[1]),nil,{x=-260+case[2],y=105}))
            local before=u:get_hp()
            local p=u:get_point()
            trace('CONTACT_START i=%d kind=%s x=%.1f y=%.1f',i,case[1],p:get_x(),p:get_y())
            click('RIGHT',{player=explorer.player,unit=u,pointing_world_pos=p})
            at(2.35,function()
                local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
                local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
                local q=explorer.hero:get_point()
                trace('CONTACT_SAMPLE i=%d t=%.2f gap=%.2f range=%g moving=%s order=%s',i,now(),live(u) and dist(q,u:get_point()) or -1,
                    explorer.hero:get_attr('攻击范围'),tostring(explorer.hero:is_moving()),input.order)
                trace('P0SIZE %d %d %d',i,w,h)
                trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),explorer.hero:get_id(),q:get_x(),q:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
                GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
            end)
            at(6,function()
                local after=hp(u)
                trace('CONTACT_TEST i=%d kind=%s hits=%d hp=%d->%d ok=%s',i,case[1],input.hits,before,after,tostring(after<before and input.hits>0))
            end)
        end)
    end
    at(30.8,function() trace('ISOLATED_COMPLETE F8') end)
end
