do
    local p,r=require 'camera_panel',require 'debug_registry'
    local function at(t,f)
        y3.timer.wait(t,function()
            local ok,err=xpcall(f,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function capture(i)
        at(.18,function()
            local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
            local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
            local u=hero:get_point()
            trace('P0SIZE %d %d %d',i,w,h)
            trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),hero:get_id(),u:get_x(),u:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
            GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
        end)
    end
    local function apply(id,v) assert(r.apply(id,v)) end

    -- 同一出生点、同一开阔地。只操作建造与开波，怪物全程自行选路、选敌、出手。
    local cases={'plain','Z','X'}
    local function run(i)
        if i>#cases then trace('ISOLATED_COMPLETE F8');return end
        apply('game.restart')
        apply('game.pause',true)
        apply('build.remote',true)
        apply('build.instant',true)
        p.show(false)
        local site=y3.point.create(225,125)
        assert(wall.begin(player,hero,'wall'))
        assert(wall.place(site))
        at(.6,function()
            local w=assert(wall.at(site))
            click('LEFT',{player=player,pointing_world_pos=site})
            assert(wall.selection()==w)
            local k=cases[i]
            if i>1 then command(k);assert(w.socket==k) end
            apply('game.now')
            local enemy=enemies[1]
            local started,seen=now(),0
            trace('NATURAL_START case=%s wall=%d actor=%d hp=%g',k,w.id,enemy:get_id(),w.hp)
            local function observe()
                local list=wall.hits()
                assert(now()-started<32,'timeout '..k)
                while seen<#list do
                    seen=seen+1
                    local hit=list[seen]
                    assert(hit.target==w.id and hit.source==enemy:get_id() and hit.actual==18)
                    if seen>1 then assert(hit.time-list[seen-1].time<2.4,'lost contact') end
                    if seen==1 or seen==3 then capture(3*i-(seen==1 and 2 or 1)) end
                end
                if wall.valid(w) and live(enemy) then at(.1,observe);return end
                trace('NATURAL_END case=%s hits=%d hp=%g enemy=%g',k,seen,w.hp,hp(enemy))
                assert(seen>=3 and (i==1 and w.hp==0 or i>1 and w.hp>0 and not live(enemy)))
                capture(3*i)
                at(1.5,function() run(i+1) end)
            end
            observe()
        end)
    end
    at(3,function() run(1) end)
end
