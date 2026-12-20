-- #60. Y3 input, clock and native collision are provided by the frozen v02 adapter.
local left,right = makePt(-260,125),makePt(710,125)
local site = makePt(225,125)
local h
local function fresh()
    resetHook()
    step(.4)
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
    assert(h:is_alive() and wall.wood()==2)
    h:set_point(left)
end
local function cells(n)
    local occupied = 0
    for _,v in pairs(blockedCells) do occupied = occupied + v end
    assertEq(occupied,n,'native cells')
end
local function place(kind,p)
    assert(wall.begin(playerObj,h,kind))
    local success
    assert(wall.place(p,function(ok) success=ok end))
    step(3)
    assert(success,'build failed: '..kind)
    return assert(wall.at(p))
end
local function categories()
    for _,tab in ipairs({'KEY_2','KEY_4'}) do
        key(tab)
        key('Q')
        assert(not wall.previewing(),'closed category entered preview')
    end
    wall.setWood(0)
    key('KEY_3')
    key('Q')
    assert(wall.kind()=='tower' and not wall.place(site,function() end))
    key('ESCAPE')
    assert(not wall.previewing() and wall.wood()==0)
end

local function routes()
    local foe=makeUnit(enemyObj,520020,right,0)
    local detour={}
    local function cross(blocked)
        h:set_point(left)
        foe:set_point(right)
        foe:stop()
        assert(wall.lineClear(left,right)==not blocked)
        assert(wall.hunt(foe,h))
        if blocked then
            assert(foe._moving and not foe._target,'straight hunt through tower')
            step(1)
            -- The adapter stops at attack_target; check the final direct segment too.
            assert(foe._target==h and wall.lineClear(foe:get_point(),left))
        else
            assert(foe._target==h)
        end
        wall.stop(foe)
        foe:remove()
        for _,forced in ipairs({false,true}) do
            h:set_point(left)
            detour[h]=nil
            if forced then key('M') end
            gesture(forced and 'LEFT' or 'RIGHT',right)
            step(1)
            if blocked then assert(detour[h],'missing detour') end
            assert(h._x>660 and math.abs(h._y-125)<50,'hero failed to arrive')
        end
        h:set_point(left)
    end
    -- Sample every simulated movement tick, including between timer callbacks.
    local function track(u)
        if u~=foe and u~=h then return end
        local y=u._y
        if u._x>=150 and u._x<=300 then
            assert(y<50 or y>200,'crossed tower footprint')
            detour[u]=true
        end
    end
    cross(false)
    local t=place('tower',site)
    cells(9)
    foe=makeUnit(enemyObj,520020,right,0)
    onMove=track
    cross(true)
    onMove=nil
    assert(detour[h] and detour[foe])
    h:set_point(makePt(85,125))
    foe=makeUnit(enemyObj,520020,makePt(-300,125),0)
    wall.hunt(foe,h)
    step(1)
    assert(foe._target==h,'stalled near tower')
    wall.stop(foe)
    foe:remove()
    h:set_point(left)
    assert(t.blocks and t.paid==2 and t.hp==108 and t.maxHp==108 and #t.cells==9)
    assert(t.owner==playerObj and t.issuer==playerObj and t.payer==playerObj and t.builder==h)
    for _,unit in ipairs({t.mast,t.bow}) do
        assert(wall.resolve(unit)==t)
        gesture('LEFT',site,unit)
        assert(wall.selection()==t)
        gesture('LEFT',makePt(278,125),unit)
        assert(not wall.selection(),'projection stole ground click')
    end
    gesture('LEFT',site)
    assert(wall.selection()==t)
    fresh()
    assert(not wall.valid(t) and not wall.selection() and not wall.resolve(t.bow))
    cells(0)
    foe=makeUnit(enemyObj,520020,right,0)
    cross(false)
end

local function rollback()
    local foe=makeUnit(enemyObj,520020,right,0)
    wall.configure({foe},{makePt(940,105)},1)
    assert(wall.begin(playerObj,h,'tower'))
    local done
    assert(wall.place(site,function(ok) done=ok end))
    step(1.9)
    assert(done==nil and wall.wood()==0 and wall.lineClear(left,right))
    cells(0)
    foe:set_point(makePt(384,125))
    step(1)
    wall.cancel()
    assert(done==false and wall.wood()==2 and wall.count('tower')==0)
    foe:remove()
    cells(0)

    local create=y3.unit.create_unit
    local mast
    y3.unit.create_unit=function(...)
        if mast then error('simulated bow creation failure') end
        mast=create(...)
        return mast
    end
    assert(wall.begin(playerObj,h,'tower'))
    assert(wall.place(site,function() end))
    step(3)
    y3.unit.create_unit=create
    assert(mast and not mast:is_exist() and wall.wood()==2 and wall.count('tower')==0)
    cells(0)
    local original=y3.ground.set_collision
    local attempts=0
    y3.ground.set_collision=function(p,on,...)
        if on then
            attempts=attempts+1
            if attempts==5 then error('simulated collision failure') end
        end
        return original(p,on,...)
    end
    assert(wall.begin(playerObj,h,'tower'))
    done=nil
    assert(wall.place(site,function(ok) done=ok end))
    step(3)
    y3.ground.set_collision=original
    assert(attempts==5 and done==false and wall.wood()==2 and not wall.at(site))
    cells(0)
    assert(place('tower',site))
end

local function protection()
    local foe=makeUnit(enemyObj,520020,right,0)
    local entries={makePt(940,105),makePt(479,125)}
    wall.configure({foe},entries,1)
    for _,kind in ipairs({'wall','tower'}) do
        entries[2]=makePt(479,125)
        foe:set_point(right)
        assert(wall.begin(playerObj,h,kind))
        assert(not wall.place(site,function() end),'hidden entry 179')
        entries[2]=makePt(480,125)
        foe:set_point(makePt(384,125))
        assert(not wall.place(site,function() end),'foe 84')
        foe:set_point(makePt(385,125))
        assert(wall.place(site,function() end),'entry 180, foe 85')
        wall.cancel()
        assert(wall.wood()==2)
    end
    foe:remove()
    assert(wall.canGather(left,makePt(-95,125)))
    assert(not wall.canGather(left,makePt(-94,125)))
end

local function workpoint()
    for _,offset in ipairs({56,55}) do
        h:set_point(left)
        assert(wall.begin(playerObj,h,'tower'))
        local done
        assert(wall.place(site,function(ok) done=ok end))
        local stand=assert(h._dest)
        assert(stand.x==-10 and stand.y==125,'same-side stand 160 from edge')
        h:stop()
        h:set_point(makePt(-56,125))
        step(.1)
        assert(not wall.isWorking(),'46 must not start')
        h:set_point(makePt(-55,125))
        step(.1)
        assert(wall.isWorking(),'45 must start')
        h:set_point(makePt(-10-offset,125))
        step(2.1)
        assert(done==(offset==55),'55 continues, 56 interrupts')
        assert(wall.wood()==(done and 0 or 2))
    end
end
local function melee()
    wall.setWood(3)
    local t=place('tower',site)
    local neighbor=place('wall',makePt(225,275))
    cells(18)
    _G.AbyssV01Debug.command('INTERNAL_NEXT_WAVE')
    step(1.2)
    local foe
    for _,u in pairs(units) do
        if u:is_alive() and u._key==520020 and u:is_enemy(h) then foe=u end
    end
    assert(foe)
    local function hit(src,dst)
        local ability=src:get_common_attack()
        fireEvent('施法-出手',{unit=src,ability_target_unit=dst,ability=ability})
        local event={source_unit=src,target_unit=dst,damage=10,is_normal_hit=true,ability=ability}
        event.damage_instance={set_damage=function(_,value) event.damage=value end}
        fireEvent('单位-受到伤害时',event)
        return event.damage
    end
    -- Inject identical hit callbacks on each side of the same obstruction.
    h:set_point(makePt(80,125))
    foe:set_point(makePt(20,125))
    assert(hit(foe,h)==10 and hit(h,foe)==10)
    foe:set_point(makePt(405,125))
    assert(hit(foe,h)==0 and hit(h,foe)==0,'melee crossed tower')
    wall.select(t)
    gesture('LEFT',site,foe)
    assert(not wall.selection() and findUiText('巨蝎'),'rear unit lost to tower')
    wall.select(t)
    t.bow:remove()
    step(.25)
    assert(not wall.selection() and wall.count('tower')==0 and not t.mast:is_exist())
    assert(wall.valid(neighbor) and not wall.lineClear(makePt(0,275),makePt(500,275)))
    assert(wall.lineClear(left,right))
    cells(9)
end

local function seal()
    local tree=makePt(375,125)
    wall.sources({tree})
    wall.setWood(5)
    local a=place('wall',makePt(525,125))
    h:set_point(left)
    local b=place('wall',makePt(375,275))
    h:set_point(left)
    local c=place('wall',makePt(375,-25))
    assert(a.id~=b.id and b.id~=c.id and a.round and a.round==c.round)
    h:set_point(left)
    for _,w in ipairs({a,b,c}) do
        assert(w.blocks and w.paid==1 and w.hp==144 and w.maxHp==144)
        gesture('LEFT',makePt(w.x,w.y),w.unit)
        assert(wall.selection()==w and wall.resolve(w.unit)==w)
    end
    h:set_point(left)
    assert(wall.begin(playerObj,h,'tower'))
    local ok,why=wall.place(site,function() end)
    assert(not ok and why=='采集退路被堵',why or 'tower sealed last route to living wood')
    assert(wall.wood()==2)
    wall.cancel()
    cells(27)
end

for _,case in ipairs({
    {'protection',protection},{'rollback',rollback},
    {'workpoint',workpoint},{'routes',routes},{'categories',categories},{'seal',seal},{'melee',melee},
}) do
    fresh()
    case[2]()
    print('PASS #60',case[1])
end
