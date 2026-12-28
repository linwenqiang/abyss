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
    -- 在私桌原有逻辑每次结算前后取样。圆形预警的中心在目标，锁移须比较施法者起点。
    local windup,impacts=nil,{}
    local function inspectCast(unit)
        local b=assert(windup)
        local p=unit:get_point()
        b.drift=math.max(b.drift,((p:get_x()-b.x)^2+(p:get_y()-b.y)^2)^.5)
        b.error=math.max(b.error,math.abs((unit:get_facing()-b.yaw+180)%360-180))
        b.samples=b.samples+1
    end
    local tick=tide.tick
    function tide.tick(t,aim,summon,smash)
        tick(t,aim,summon,function(unit,area)
            inspectCast(unit)
            local b=windup
            assert(b.area==area and not impacts[area.shape])
            local w=assert(wall.at(y3.point.create(225,125)))
            local before=w.hp
            smash(unit,area)
            trace('IMPACT shape=%s samples=%d drift=%.3f error=%.3f delta=%.4f damage=%d',area.shape,
                b.samples,b.drift,b.error,t-b.due,before-w.hp)
            assert(b.samples>=30 and b.drift<.01 and b.error<.0005)
            assert(t>=b.due-.00001 and t-b.due<=.067)
            assert(before-w.hp==area.skill.structure)
            impacts[area.shape]=true
            windup=nil
        end)
        local boss=tide.boss
        if boss and boss.area then
            if not windup then
                local p=boss.unit:get_point()
                windup={x=p:get_x(),y=p:get_y(),area=boss.area,due=boss.due,yaw=boss.yaw,
                    samples=0,drift=0,error=0}
            end
            inspectCast(boss.unit)
        end
    end
    local function capture(i)
        at(.24,function()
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
            privateFrame(i)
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
    at(4,function() apply('game.ore') end)
    at(4.55,function() capture(2) end)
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
        apply('build.baseHp',1500);apply('monster.god',true)
        apply('game.thorn');build(225,125,'Z')
    end)
    at(28.5,function() apply('game.boss') end)
    at(30.6,function()
        assert(info.boss and tide.boss)
        command('KEY_0')
        assert(input.notice=='请先点轮盘解锁该槽')
        trace('BOSS_NOTICE %s',input.notice)
        capture(10)
    end)
    at(33.3,function() capture(11) end)
    at(35,function()
        local boss=tide.boss.unit
        boss:set_hp(boss:get_attr('最大生命')/2)
    end)
    at(35.6,function() assert(tide.boss.called);capture(12) end)
    at(40.45,function() capture(13) end)
    at(47.55,function() capture(14) end)
    at(49.8,function()
        assert(impacts.line and impacts.fan and impacts.circle and not windup)
        apply('game.defaults')
        assert(#grove.nodes==14 and #enemies==0 and not events.snapshot(now()) and wall.count()==0)
        capture(15)
    end)
    at(51.5,function() trace('ISOLATED_COMPLETE F8') end)
end
