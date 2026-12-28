-- 移动意图只接受世界坐标。任何一次追击都绑定感知时的快照，不绑定可移动单位。
local W={}
local function distance(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
function W.enter(u,k,state)
    if k.ai==state then return end
    if k.planted or k.cast or k.stunned then return false end
    u:stop()
    k.ai,k.approach,k.nextSense,k.destination=state,nil,nil,nil
    return true
end
function W.chase(u,k,point,t,period)
    if not k or k.ai~='CHASE' or k.planted then return false end
    if k.nextSense and t<k.nextSense and u:is_moving() then return false end
    k.nextSense=t+(period or .09)+u:get_id()%4*.007
    if k.destination and distance(k.destination,point)<15 and u:is_moving() then return false end
    k.destination=y3.point.create(point:get_x(),point:get_y())
    u:move_to_pos(k.destination,0)
    return true
end
function W.returning(p,t)
    local k,u=p.kind,p.u
    if k.ai~='RETURN_HOME' then return false end
    local home=y3.point.create(p.x,p.y)
    if distance(u:get_point(),home)<95 then
        W.enter(u,k,'IDLE')
        p.nextWalk=t+1+u:get_id()%17*.09
    elseif not k.nextSense or t>=k.nextSense then
        u:move_to_pos(home,0)
        k.nextSense=t+1.2
    end
    return true
end
return W