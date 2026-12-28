-- 移动意图只接受世界坐标。远距原生跟随，近距交接给阵型与定点导航。
local W={}
local function distance(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
function W.enter(u,k,state)
    if k.ai==state then return end
    if k.planted or k.cast or k.stunned or k.pushed then return false end
    u:stop()
    k.following=nil
    k.ai,k.approach,k.nextSense,k.destination=state,nil,nil,nil
    return true
end
function W.move(u,k,state,dest)
    if k.ai~=state or k.planted or k.stunned or k.cast or k.pushed then return false end
    u:move_to_pos(dest,0)
    return true
end
function W.follow(u,k,hero,t)
    if k.ai~='CHASE' or k.planted or k.stunned or k.cast or k.pushed then return end
    if not u.follow then return W.chase(u,k,hero:get_point(),t,.32) end
    if k.following==hero and (u:is_moving() or t<k.reviewFollow) then return end
    k.following,k.reviewFollow=hero,t+.75
    u:follow(hero,.24,180,260)
end
function W.release(u,k)
    if not k.following then return end
    u:stop()
    k.following,k.destination,k.nextSense=nil,nil,nil
end
function W.chase(u,k,point,t,period)
    if not k or k.ai~='CHASE' or k.planted then return false end
    if k.nextSense and t<k.nextSense and u:is_moving() then return false end
    k.nextSense=t+(period or .09)+u:get_id()%4*.007
    if k.destination and distance(k.destination,point)<15 and u:is_moving() then return false end
    k.destination=y3.point.create(point:get_x(),point:get_y())
    return W.move(u,k,'CHASE',k.destination)
end
function W.returning(p,t)
    local k,u=p.kind,p.u
    if k.ai~='RETURN_HOME' then return false end
    local home=y3.point.create(p.x,p.y)
    if distance(u:get_point(),home)<95 then
        W.enter(u,k,'IDLE')
        p.nextWalk=t+1+u:get_id()%17*.09
    elseif not k.nextSense or t>=k.nextSense then
        W.move(u,k,'RETURN_HOME',home)
        k.nextSense=t+1.2
    end
    return true
end
return W
