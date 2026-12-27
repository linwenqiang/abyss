-- 单个敌人直面开拓者，测原生普攻从出手到实际扣血。全程不移动用户输入。
do
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local photo=privateFrame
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
                local q=explorer.hero:get_point()
                trace('CONTACT_SAMPLE i=%d t=%.2f gap=%.2f range=%g moving=%s order=%s',i,now(),live(u) and dist(q,u:get_point()) or -1,
                    explorer.hero:get_attr('攻击范围'),tostring(explorer.hero:is_moving()),input.order)
                photo(i)
            end)
            at(6,function()
                local after=hp(u)
                trace('CONTACT_TEST i=%d kind=%s hits=%d hp=%d->%d ok=%s',i,case[1],input.hits,before,after,tostring(after<before and input.hits>0))
            end)
        end)
    end
    -- 观测生产攻击动作与防御计时器，不制造伤害。捕捉 4 种怪物的峰帧和 1 次走位落空。
    local attack,defend,probe=tide.attack,wall.defend
    function tide.attack(u,t,interval,peak)
        local delay=attack(u,t,interval,peak)
        if probe and probe.u==u and not probe.start then
            local b=probe
            b.start,b.due,b.before=t,t+delay,explorer.hero:get_hp()
            trace('MOTION kind=%s i=%d began=%.3f due=%.3f gap=%.1f',b.kind,b.id,t,b.due,dist(u:get_point(),explorer.hero:get_point()))
            if b.dodge then
                at(.05,function() click('RIGHT',{player=explorer.player,pointing_world_pos=y3.point.create(-1175,105)}) end)
            end
            at(delay-.1,function() photo(b.id+4) end)
        end
        return delay
    end
    function wall.defend(t,...)
        local b=probe
        local measuring=b and b.start and not b.done
        if measuring and t+.00001<b.due then
            b.seen=b.seen+1
            if math.abs(explorer.hero:get_hp()-b.before)>.01 then b.early=true end
        end
        defend(t,...)
        if measuring and t+.00001>=b.due then
            b.done=true
            local damage=b.before-explorer.hero:get_hp()
            local shift=dist(b.anchor,explorer.hero:get_point())
            trace('HERO_IMPACT i=%d kind=%s frames=%d early=%s due=%.3f delta=%.4f gap=%.1f damage=%.2f counters=%d moved=%.2f',
                b.id,b.kind,b.seen,tostring(b.early),b.due,t-b.due,dist(b.u:get_point(),explorer.hero:get_point()),damage,input.counters,shift)
            b.valid=not b.early and b.seen>=4 and t-b.due<=.067 and
                ((not b.dodge and shift<.01 and damage>0 and input.counters==1) or (b.dodge and shift>200 and damage==0 and input.counters==0))
        end
    end
    for i,kind in ipairs({'fin','ram','bell','boss','bell'}) do
        at(31+(i-1)*6,function()
            command('INTERNAL_RESET')
            require('camera_panel').show(false)
            arrival=now()
            command('S')
            local k=tide.create(kind)
            local u=assert(spawnGroup(1,true,k,nil,{x=-260+(kind=='boss' and 225 or kind=='bell' and 440 or 105),y=105}))
            probe={u=u,id=i,kind=kind,anchor=explorer.hero:get_point(),seen=0,dodge=i==5,early=false}
            at(5.4,function()
                local b=probe
                trace('MELEE_TEST i=%d kind=%s gap=%.1f fired=%s valid=%s',i,kind,dist(u:get_point(),explorer.hero:get_point()),
                    tostring(b.start~=nil),tostring(b.valid))
                assert(b.valid,'melee '..kind)
                probe=nil
            end)
        end)
    end
    -- 两只同种怪同帧出手。第一个受击链弧足以杀死其中一只，两种入场顺序必须相同。
    local R=require 'debug_registry'
    for weak=1,2 do
        at(61+(weak-1)*5,function()
            assert(R.apply('game.defaults'))
            require('camera_panel').show(false)
            assert(R.apply('monster.frozen',true))
            assert(R.apply('game.arc'))
            command('F')
            command('S')
            arrival=now()
            local pair={}
            local starts={}
            for i=1,2 do
                local u=assert(spawnGroup(1,true,tide.create('fin'),nil,{x=i==1 and -365 or -155,y=105}))
                pair[i]=u
                if i==weak then u:set_hp(10) end
            end
            local strike=tide.attack
            function tide.attack(u,t,...)
                if not starts[u] then starts[u]=t end
                return strike(u,t,...)
            end
            at(3.35,function()
                tide.attack=strike
                local delta=math.abs(assert(starts[pair[1]])-assert(starts[pair[2]]))
                trace('SYNC_IMPACT weak=%d delta=%.4f hero=%d counters=%d survivor=%d victim=%s',weak,
                    delta,hp(explorer.hero),input.counters,hp(pair[3-weak]),tostring(live(pair[weak])))
                assert(delta<.0001 and hp(explorer.hero)==298 and input.counters==2)
                assert(not live(pair[weak]) and hp(pair[3-weak])==58)
                photo(9+weak)
            end)
        end)
    end
    at(70.5,function() trace('ISOLATED_COMPLETE F8') end)
end
