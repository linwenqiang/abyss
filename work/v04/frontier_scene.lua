-- Private deterministic branch coverage. Timers accelerated only at the two event boundaries.
do
    ecology.seed=17
    local R=require 'debug_registry'
    local pt=y3.point.create
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR t=%s %s',t,err) end
        end)
    end
    local function setup()
        require('camera_panel').show(false)
        assert(R.apply('hero.god',true))
        assert(R.apply('build.instant',true))
        assert(R.apply('build.remote',true))
    end
    local function gather(n)
        local h=explorer.hero
        local dest=assert(wall.harvestPoint(h:get_point(),n.p))
        h:set_point(dest,false)
        camera.panTo(n.p)
        assert(grove.begin(n,now()))
    end
    local function inspect(i)
        trace('FRONTIER frame=%d wood=%d ore=%d done=%d forms=%d distance=%s',i,wall.wood(),tech.ore,info.world.tide.done,wall.count(),tostring(camera.snapshot().distance))
        privateFrame(i)
    end
    local s
    at(2,function()
        setup()
        command('G',1)
        gather(grove.nodes[1])
    end)
    at(5,function() assert(wall.wood()>8 and tech.ore==0);inspect(1) end)
    at(6,function()
        grove.stop()
        gather(info.world.groups[4].resources[1].node)
    end)
    at(10,function() assert(tech.ore>0);inspect(2) end)
    at(11,function()
        grove.stop()
        local wood,ore=wall.wood(),tech.ore
        command('TECH');command('TRADE');command('TECH')
        assert(tech.ore==0 and wall.wood()==wood+ore*3)
        s=info.world.tide
        s.next=0
    end)
    at(12,function() camera.panTo(s.core:get_point()) end)
    at(13,function()
        assert(#s.keys==2 and info.map.event)
        trace('SOURCE keys=%s radius=%.2f',s.keys,s.core:get_collision_radius())
        inspect(3)
    end)
    at(14,function() s.g.units[1].u:kill_by(explorer.hero) end)
    at(15,function() assert(#s.keys==1);trace('STARVE keys=%s',s.keys);inspect(4) end)
    at(16,function() s.core:kill_by(explorer.hero) end)
    at(16.6,function() assert(s.done==1 and not s.boss);inspect(5) end)
    at(18,function()
        reset()
        setup()
        s=info.world.tide
        assert(s.done==0 and tech.ore==0)
        wall.addWood(36,'验收')
        command('TECH')
    end)
    local sites={pt(-75,125),pt(-525,125),pt(-275,425)}
    for i,p in ipairs(sites) do
        at(18+i,function()
            command('Q')
            for _,q in ipairs{p,pt(-275,-125),pt(-625,125),pt(-75,425),pt(225,125),pt(-275,625)} do
                click('LEFT',{player=explorer.player,pointing_world_pos=q})
                if input.building=='work' then sites[i]=q;break end
            end
        end)
        at(18.6+i,function()
            local w=assert(wall.at(sites[i]),'site '..i)
            if i==1 then for j=1,3 do command('STUDY'..j);command('STUDY'..j) end end
            input.selected='base'
            wall.select(w)
            meme.grant('X');meme.grant('F')
            command('X',1);command('F',2)
            command('FORM'..i)
            assert(w.form==i and meme.count(w)==2)
            command('HERO')
        end)
    end
    at(23,function()
        assert(tech.ore==0 and #wall.structures()==3)
        inspect(6)
    end)
    at(24,function()
        if tech.open then command('TECH') end
        s.next=0
    end)
    at(25,function()
        camera.panTo(s.core:get_point())
        s.due=0
    end)
    at(26,function() assert(s.boss);inspect(7) end)
    at(28,function() camera.panTo(pt(-260,105)) end)
    at(55,function() inspect(8) end)
    y3.timer.loop(2,function()
        if s and live(s.boss) then
            local p=s.boss:get_point()
            trace('ADVANCE t=%.2f boss=%d hp=%d gap=%.1f',now(),s.boss:get_id(),hp(s.boss),dist(p,pt(-260,105)))
        end
    end)
    for i=1,3 do
        local t=26+60*i
        at(t,function()
            assert(s.done==i,'uncleared round '..i)
        end)
        if i<3 then
            at(t+1,function() assert(s.done==i);s.next=0 end)
            at(t+2,function() if s.core then s.due=0 end end)
        end
    end
    at(119,function() inspect(9) end)
    at(175,function() inspect(10) end)
    at(208,function() assert(s.done==3 and stage=='win');inspect(11) end)
    at(210,function() trace('ISOLATED_COMPLETE FRONTIER') end)
end
