-- 私桌压测专用。前两局逐步加量，第三局起反复施加相同满载负荷，采样窗口内不截图。
do
    local R=require 'debug_registry'
    local rings=require 'tower_ring'
    local health=require 'structure_health'
    local control=require 'camera_panel'
    local totalRounds=9
    local function apply(id,value) assert(R.apply(id,value),id) end
    local function pt(x,y) return y3.point.create(x,y) end
    local gun,guard=pt(225,125),pt(-25,125)
    local function build(site)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=site})
        assert(input.building=='work',tostring(wall.status()))
    end
    local function capture(i)
        local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
        local u=explorer.hero:get_point()
        trace('P0SIZE %d %d %d',i,w,h)
        trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),explorer.hero:get_id(),u:get_x(),u:get_y(),
            c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
        GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
    end
    local function onScreen()
        local n,models=0,{}
        local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
        for _,u in ipairs(enemies) do
            if live(u) then
                local x,y=y3.game.world_pos_to_camera_pos(u:get_point())
                if x and x>0 and x<width and y>0 and y<height then n=n+1 end
                local key=tonumber(u:get_model())
                assert(key==tide.get(u).model)
                models[key]=true
            end
        end
        local kinds=0
        for _ in pairs(models) do kinds=kinds+1 end
        return n,kinds
    end
    local function summary(i,n)
        local shown,kinds=onScreen()
        local w=assert(wall.at(gun))
        local e=assert(events.snapshot(now()))
        local q,fx=wall.transients(),rings.transients()
        trace('STRESS_VIEW cycle=%d live=%d onScreen=%d models=%d slots=%d slows=%d event=%s:%s bolts=%d ui=%d',
            i,#enemies,shown,kinds,meme.count(w),q.slows,e.id,e.phase,fx.bolts,fx.visible)
        assert(shown==n and #enemies==n and kinds==4 and meme.count(w)==6)
        assert(e.id=='surge' and e.phase=='active' and q.slows>0 and fx.visible>0)
    end
    local function spawn(n)
        local types={'fin','ram','bell'}
        local gems={'G','Z','C','E','X','F'}
        arrival=now()
        assert(spawnGroup(1,true,tide.create('boss','ZC'),nil,{x=525,y=125}))
        for i=1,n-1 do
            local k=tide.create(types[1+(i-1)%3],gems[1+(i-1)%6])
            local x,y=-455+((i-1)%6)*190,-285+math.floor((i-1)/6)*195
            assert(spawnGroup(1,true,k,nil,{x=x,y=y}))
        end
        assert(#enemies==n and #tide.bosses==1)
        camera.panTo(pt(45,105))
    end
    local cycle,stageIndex,start,nextAt=0,0,0,3
    local n,stats
    local function timeNs() return python.debug_ns_timestamp() end
    -- 前三轮统计函数墙钟耗时。子项属于 defend / paint 的时间，不可与父项相加。
    local cpu,calls={},{}
    local function measure(name,fn)
        local function finish(begin,...)
            cpu[name]=(cpu[name] or 0)+(timeNs()-begin)
            calls[name]=(calls[name] or 0)+1
            return ...
        end
        return function(...)
            if not stats or cycle>3 then return fn(...) end
            local begin=timeNs()
            return finish(begin,fn(...))
        end
    end
    local function attach(obj,name)
        obj[name]=measure(name,obj[name])
    end
    attach(wall,'defend')
    attach(wall,'hunt')
    attach(spacing,'assign')
    attach(rings,'draw')
    health.draw=measure('health',health.draw)
    attach(battleMap,'scan')
    attach(grove,'step')
    local function observe(stop)
        local ns=timeNs()
        local s=stats
        local dt=(ns-s.last)/1000000
        s.last=ns
        s.deltas[#s.deltas+1]=dt
        local fx=rings.transients()
        s.maxBolts=math.max(s.maxBolts,fx.bolts)
        s.maxUI=math.max(s.maxUI,fx.visible)
        s.heap=math.max(s.heap,collectgarbage('count'))
        if not stop then return end
        local frames=#s.deltas
        table.sort(s.deltas)
        local realtime=(ns-s.first)/1000000000
        trace('STRESS_TIMING cycle=%d count=%d configured=%d frames=%d game=%.4f real=%.4f hz=%.3f p50=%.3f p95=%.3f p99=%.3f max=%.3f bolts=%d ui=%d heapKB=%.1f',
            cycle,n,GameAPI.api_get_logic_fps(),frames,now()-s.game,realtime,frames/realtime,
            s.deltas[math.ceil(frames*.5)],s.deltas[math.ceil(frames*.95)],s.deltas[math.ceil(frames*.99)],s.deltas[frames],
            s.maxBolts,s.maxUI,s.heap)
        assert(s.maxBolts>=3 and s.maxUI>0)
        if cycle<=3 then
            for _,name in ipairs({'defend','hunt','assign','draw','health','scan','step','hud'}) do
                trace('STRESS_CPU cycle=%d name=%s calls=%d ms=%.2f',cycle,name,calls[name] or 0,(cpu[name] or 0)/1e6)
            end
            cpu,calls={},{}
        end
        stats=nil
    end
    local function run(timer)
        local t=now()
        if stats then observe(t-start>=12.5) end
        if t<nextAt then return end
        stageIndex=stageIndex+1
        if stageIndex==1 then
            cycle=cycle+1
            n=math.min(30,15+5*cycle)
            if cycle==1 then
                hud=measure('hud',assert(hud))
                apply('game.defaults')
                apply('game.pause',true)
                apply('build.instant',true)
                apply('build.invincible',true)
                apply('hero.god',true)
                apply('monster.max',5000)
                control.show(false)
            end
            start=t
            trace('STRESS_LOAD cycle=%d count=%d',cycle,n)
            apply('game.all')
            apply('game.pulse')
            apply('game.surge')
            build(gun)
            nextAt=start+.5
        elseif stageIndex==2 then
            local w=assert(wall.at(gun))
            assert(wall.selection()==w)
            for i=3,6 do apply('game.expand') end
            for i,k in ipairs({'G','F','C','X','E','Z'}) do command(k,i) end
            assert(meme.count(w)==6)
            build(guard)
            nextAt=start+1
        elseif stageIndex==3 then
            local w=assert(wall.at(guard))
            command('C',1)
            assert(meme.has(w,'C'))
            apply('build.hp',52)
            wall.select(wall.at(gun))
            spawn(n)
            nextAt=start+4.5
        elseif stageIndex==4 then
            summary(cycle,n)
            capture(2*cycle-1)
            nextAt=start+5.5
        elseif stageIndex==5 then
            local ns=timeNs()
            stats={first=ns,last=ns,deltas={},game=t,maxUI=0,maxBolts=0,heap=0}
            nextAt=start+12.7
        elseif stageIndex==6 then
            summary(cycle,n)
            capture(2*cycle)
            nextAt=start+13.7
        elseif stageIndex==7 then
            command('INTERNAL_RESET')
            local q,fx=wall.transients(),rings.transients()
            assert(q.timers==0 and not q.draft and not q.paths and not q.quote and q.popup==0 and q.slows==0)
            assert(fx.bolts==0 and fx.fields==0 and fx.visible==0 and not fx.event and not health.layout)
            assert(not tide.boss and tide.pendingDeaths()==0 and not pointer.pending() and wall.count()==0)
            assert(#enemies==0 and not events.snapshot(t) and #grove.nodes==14 and #info.map.points==20)
            nextAt=start+15
        elseif stageIndex==8 then
            assert(wall.wood()==8 and meme.bag.G==1 and meme.bag.X==1 and next(input.pending)==nil)
            collectgarbage('collect')
            collectgarbage('collect')
            trace('STRESS_CLEAN cycle=%d heapKB=%.1f fxPool=%d trees=%d map=%d actors=%d',
                cycle,collectgarbage('count'),rings.transients().pool,#grove.nodes,#info.map.points,#enemies)
            if cycle==totalRounds then capture(cycle*2+1) else stageIndex=0 end
            -- 重开后保持空场 4.5 秒，给原生延迟释放与多次进程采样留出固定窗口。
            nextAt=start+19.5
        else
            timer:remove()
            trace('ISOLATED_COMPLETE STRESS %d',cycle)
        end
    end
    y3.ltimer.loop_frame(1,function(timer)
        local ok,err=xpcall(run,debug.traceback,timer)
        if not ok then timer:remove();trace('FRAME_ERROR %s',tostring(err)) end
    end)
end
