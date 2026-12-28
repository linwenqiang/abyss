-- Only appended to an isolated build. No user input, no settings writes.
do
    local R=require 'debug_registry'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function apply(id,v) assert(R.apply(id,v),id) end
    local function shot(i)
        trace('TIDE camera=%d alive=%d',i,#enemies)
        privateFrame(i)
    end
    local site=y3.point.create(225,125)
    local function prepare(key)
        apply('game.defaults')
        apply('game.pause',true)
        apply('build.instant',true)
        apply('build.baseHp',1500)
        apply('build.showHealth',true)
        apply('hero.god',true)
        apply('monster.god',true)
        require('camera_panel').show(false)
        if key=='Z' then apply('game.thorn') end
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=site})
        at(.5,function()
            if key then command(key,1) end
            wall.select(nil)
            assert(wall.at(site))
        end)
    end
    local old=tide.tick
    local observed={}
    function tide.tick(t,aim,summon,smash)
        old(t,aim,summon,function(u,a)
            local w=wall.at(site)
            local before=w and w.hp or 0
            smash(u,a)
            trace('TIDE strike=%s damage=%g t=%.3f',a.shape,before-(w and w.hp or 0),t)
            local n=({line=2,circle=4,fan=6})[a.shape]
            if not observed[n] then
                observed[n]=true
                at(.1,function() shot(n) end)
            end
        end)
        local b=tide.boss
        if b and b.area then
            local a=b.area
            local n=({line=1,circle=3,fan=5})[a.shape]
            if not observed[n] then
                observed[n]=true
                trace('TIDE warning=%s due=%.3f time=%.3f',a.shape,b.due,t)
                at(a.skill.windup*.26,function() shot(n) end)
            end
        end
    end
    at(3,function() prepare() end)
    at(4,function() apply('game.boss') end)
    at(18,function()
        local u=tide.boss.unit
        u:set_hp(u:get_attr('最大生命')*.45)
    end)
    at(22,function() command('INTERNAL_RESET');prepare('Z') end)
    at(23,function() apply('game.boss') end)
    at(29,function()
        apply('monster.god',false)
        local w=assert(wall.at(site))
        local u=tide.boss.unit
        local hp=u:get_hp()
        meme.reflect(w,u,w.unit)
        trace('TIDE counter damage=%g base=%g',hp-u:get_hp(),meme.effects(w).reflect)
        at(.14,function() shot(7) end)
    end)
    at(30.35,function() shot(8) end)
    at(31,function() command('INTERNAL_RESET');prepare('X') end)
    local function add(id,x,y)
        return assert(spawnGroup(1,true,tide.create(id),nil,{x=x,y=y}))
    end
    local sac,eel
    at(32,function()
        arrival=now()
        eel=add('eel',425,120)
        sac=add('sac',-45,-145)
        add('ram',260,360)
        add('bell',570,285)
        add('fin',195,-95)
    end)
    at(33.05,function() shot(9) end)
    at(34,function()
        apply('monster.god',false)
        sac:kill_by(explorer.hero)
        require('depth').hit(eel,now(),1,{cutCast=true},explorer.hero)
    end)
    at(34.35,function() shot(10) end)
    at(35.65,function() shot(11) end)
    at(36.95,function() shot(12) end)
    at(38,function()
        command('INTERNAL_RESET')
        prepare('X')
    end)
    at(39,function()
        apply('game.boss')
        for i=1,29 do add(({'fin','ram','bell','sac','eel'})[1+i%5],-1000+i%6*230,-600+math.floor(i/6)*265) end
        trace('LOAD_BEGIN count=%d',#enemies)
    end)
    at(41,function()
        local ns=python.debug_ns_timestamp
        local start=ns()
        local last,dt=start,{}
        y3.ltimer.loop_frame(1,function(timer)
            local cur=ns()
            dt[#dt+1]=(cur-last)/1e6
            last=cur
            if #dt==240 then
                timer:remove()
                table.sort(dt)
                trace('LOAD_END count=%d frames=%d hz=%.3f p95=%.2f p99=%.2f max=%.2f',#enemies,#dt,#dt*1e9/(cur-start),dt[228],dt[238],dt[240])
            end
        end)
    end)
    at(49.45,function()
        -- Reproduce simultaneous statuses using the normal display handlers after timing.
        local w=assert(wall.at(site))
        meme.flash(w,'棘甲反伤 -24')
        local k=tide.get(enemies[2])
        k.stunned=now()+.8
        local b=tide.boss
        b.kind.exposed=now()+1.2
        for i=2,6 do tide.hurt(enemies[i],now(),w) end
        trace('DENSE actors=%d cues=reflect,stun,expose,hurt',#enemies)
        at(.083,function() shot(13) end)
    end)
    at(51,function()
        command('INTERNAL_RESET')
        assert(#enemies==0 and not tide.boss and not require('depth').pending())
        trace('ISOLATED_COMPLETE TIDE')
    end)
end
