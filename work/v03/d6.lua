-- Full default run. Issue gameplay commands only, no edits to wave state, HP, wood or positions.
local front,back=point(375,125),point(-675,425)
local first,fallen,replaced,won
local state='start'
local seen={}
local function report(tag)
    local p=hero:get_point()
    trace('RUN %s t=%.2f wave=%d stage=%s hp=%d wood=%d x=%.1f y=%.1f towers=%d alive=%d',
        tag,now(),waveIndex,stage,hp(hero),wall.wood(),p:get_x(),p:get_y(),wall.count('tower'),aliveCount())
end
local function play()
    assert(not spawnPaused and not godMode and round==1 and stage~='lose','invalid run')
    if not seen[stage..waveIndex] then
        seen[stage..waveIndex]=true
        report('phase')
    end
    if wall.valid(first) and first.hp<first.maxHp and not seen[first.hp] then
        seen[first.hp]=true
        local health=first.hp
        at(.7,function()
            if not wall.valid(first) then return end
            local p,q=first.mast:get_point(),first.bow:get_point()
            trace('ANCHOR tower hp=%d body=%.2f,%.2f bow=%.2f,%.2f',health,
                p:get_x(),p:get_y(),q:get_x(),q:get_y())
            assert(dist(p,front)<1 and dist(q,front)<1,'tower shifted after damage')
            shot('tower-'..health)
        end)
    end
    if state=='start' then
        assert(stage=='prep' and wall.wood()==2)
        buildAt('tower',front)
        state='build'
    elseif state=='build' and wall.at(front) then
        first=wall.at(front)
        if building then command('ESCAPE') end
        report('placed'); trace('STATS %s %s',hero:get_attr('攻击范围'),tostring(hero.handle:api_get_unit_attack_interval()))
        interact('RIGHT',point(-260,105))
        shot('front')
        state='hold'
    elseif state=='hold' and not wall.valid(first) then
        assert(wall.count('tower')==0 and wall.count('wall')==0 and wall.wood()==0)
        fallen=true
        report('breach')
        shot('breach')
        interact('RIGHT',point(-765,105))
        state='gather'
    elseif state=='gather' and wall.wood()>=2 then
        assert(hero:get_point():get_x()<-590 and wall.wood()==2)
        report('harvest')
        shot('harvest')
        command('S')
        state='fallback'
    elseif state=='gather' and stage=='rest' and not grove.isGathering() then
        report('resume')
        interact('RIGHT',point(-765,105))
    elseif state=='fallback' then
        buildAt('tower',back)
        state='rebuild'
    elseif state=='rebuild' and not wall.at(back) then
        assert(building=='work','rebuild failed')
    elseif state=='rebuild' and wall.at(back) then
        if building then command('ESCAPE') end
        assert(wall.wood()==0 and wall.at(back).id~=first.id)
        report('rebuilt')
        replaced=true
        shot('rebuilt')
        state='defend'
    elseif state=='defend' and stage=='fight' and aliveCount()>0 and (order~='attack' or not live(beast)) then
        local u,r=nearest()
        if u and r<260 then command('SPACE') end
    end
    if stage=='win' then
        assert(fallen and replaced and waveIndex==3 and live(hero))
        report('victory')
        trace('HIT_TOTAL scene=default round=%d count=%d',round,#wall.hits())
        shot('victory')
        won=true
        at(.7,function() trace('ISOLATED_COMPLETE D6') end)
    end
end
at(2.8,function()
    local timer
    timer=y3.timer.loop(.2,function()
        if won then timer:remove();return end
        local ok,err=xpcall(play,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',err);timer:remove() end
    end)
end)
