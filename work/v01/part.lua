local enemies,entries,pending={},{},{}
local total,last,info=1,{},{}
local beginAt,arrival,noticeUntil,nextSample,nextOrder,received,between
local function say(s)
    notice,noticeUntil=s,now()+1.65
end
local function aliveCount()
    local n=0
    for _,u in ipairs(enemies) do if live(u) then n=n+1 end end
    return n
end
local function find(u)
    if u then
        for _,v in ipairs(enemies) do if v:get_id()==u:get_id() then return v end end
    end
end
local function nearest()
    local best,r=nil,math.huge
    for _,u in ipairs(enemies) do
        if live(u) then
            local d=dist(hero:get_point(),u:get_point())
            if d<r then best,r=u,d end
        end
    end
    return best,r
end
local function paint()
    if not hud then return end
    if notice and now()>=noticeUntil then notice=nil end
    info.panel=camera.expanded()
    info.alive=aliveCount()
    local current=live(beast) and beast or (live(hero) and nearest() or nil)
    local ok,e=pcall(hud,stage,order,selected,hp(hero),hp(current),aim,hunting,building,wall.count(),
        notice or (building and wall.status() or nil),wall.wood(),wall.count('core'),wall.kind(),
        stage=='fight' and wall.nearCore(hero),hero,current,info)
    if not ok then trace('HUD_ERROR %s',tostring(e)); hud=nil end
end
local function refresh()
    for _,u in ipairs(enemies) do
        local locked=order=='attack' and u==beast
        outline(u,locked or (selected=='enemy' and u==beast),255,locked and 58 or 166,42)
    end
    paint()
end
-- SPAWN
local function reset()
    stage='reset'
    round=round+1
    if info.first then last[total]=info.first end
    building,notice,beginAt,arrival,received=false,nil,nil,nil,nil
    pending={}
    wall.reset()
    pointer.clear()
    if hero and hero:is_exist() then hero:remove() end
    for _,u in ipairs(enemies) do if u:is_exist() then u:remove() end end
    enemies,entries={},{y3.point.create(940,105),y3.point.create(940,325),y3.point.create(940,-115)}
    wall.configure(enemies,entries)
    beast,hunting,hits,counters,dest,allow_auto,aim=nil,false,0,0,nil,0,false
    nextOrder,nextSample,between=0,0,0
    info={total=total,alive=0,elapsed=0,eta=30,heal=0,previous=last[total]}
    hero=spawn(player,520010,-260,105,112,1.28,160,36)
    hero:remove_ability_by_key('命令',520101)
    stage,order,selected='ready','idle','hero'
    lastF1=-1
    camera.reset()
    refresh()
    trace('READY round=%d hero=%d hp=%d solo=true',round,hero:get_id(),hp(hero))
end
local function release(t)
    arrival,nextHeal=t,t+1
    for i=1,total do
        local p=entries[i]
        local u=spawn(enemy,520020,p:get_x(),p:get_y(),p:get_angle_with(hero:get_point()),scale,162,18)
        enemies[i]=u
        local x,y=xy(u)
        trace('RELEASE round=%d index=%d monster=%d x=%.1f y=%.1f hostile=%s',round,i,u:get_id(),x,y,tostring(hero:is_enemy(u)))
    end
    stage='fight'
    info.eta=0
    refresh()
end
local function finish()
    if stage~='fight' then return end
    if live(hero) and aliveCount()>0 then
        if beast and not live(beast) then
            beast,selected=nil,'hero'
            if order=='attack' then
                wall.stop(hero)
                hero:stop()
                order='idle'
            end
            refresh()
        end
        return
    end
    stage,order,dest,aim=live(hero) and 'win' or 'lose','idle',nil,false
    selected,building,notice,hunting,pending='hero',false,nil,false,{}
    info.elapsed=now()-beginAt
    wall.cancel()
    wall.stop(hero)
    if live(hero) then hero:stop() end
    for _,u in ipairs(enemies) do
        wall.stop(u)
        if live(u) then u:stop() end
    end
    pointer.clear()
    trace('END round=%d result=%s t=%.2f hero=%d alive=%d hits=%d counters=%d first=%.2f heal=%.1f',
        round,stage,info.elapsed,hp(hero),aliveCount(),hits,counters,info.first or -1,info.heal)
    refresh()
end
local function attack(u,reason)
    if stage~='fight' or building or not live(hero) or not live(u) then return end
    pointer.clear()
    beast,order,aim,dest=u,'attack',false,nil
    wall.attack(hero,u)
    trace('ATTACK round=%d target=%d reason=%s',round,u:get_id(),reason)
    refresh()
end
-- MOVE
local function cancelBuild()
    building,notice,order=false,nil,'idle'
    wall.cancel()
    refresh()
end
local function command(k)
    pending={}
    if k=='F8' then camera.toggle('camera'); paint(); return end
    if k=='F7' then camera.toggle('list'); paint(); return end
    if k=='ESCAPE' and camera.escape() then paint(); return end
    if camera.typing() then return end
    if k=='R' then reset(); return end
    if k=='HERO' then selected='hero'; aim=false; refresh(); return end
    if k=='F1' and live(hero) then
        local t=now()
        selected='hero'
        if t-lastF1<=.36 then camera.center();lastF1=-1;trace('CENTER round=%d',round)
        else lastF1=t end
        refresh()
        return
    end
    if stage=='ready' then
        if k=='KEY_1' or k=='KEY_3' or k=='NUM_1' or k=='NUM_3' then
            total=tonumber(k:sub(-1))
            info.total,info.previous=total,last[total]
        elseif k=='SPACE' and not camera.expanded() then
            beginAt,stage=now(),'prep'
            trace('START round=%d total=%d delay=30',round,total)
        end
        refresh()
        return
    end
    if (stage~='prep' and stage~='fight') or not live(hero) then return end
    if building then
        if k=='B' or k=='S' or k=='ESCAPE' then cancelBuild(); return end
        if (k=='Q' or k=='E') and building=='menu' then
            local kind=k=='E' and 'core' or 'wall'
            local ok,reason=wall.begin(player,hero,kind)
            if ok then building,notice='preview',nil else say(reason or '不可建造') end
            trace('PREVIEW round=%d kind=%s ok=%s',round,kind,tostring(ok))
        elseif k=='T' and building=='preview' then
            local ok,reason=wall.rotate()
            if ok then notice=nil else say(reason or '仅首节可旋转') end
        end
        refresh()
        return
    end
    if k=='B' then
        aim,order,selected,dest,notice=false,'idle','hero',nil,nil
        pointer.clear()
        wall.stop(hero)
        hero:stop()
        building='menu'
    elseif k=='SPACE' then
        attack(live(beast) and beast or nearest(),'command')
    elseif k=='M' then aim=not aim
    elseif k=='S' then
        pointer.clear()
        wall.stop(hero)
        order,aim,dest,selected='stop',false,nil,'hero'
        hero:stop()
    end
    refresh()
end
local function mine(d) return d.player and d.player:get_id()==1 end
local function pick(d,p)
    local native=find(d.unit)
    if live(native) then return native,'native' end
    if not p then return nil,'ground' end
    local best,part,r=nil,'ground',math.huge
    for _,u in ipairs(enemies) do
        local hit,zone=pointer.hit(u,p,player,scale)
        if hit then
            local v=dist(u:get_point(),p)
            if v<r then best,part,r=u,zone,v end
        end
    end
    return best,part
end
local function click(button,d)
    if not mine(d) or d.blocked or not live(hero) then return end
    if camera.typing() then camera.escape() end
    if stage~='prep' and stage~='fight' then return end
    local p=d.pointing_world_pos or d.fallback
    if building then
        if button=='RIGHT' then cancelBuild(); return end
        if building~='preview' then return end
        if not p then say('未取得落点，请再点地面'); paint(); return end
        local generation=round
        building,notice='work',nil
        local ok,reason=wall.place(p,function(done,why)
            if generation~=round or building~='work' then return end
            building=false
            say(why or (done and '已完工' or '未完工'))
            trace('BUILD round=%d success=%s count=%d wood=%d reason=%s',round,tostring(done),wall.count(),wall.wood(),tostring(why))
            refresh()
        end)
        trace('PLACE round=%d x=%.1f y=%.1f ok=%s why=%s',round,p:get_x(),p:get_y(),tostring(ok),tostring(reason))
        if not ok then building='preview';say(reason or '换个位置再试') end
        refresh()
        return
    end
    local u,part=pick(d,p)
    if button=='LEFT' and not aim then
        selected=u and 'enemy' or 'hero'
        if u then
            beast=u
        end
        refresh()
    elseif u and not aim then attack(u,part)
    elseif p then move(p) end
end
