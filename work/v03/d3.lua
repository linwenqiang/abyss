-- Keep a normal scorpion in range. Prevent automatic pursuit and tower retaliation
-- in this controlled destruction test, so only the measured incoming hits count.

local function incoming(kind,t,expected)
    local site=point(325,kind=='wall' and 125 or 425)
    local target,u,last
    local count=0
    at(t,function()
        command('INTERNAL_RESET')
        command('INTERNAL_TOGGLE_SPAWN')
        buildAt(kind,site)
    end)
    at(t+4.6,function()
        if building then command('ESCAPE') end
        target=assert(wall.at(site))
        assert(target.hp==expected*18,kind..' HP')
        target.ready=9999
        shot(kind..'-full')
        command('INTERNAL_NEXT_WAVE')
        u=enemies[1]
        u:add_state('禁止移动')
        local found=false
        for _,xy in ipairs({{215,0},{200,-60},{175,65},{180,-100},{0,210},{0,-210},{-200,0}}) do
            local p=point(site:get_x()+xy[1],site:get_y()+xy[2])
            if wall.canStrike(p,target) then
                u:set_point(p,false)
                if wall.canStrike(u:get_point(),target) then found=true;break end
            end
        end
        assert(found,'no reachable attack point')
        assert(not wall.strike(u,target),'first second protected')
    end)
    for i=1,math.ceil(2.2*expected/.1) do
        at(t+4.6+i*.1,function()
            if not wall.valid(target) then return end
            local hit,reason=wall.strike(u,target)
            if i%10==0 then
                trace('CONTACT %s %s reachable=%s foe=%s count=%d',kind,tostring(reason),
                    tostring(wall.canStrike(u:get_point(),target)),tostring(u:is_enemy(target.unit or target.mast)),#wall.hits())
            end
            if not hit then return end
            count=count+1
            assert(hit.actual==18 and hit.after==18*(expected-count),'wrong HP')
            assert(math.abs(hit.interval-2.076923)<.001,'unexpected attack interval')
            if last then assert(hit.time-last>=2.07 and hit.time-last<2.25,'attack cadence') end
            last=hit.time
            if count==3 then shot(kind..'-hit') end
            if count==4 then interact('LEFT',site) end
            if not hit.lethal then
                at(.55,function()
                    local p=(target.unit or target.mast):get_point()
                    local q=target.bow and target.bow:get_point() or p
                    trace('ANCHOR %s hp=%d body=%.2f,%.2f bow=%.2f,%.2f',kind,target.hp,
                        p:get_x(),p:get_y(),q:get_x(),q:get_y())
                    assert(dist(p,site)<1 and dist(q,site)<1,'building shifted')
                    if count==3 then shot(kind..'-damaged') end
                end)
            end
        end)
    end
    at(t+5+2.2*expected,function()
        assert(count==expected and not wall.valid(target),kind..' still standing '..count)
        assert(not wall.selection() and wall.count(kind)==0 and not wall.at(site))
        assert(wall.wood()==(kind=='tower' and 0 or 1) and stage=='fight')
        assert(wall.lineClear(point(0,site:get_y()),point(750,site:get_y())))
        trace('FALL %s hits=%d wood=%d hero=%d',kind,count,wall.wood(),hp(hero))
        shot(kind..'-fall')
    end)
end
incoming('wall',3.4,8)
incoming('tower',27,6)
at(46.5,function()
    command('INTERNAL_RESET')
    assert(#wall.hits()==0 and wall.wood()==2)
    command('INTERNAL_NEXT_WAVE')
    command('S')
    enemies[1]:set_point(point(-160,105),false)
end)
at(51.2,function()
    trace('NATIVE_MELEE hp=%d',hp(hero))
    assert(hp(hero)<320 and hp(hero)>0,'native attack suppressed')
    trace('ISOLATED_COMPLETE D3')
end)
