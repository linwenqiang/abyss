-- 单位只保留一个动作和一只冷却钟。原生命令不负责普攻或命中。
local A={}
local actions=setmetatable({},{__mode='k'})
local function unlock(u,a)
    if not a.locked then return end
    a.locked=false
    if u:is_exist() then
        u:remove_state('禁止转向')
        u:remove_state('禁止移动')
    end
    if a.kind then
        a.kind.planted,a.kind.plantedTarget=nil,nil
        a.kind.ai='CHASE'
    end
end
function A.get(u) return actions[u] end
function A.cancel(u,forget)
    local a=actions[u]
    if not a then return end
    if a.locked then
        unlock(u,a)
        a.phase='CANCELLED'
        if a.kind then a.kind.windup,a.kind.untilTime=nil,nil end
        if u:is_exist() then u:stop_animation(a.clip) end
    end
    if forget then actions[u]=nil end
end
function A.update(u,t)
    local a=actions[u]
    if a and a.locked then
        if not u:is_exist() or not u:is_alive() then A.cancel(u,true);return end
        if a.phase=='IMPACT' and t>a.impactAt then a.phase='RECOVERY' end
        -- 跳帧时给结算器一次补判机会。若构筑已毁或脱离判定，下一帧自行释放。
        if a.phase=='WINDUP' and t+.00001>=a.finish and not a.expired then a.expired=t end
        if t+.00001>=a.finish and (a.phase=='RECOVERY' or a.expired and t>a.expired) then
            unlock(u,a)
            a.phase='IDLE'
        end
    end
    return a
end
function A.start(u,target,point,t,kind,structure)
    local prev=A.update(u,t)
    if prev and (prev.locked or t+.00001<prev.ready) then return end
    local interval=y3.helper.tonumber(u.handle:api_get_unit_attack_interval())
    if interval<=0 then return end
    if kind and kind.delayed then interval=interval*1.65;kind.delayed=nil end
    local a={seq=prev and prev.seq+1 or 1,time=t,interval=interval,ready=t+interval,
        victim=target,kind=kind,phase='WINDUP',locked=true,clip=kind and kind.clips.attack or 'attack_x'}
    actions[u]=a
    u:stop()
    u:set_facing(u:get_point():get_angle_with(point),0)
    u:add_state('禁止转向')
    u:add_state('禁止移动')
    if kind then
        a.due=t+require('tide').attack(u,t,interval)
        a.finish=kind.untilTime
        kind.planted,kind.plantedTarget,kind.ai=a.finish,structure,'ATTACK_WINDUP'
    else
        local rate=math.max(1,.62/interval)
        a.due,a.finish=t+.34/rate,t+.58/rate
        require('builder_visual').stop()
        u:play_animation(a.clip,rate,0,-1,false,true,.06,true)
    end
    return a
end
-- 消费命中帧后才检查射程与伤害，挥空也不能重用本次出手。
function A.impact(u,target,t)
    local a=A.update(u,t)
    if not a or a.phase~='WINDUP' or t+.00001<a.due then return end
    a.phase,a.impactAt='IMPACT',t
    local match=target==a.victim
    if a.kind then a.kind.ai='ATTACK_RECOVERY' end
    if match then return a end
end
function A.reset()
    for u in pairs(actions) do A.cancel(u,true) end
end
return A
