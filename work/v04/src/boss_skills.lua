-- 预警、命中与技能轮转。同一份世界坐标快照既驱动绘制也驱动结算。
local M={}
local EPS=1e-6
function M.area(spec,x,y,tx,ty)
    local a=math.atan(ty-y,tx-x)
    local zone={x=x,y=y,fx=math.cos(a),fy=math.sin(a),shape=spec.shape,
        length=spec.length,half=spec.half,radius=spec.radius,skill=spec}
    if spec.shape=='circle' then zone.x,zone.y=tx,ty
    elseif spec.shape=='fan' then zone.arc=math.rad(spec.angle)/2
    else assert(spec.shape=='line' and spec.half and spec.length) end
    return zone
end
function M.inside(area,x,y)
    local dx,dy=x-area.x,y-area.y
    local depth=dx*area.fx+dy*area.fy
    if area.shape=='circle' or area.shape=='fan' then
        local distance=math.sqrt(dx*dx+dy*dy)
        return distance<=area.radius+EPS and (not area.arc or depth+EPS>=distance*math.cos(area.arc))
    end
    return depth>=-EPS and depth<=area.length+EPS and math.abs(dx*area.fy-dy*area.fx)<=area.half+EPS
end
function M.lines(area,line)
    local function point(d,s)
        return area.x+d*area.fx-s*area.fy,area.y+d*area.fy+s*area.fx
    end
    local function segment(d,s,a,b,outline)
        local x,y=point(d,s)
        local u,v=point(a,b)
        line(x,y,u,v,outline)
    end
    if area.shape=='line' then
        for i=0,20 do
            local d=area.length*i/20
            segment(d,-area.half,d,area.half,i==0 or i==20)
        end
        for _,s in ipairs({-area.half,area.half}) do segment(0,s,area.length,s,true) end
        return
    end
    local span,r=area.arc or math.pi,area.radius
    local n=area.arc and 20 or 40
    local lastX,lastY
    for i=0,n do
        local a=(2*i/n-1)*span
        local x,y=math.cos(a)*r,math.sin(a)*r
        if lastX then segment(lastX,lastY,x,y,true) end
        if area.arc then segment(0,0,x,y,i==0 or i==n)
        elseif i>0 and i<n/2 then segment(x,y,x,-y,false) end
        lastX,lastY=x,y
    end
end
function M.new(u,k,t)
    return {unit=u,kind=k,next=t+k.boss.first,phase=1,index=1}
end
function M.skill(b)
    return b.kind.boss.phases[b.phase].skills[b.index]
end
function M.cancel(b)
    if not b.area then return end
    require('combat_sound').cancel(b.area)
    b.area,b.energy,b.target,b.winding=nil,nil,nil,nil
    if b.unit:is_exist() then
        b.unit:remove_state('禁止转向')
        b.unit:remove_state('禁止移动')
    end
end
function M.tick(b,t,target,summon,smash,pose)
    local u,phases=b.unit,b.kind.boss.phases
    if not u:is_exist() or not u:is_alive() then M.cancel(b);return end
    local fraction=u:get_hp()/math.max(1,u:get_attr('最大生命'))
    while phases[b.phase+1] and fraction<=phases[b.phase+1].threshold do
        b.phase,b.index,b.rally=b.phase+1,1,t+2.5
        local group=phases[b.phase].summon
        if group and group.kind=='fin' and b.kind.id=='boss' then
            M.cancel(b)
            local p=u:get_point()
            local center={x=p:get_x(),y=p:get_y()}
            b.called,b.next=true,t
            summon(1,'sac',center,b.kind.invasion)
            summon(group.count,group.kind,center,b.kind.invasion)
        elseif group then b.called=true;summon(group.count,group.kind,nil,b.kind.invasion) end
    end
    if b.kind.stunned or b.kind.planted or b.kind.pushed then return end
    local skill=M.skill(b)
    if not b.area and t>=b.next and target then
        local p=u:get_point()
        pose.releaseFacing(u)
        b.target=target.id and target
        b.area=M.area(skill,p:get_x(),p:get_y(),target.x,target.y)
        b.due,b.winding,b.castPhase=t+skill.windup,false,b.phase
        require('combat_sound').warn(b.area,t)
        b.energy=skill.energy
        if skill.energy then
            b.area.x,b.area.y=p:get_x(),p:get_y()
            require('depth').signal('charge',u,t,skill.windup,b)
        end
        -- 与冻结和站位锁分别持有，移交时成对释放。绝不通过改坐标纠偏。
        u:add_state('禁止移动')
        u:stop()
        b.yaw=p:get_angle_with(y3.point.create(target.x,target.y))
        u:set_facing(b.yaw,0)
        u:add_state('禁止转向')
    end
    if not b.area then return end
    if math.abs((u:get_facing()-b.yaw+180)%360-180)>.01 then u:set_facing(b.yaw,0) end
    if not b.winding and t>=b.due-b.kind.peak/b.kind.fps then
        b.winding=true
        pose.attack(u,t,b.area.skill.windup,math.max(.01,b.due-t))
    end
    if t+EPS>=b.due then
        local area=b.area
        M.cancel(b)
        if b.phase==b.castPhase then b.index=b.index%#phases[b.phase].skills+1 end
        b.next=t+area.skill.cooldown
        smash(u,area)
    end
end
function M.status(b,t)
    local u=b.unit
    if not u:is_exist() or not u:is_alive() then return end
    local hp,max=math.ceil(u:get_hp()),math.ceil(u:get_attr('最大生命'))
    local text=b.area and ('%s %.1f 秒 · 避开潮纹'):format(b.area.skill.name,math.max(0,b.due-t))
        or b.kind.boss.phases[b.phase].label
    if b.energy then
        local n=math.ceil(b.energy/9)
        text=('吞潮 %.1f 秒 [%s%s] %d/90'):format(math.max(0,b.due-t),string.rep('|',n),string.rep('.',10-n),math.ceil(b.energy))
    elseif b.kind.stunned then text=require('depth').label(b.kind,t) end
    return ('%s  %d/%d   阶段 %d · %s'):format(b.kind.name,hp,max,b.phase,text),hp/max
end
return M
