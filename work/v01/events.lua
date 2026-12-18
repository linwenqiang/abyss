-- 一个按下可能派发单位和地面两个事件。保存按下时的落点，不用下一帧的光标。
local function queue(button,d,is_unit)
    if not mine(d) then return end
    local item=pending[button]
    if not item then
        item={round=round}
        pending[button]=item
        y3.timer.wait(.01,function()
            if pending[button]~=item then return end
            pending[button]=nil
            if item.round==round then click(button,item) end
        end)
    end
    item.player=d.player
    item.blocked=item.blocked or d.is_click_swallowed_by_ui or blocked()
    if is_unit then item.unit=d.unit else item.pointing_world_pos=d.pointing_world_pos end
    if building=='preview' and not item.pointing_world_pos and not item.blocked then
        local valid,position=pcall(player.get_mouse_pos,player)
        if valid then item.fallback=position end
    end
    if item.blocked and building=='preview' then trace('PREVIEW_UI round=%d',round) end
end
local function pair(d)
    local src,dst=d.source_unit,d.target_unit or d.unit
    if not hero or not src or not dst then return end
    if src:get_id()==hero:get_id() then return find(dst),true end
    if dst:get_id()==hero:get_id() then return find(src),false end
end
local function guardHit(_,d)
    local u,ours=pair(d)
    if not u then return end
    if stage~='fight' or not live(hero) or not live(u)
        or (ours and (building or order=='stop' or order=='move'))
        or (not ours and now()-arrival<1)
        or not wall.lineClear(hero:get_point(),u:get_point()) then
        d.damage_instance:set_damage(0)
    end
end
local function on_hit(_,d)
    if stage~='fight' or not d.damage or d.damage<=0 then return end
    local u,ours=pair(d)
    if not u then return end
    if ours then hits=hits+1
    else
        counters=counters+1
        info.first=info.first or now()-arrival
        received=u
        trace('INCOMING round=%d id=%d elapsed=%.2f since_entry=%.2f heal_between=%.1f',
            round,u:get_id(),now()-beginAt,now()-arrival,between)
        between=0
    end
    trace('HIT round=%d by=%s id=%d hero=%d monster=%d',round,ours and 'hero' or 'enemy',u:get_id(),hp(hero),hp(u))
    paint()
end
local function sample(t)
    if t<nextSample then return end
    nextSample=t+.36
    local function pos(u)
        if not live(u) then return '-' end
        return ('%.0f,%.0f'):format(xy(u))
    end
    local points={}
    for i,u in ipairs(enemies) do points[i]=pos(u) end
    trace('PATH round=%d elapsed=%.2f hero=%s enemies=%s order=%s build=%s walls=%d',round,t-beginAt,
        pos(hero),table.concat(points,'/'),order,tostring(building),wall.count())
end
local function tick()
    finish()
    if (stage~='fight' and stage~='prep') or not live(hero) then paint(); return end
    local t=now()
    info.elapsed=t-beginAt
    if stage=='prep' then
        info.eta=math.max(0,30-info.elapsed)
        if info.eta<=0 then release(t) end
    end
    sample(t)
    if stage=='fight' then
        if t>=nextHeal then
            nextHeal=nextHeal+1
            if wall.nearCore(hero) and hero:get_hp()<160 and aliveCount()>0 then
                local before=hero:get_hp()
                hero:set_hp(math.min(160,before+catalog.core.heal))
                local healed=math.max(0,hero:get_hp()-before)
                info.heal,between=info.heal+healed,between+healed
                trace('HEAL round=%d actual=%.1f total=%.1f',round,healed,info.heal)
            end
        end
        if t>=nextOrder then
            nextOrder=t+.15
            if t-arrival>=1 then
                if not hunting then trace('HUNT round=%d count=%d',round,aliveCount()) end
                hunting=true
                for _,u in ipairs(enemies) do if live(u) then wall.hunt(u,hero) end end
            end
            if order=='attack' and live(beast) then wall.attack(hero,beast) end
        end
    end
    if order=='move' and (hero:is_moving() or wall.busy(hero)) then last_moving=t end
    if order=='move' and dest and (dist(hero:get_point(),dest)<42 or t-last_moving>.65) then
        order,dest,allow_auto='idle',nil,t+.8
    end
    if stage=='fight' and not building and order=='idle' and counters>0 and t>=allow_auto then
        local u,r=nearest()
        if live(received) and dist(hero:get_point(),received:get_point())<320 then u,r=received,0 end
        if u and r<320 then attack(u,'auto') end
    end
    paint()
end
