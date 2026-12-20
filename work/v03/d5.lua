-- Four independent formations. Construction and combat use gameplay entry points.
local function prepare(t)
    at(t,function()
        command('INTERNAL_RESET')
        command('INTERNAL_TOGGLE_SPAWN')
        wall.setWood(8)
    end)
end
local function place(t,kind,x,y)
    at(t,function()
        if building then command('ESCAPE') end
        hero:set_point(point(x+235,y),false)
        buildAt(kind,point(x,y))
    end)
    at(t+2.65,function()
        assert(wall.at(point(x,y)),'failed '..kind..' at '..x..','..y)
        if building then command('ESCAPE') end
    end)
end
local function releaseAt(t,label)
    at(t,function()
        hero:set_point(point(-260,105),false)
        command('INTERNAL_NEXT_WAVE')
        command('S')
        trace('FORMATION %s walls=%d towers=%d',label,wall.count('wall'),wall.count('tower'))
    end)
    for i=1,28 do at(t+i*.25,function()
        local u=enemies[1]
        if not live(u) then return end
        local p=u:get_point()
        local d=wall.decision(u)
        trace('ROUTE %s x=%.1f y=%.1f target=%s reason=%s',label,p:get_x(),p:get_y(),
            tostring(d and d.target),tostring(d and d.reason))
    end) end
    at(t+4.7,function() shot(label) end)
end
prepare(1.7)
releaseAt(2.0,'open')
at(10.55,function() assert(hp(hero)<320,'open ground') end)
prepare(11)
place(11.3,'wall',375,125)
releaseAt(14.3,'short')
at(21.4,function()
    assert(enemies[1]:get_point():get_x()<240 and #wall.hits()==0,'short wall')
end)
prepare(22)
for i,y in ipairs({125,-25,275}) do place(22.3+3*(i-1),'wall',375,y) end
releaseAt(31.4,'long')
at(38.55,function()
    local first=assert(wall.hits()[1],'no wall attack')
    assert(first.target==wall.at(point(375,125)).id)
end)
at(38.7,function()
    hero:set_point(point(-60,125),false)
    buildAt('tower',point(175,125))
end)
for i=1,36 do at(38.8+i*.1,function()
    local u=enemies[1]
    local d=wall.decision(u)
    local p=u:get_point()
    trace('WALL_FRONT x=%.2f y=%.2f target=%s',p:get_x(),p:get_y(),tostring(d and d.target))
end) end
at(42.65,function()
    local tower=assert(wall.at(point(175,125)))
    local d=wall.decision(enemies[1])
    trace('COVER primary=%s target=%s source=%s',d.primary,d.target,d.source)
    assert(d.source==tower.id and d.primary==tower.id and d.reason=='破障')
    local blocker
    for _,y in ipairs({125,-25,275}) do
        local w=assert(wall.at(point(375,y)))
        if w.id==d.target then blocker=w end
    end
    local recent=wall.hits()[#wall.hits()]
    assert(blocker and recent.time>40.8 and recent.target~=tower.id and recent.actual==18)
    assert(tower.hp==tower.maxHp)
    shot('cover')
end)
prepare(43.2)
place(43.5,'tower',375,125)
releaseAt(46.5,'counter')
at(53.7,function()
    assert(#wall.hits()>0,'no retaliation')
    trace('ISOLATED_COMPLETE D5')
end)
