-- 仅注入带校验的私桌副本。时间为本场景逻辑秒，所有操作都直接经过游戏处理器。
do
    local R=require 'debug_registry'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function apply(id,v) assert(R.apply(id,v)) end
    local function capture(i)
        at(.24,function()
            local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
            local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
            local u=explorer.hero:get_point()
            local view=info.map
            local e=events.snapshot(now())
            local counts={}
            for _,p in ipairs(view.points) do counts[p.kind]=(counts[p.kind] or 0)+1 end
            local b=tide.boss
            local k=b and b.area
            local boosted=0
            for _,v in ipairs(enemies) do
                if live(v) and tide.get(v).surge then boosted=boosted+1 end
            end
            trace('WORLD frame=%d event=%s phase=%s marks=%d trees=%d gate=%d base=%d enemy=%d elite=%d boss=%d dir=%s boost=%d skill=%s wood=%d',
                i,e and e.id or '-',e and e.phase or '-',#view.points,counts.wood or 0,counts.gate or 0,counts.base or 0,
                counts.enemy or 0,counts.elite or 0,counts.boss or 0,view.direction or '-',boosted,k and k.shape or '-',wall.wood())
            if k then
                local p=b.unit:get_point()
                trace('LOCK shape=%s yaw=%.3f error=%.3f x=%.2f y=%.2f',k.shape,b.yaw,
                    math.abs((b.unit:get_facing()-b.yaw+180)%360-180),p:get_x(),p:get_y())
            end
            trace('P0SIZE %d %d %d',i,w,h)
            trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),explorer.hero:get_id(),u:get_x(),u:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
            GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
        end)
    end
    local function build(x,y,key)
        local p=y3.point.create(x,y)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=p})
        at(.4,function()
            local w=assert(wall.at(p),'no base at '..x..','..y)
            assert(wall.selection()==w)
            command(key,1)
            assert(meme.has(w,key))
        end)
    end
    local function prepare()
        apply('game.defaults')
        apply('game.pause',true)
        apply('build.instant',true)
        apply('build.showHealth',true)
        apply('hero.god',true)
        require('camera_panel').show(false)
    end
    at(3,function() prepare();capture(1) end)
    at(4,function() apply('game.ore');capture(2) end)
    at(5,function() build(-925,325,'G') end)
    at(6,function() build(225,125,'X') end)
    at(9.8,function()
        assert(#grove.nodes==15 and events.snapshot(now()).gain>=2)
        capture(3)
    end)
    at(11,function()
        camera.panTo(y3.point.create(-340,705))
        apply('game.raid')
        apply('monster.god',true)
        apply('game.swift')
        build(-475,975,'X')
    end)
    at(12.3,function() capture(4) end)
    at(15.45,function()
        local elite=enemies[#enemies]
        assert(live(elite) and meme.has(tide.get(elite),'F'))
        click('LEFT',{player=explorer.player,unit=elite,pointing_world_pos=elite:get_point()})
        capture(5)
    end)
    at(16.2,function() apply('monster.god',false);apply('build.damage',400) end)
    at(17.4,function() assert(meme.bag.F==1);capture(6) end)
    at(18.7,function()
        camera.panTo(explorer.hero:get_point())
        apply('build.damage',15)
        apply('monster.god',true)
        apply('monster.frozen',true)
        apply('game.surge');apply('game.index',3);apply('game.jump')
        capture(7)
    end)
    at(20,function() camera.panTo(y3.point.create(-2490,105)) end)
    at(20.4,function() capture(16) end)
    at(21.3,function() camera.center() end)
    at(23,function() capture(8) end)
    at(24,function() apply('monster.frozen',false) end)
    at(25.65,function() capture(9) end)
    at(27.3,function()
        prepare()
        apply('build.invincible',true);apply('monster.god',true)
        apply('game.thorn');build(225,125,'Z')
    end)
    at(28.5,function() apply('game.boss') end)
    at(30.6,function() capture(10) end)
    at(33.3,function() capture(11) end)
    at(35,function()
        local boss=tide.boss.unit
        boss:set_hp(boss:get_attr('最大生命')/2)
    end)
    at(35.6,function() assert(tide.boss.called);capture(12) end)
    at(40.45,function() capture(13) end)
    at(47.55,function() capture(14) end)
    at(49.8,function()
        apply('game.defaults')
        assert(#grove.nodes==14 and #enemies==0 and not events.snapshot(now()) and wall.count()==0)
        capture(15)
    end)
    at(51.5,function() trace('ISOLATED_COMPLETE F8') end)
end
