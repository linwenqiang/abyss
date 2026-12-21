-- Controlled rest checkpoint. All commands after the checkpoint go through normal input handlers.
local old,new,cover=point(325,125),point(475,325),point(525,125)
local function compare(start,migrate)
    local name=migrate and 'move' or 'stay'
    local site=migrate and new or old
    local tower,finished,first,contact
    local checkpoint=start+6.5
    at(start,function()
        command('INTERNAL_RESET')
        wall.setWood(4)
        hero:set_point(point(290,125),false)
        buildAt('wall',cover)
    end)
    at(start+3,function()
        assert(wall.at(cover))
        if building then command('ESCAPE') end
        hero:set_point(point(90,125),false)
        buildAt('tower',old)
    end)
    at(checkpoint,function()
        tower=assert(wall.at(old))
        if building then command('ESCAPE') end
        tower.hp=54
        stage,waveIndex,phaseEnd='rest',3,now()+10
        info.wave,info.eta=3,10
        assert(wall.wood()==1 and wall.count('wall')==1 and hp(hero)==320)
        trace('CHECKPOINT %s %.3f hp=%d tower=%d wood=%d',name,now(),hp(hero),tower.hp,wall.wood())
        interact('LEFT',old)
        command(migrate and 'DEMOLISH' or 'REPAIR')
        assert(wall.quote().amount==(migrate and 1 or 54))
    end)
    at(checkpoint+.4,function() command('CONFIRM') end)
    at(checkpoint+2.9,function()
        if migrate then
            assert(not wall.at(old) and wall.wood()==2)
            buildAt('tower',new)
        end
    end)
    for i=1,299 do at(checkpoint+i*.1,function()
        local w=wall.at(site)
        if not finished and w and w.hp==108 then
            assert(stage=='rest' and wall.wood()==0 and i<100)
            finished=i*.1
            if building then command('ESCAPE') end
            command('S')
            trace('FINISHED %s duration=%.2f x=%d y=%d wood=%d',name,finished,w.x,w.y,wall.wood())
            shot(name..'-ready')
        end
        if stage=='fight' and not first and w and w.ready>0 then
            first=w.ready-w.spec.interval-arrival
            trace('FIRST %s waveTime=%.3f',name,first)
        end
        local hit=wall.hits()[1]
        if hit and not contact then
            for _,u in ipairs(enemies) do
                if live(u) and u:get_id()==hit.source then
                    local p=u:get_point()
                    contact=p:get_x()
                    trace('CONTACT %s t=%.3f x=%.1f y=%.1f asset=%d',name,hit.time-arrival,contact,p:get_y(),hit.target)
                end
            end
        end
    end) end
    at(checkpoint+13.5,function() shot(name..'-fight') end)
    at(checkpoint+29.95,function()
        trace('RESULT %s loss=%d alive=%d wood=%d',name,320-hp(hero),aliveCount(),wall.wood())
        trace('HIT_TOTAL scene=%s round=%d count=%d',name,round,#wall.hits())
        assert(finished and first and contact)
    end)
end
compare(3,false)
compare(41,true)
at(78,function() trace('ISOLATED_COMPLETE compare') end)
