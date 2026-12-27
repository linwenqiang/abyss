-- 每次决策只提交移动意向。原生移动是唯一的位置写入者。
local M={profiles={[520020]={radius=70,reach=150}}}
local margin=12
M.boss={radius=145,reach=220}
function M.profile(u)
    local k=require('tide').get(u)
    if k and k.boss then return M.boss end
    if k and k.reach then return {radius=70,reach=k.reach,ranged=true} end
    return M.profiles[u and u.get_key and u:get_key()] or M.profiles[520020]
end
function M.gap(a,b) return a.radius+b.radius+margin end
local function at(x,y) return y3.point.create(x,y) end
local function dist(a,b) return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5 end
local function vacant(c,p,others)
    for _,v in ipairs(others) do
        if v~=c and v.seat and dist(p,v.seat)<c.r+v.r+margin then return false end
    end
    return true
end
-- 墙沿四边和圆角采样，圆形目标取等弧。候补圈与攻击圈至少间隔一个身体。
local function seats(c,others,waiting)
    local w,o=c.target,c.center
    local best,cost
    local function offer(x,y)
        local p=at(o:get_x()+x,o:get_y()+y)
        local d=dist(c.a,p)
        if cost and d>=cost then return end
        -- 不能隔着已占据的前排预订背侧位置，否则会永久卡在两圈之间。
        local free=vacant(c,p,others)
        if free and not waiting and w.id and d>dist(c.a,o) then
            for _,v in ipairs(others) do
                if v~=c and v.seat and not v.wait and v.target==w then
                    local dx,dy=p:get_x()-c.a:get_x(),p:get_y()-c.a:get_y()
                    local x,y=v.seat:get_x()-c.a:get_x(),v.seat:get_y()-c.a:get_y()
                    local t=math.max(0,math.min(1,(x*dx+y*dy)/(d*d)))
                    if (x-t*dx)^2+(y-t*dy)^2<(c.r+v.r+margin)^2 then free=false;break end
                end
            end
        end
        if (free or not waiting and not c.visible) and c.clear(c.a,p) and (waiting or c.hit(p)) then
            if not waiting then c.visible=true end
            if free then best,cost=p,d end
        end
    end
    -- 实测原生移动会在终点前约 10 cm 停下。
    local range=math.max(1,c.reach-12)
    if waiting then
        for layer=1,#others do
            local radius=range+math.max(w.hx or 0,w.hy or 0)+(2*c.r+margin+10)*layer
            local n=math.max(6,math.floor(math.pi*radius/c.r))
            for i=0,n-1 do
                local angle=2*math.pi*i/n
                offer(radius*math.cos(angle),radius*math.sin(angle))
            end
            if best then break end
        end
    elseif w.id then
        for _,sign in ipairs({1,-1}) do
            offer(sign*(w.hx+range),0)
            offer(0,sign*(w.hy+range))
            for _,side in ipairs({1,-1}) do
                offer(sign*(w.hx+range/2^.5),side*(w.hy+range/2^.5))
            end
        end
    else
        local n=range<c.r+margin/2 and 1 or math.floor(math.pi/math.asin((c.r+margin/2)/range))
        for i=0,n-1 do
            local angle=2*math.pi*i/n
            offer(range*math.cos(angle),range*math.sin(angle))
        end
    end
    return best,cost
end
-- 验证到下一路点的整段扫掠。先决者的短段也参与避让，原地等待者不退让。
local function steer(c,others)
    local a,p=c.a,c.seat or c.leg
    if not p or c.speed<=0 then return end
    local dx,dy=p:get_x()-a:get_x(),p:get_y()-a:get_y()
    local d=math.max(.001,dist(a,p))
    local step=math.min(d,math.max(12,c.speed*.16))
    local function safe(q)
        local x,y=q:get_x()-a:get_x(),q:get_y()-a:get_y()
        for _,v in ipairs(others) do
            if v~=c then
                local vx,vy=v.a:get_x()-a:get_x(),v.a:get_y()-a:get_y()
                local function test(rx,ry)
                    local t=math.min(1,math.max(0,(vx*rx+vy*ry)/math.max(.001,rx*rx+ry*ry)))
                    return (vx-t*rx)^2+(vy-t*ry)^2>=math.min(vx^2+vy^2,(c.r+v.r+margin)^2)-.001
                end
                if not test(x,y) or v.next and not test(x-v.next:get_x()+v.a:get_x(),y-v.next:get_y()+v.a:get_y()) then return false end
            end
        end
        return c.clear(a,q)
    end
    for _,deg in ipairs({0,30,-30,60,-60,85,-85,90,-90}) do
        local t=math.rad(deg)
        local x,y=math.cos(t)*step/d,math.sin(t)*step/d
        local q=at(a:get_x()+dx*x-dy*y,a:get_y()+dy*x+dx*y)
        if safe(q) then c.detour=deg~=0;return q end
    end
end
function M.assign(group)
    local pending={}
    for _,c in ipairs(group) do
        local w,s=c.target,c.s
        local profile=M.profile(c.u)
        c.r=profile.radius
        if w then
            c.center=w.point or at(w.x,w.y)
            c.reach=w.range or profile.reach
            local l=s.lease
            if l and l.key==c.key and l.layout==s.layout and dist(l.center,c.center)<12
                and c.clear(c.a,l.point) and (l.wait or c.hit(l.point)) then
                c.seat,c.wait,c.center=l.point,l.wait,l.center
            else s.lease=nil end
            if (not c.seat or c.wait) and (s.d.distance<=400 or c.wait) and c.speed>0 then
                pending[#pending+1]=c
            end
        end
    end
    while #pending>0 do
        local k,point,min
        for i,c in ipairs(pending) do
            local p,d=seats(c,group,false)
            if p and (not k or d<min or d==min and c.u:get_id()<pending[k].u:get_id()) then
                k,point,min=i,p,d
            end
        end
        if not k then break end
        local c=table.remove(pending,k)
        c.seat,c.wait=point,false
    end
    for _,c in ipairs(pending) do
        -- 无直达攻击槽仍走原寻路，只有可达槽全被占用才排队。
        if not c.seat and c.visible then c.seat,c.wait=seats(c,group,true),true end
    end
    for _,c in ipairs(group) do
        if c.target then
            local s=c.s
            if c.wait and not c.seat then c.leg=nil;s.sample,s.stuck=nil,0 end
            if c.seat then
                s.lease={key=c.key,layout=s.layout,point=c.seat,center=c.center,wait=c.wait}
                s.sample,s.stuck=nil,0
                c.hold=dist(c.a,c.seat)<11 and (c.wait or c.hit(c.a))
            end
            s.d.slot,s.d.waiting=c.seat,c.wait
            if not c.seat and not c.wait and c.hit(c.a) then c.hold=true end
            if not c.hold then c.next=steer(c,group) end
            c.targetHit=c.finish(c)
        end
    end
end
return M
