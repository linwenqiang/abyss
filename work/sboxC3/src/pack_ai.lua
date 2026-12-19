-- 原包的巨蝎没有动态半径。按实际可走区域做软分离，预留进攻位置，避开墙角。
local M={}
local wall=require 'wall'
local function at(x,y) return y3.point.create(x,y) end
local function xy(p) return p:get_x(),p:get_y() end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function distance(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function clear(p,q)
    if math.abs(q:get_x())>3490 or math.abs(q:get_y())>3490 or not wall.lineClear(p,q) then return false end
    for _,kind in ipairs({'wall','tower','station','burst'}) do
        for _,w in ipairs(wall.list(kind)) do
            if math.abs(w.x-q:get_x())<=w.hx+34 and math.abs(w.y-q:get_y())<=w.hy+34 then return false end
        end
    end
    return true
end
-- 读取当前对象的属性单位，保留同一套显示数值（厘米、秒）。
function M.apply(u,d,slow,key)
    local a=d.values
    if not d.unitSpeed then
        local speed=u:get_attr('移动速度')
        local range=u:get_attr('攻击范围')
        d.unitSpeed=speed and speed>0 and speed<15 and 100 or 1
        d.unitRange=range and range>0 and range<15 and 100 or 1
    end
    if key==nil or key=='hp' then
        local ratio=key and math.min(1,u:get_hp()/math.max(1,u:get_attr('最大生命'))) or 1
        u:set_attr('最大生命',a.hp)
        u:set_hp(math.max(1,math.ceil(a.hp*ratio)))
    end
    if not key or key=='speed' then u:set_attr('移动速度',a.speed*(1-(slow or 0))/d.unitSpeed) end
    if not key or key=='range' then u:set_attr('攻击范围',a.range/d.unitRange) end
    if not key or key=='period' then u:set_attr('攻击间隔',a.period) end
    if not key or key=='attack' then u:set_attr('物理攻击',a.attack) end
    if a.scale and (not key or key=='scale') then u:set_scale(a.scale) end
end
function M.spread(hero,enemies,stats)
    if not live(hero) then return end
    for i,u in ipairs(enemies) do
        if live(u) then
            local p=u:get_point()
            local x,y=xy(p)
            local body=stats[u].values.body
            local dx,dy=0,0
            local function avoid(v,r,j)
                local q=v:get_point()
                local dist=distance(p,q)
                if dist>=r or not wall.lineClear(p,q) then return end
                local force=math.min(18,(r-dist)*(v==hero and .7 or .48))
                if dist<.01 then dx=dx+(i>j and force or -force)
                else dx,dy=dx+(x-q:get_x())/dist*force,dy+(y-q:get_y())/dist*force end
            end
            avoid(hero,math.min(body+43,stats[u].values.range*.85),0)
            for j,v in ipairs(enemies) do if i~=j and live(v) then avoid(v,body+stats[v].values.body,j) end end
            local length=(dx*dx+dy*dy)^.5
            if length>2 then
                local step=math.min(1,18/length)
                local q=at(x+dx*step,y+dy*step)
                if clear(p,q) then u:set_point(q,true) end
            end
        end
    end
end
function M.think(t,hero,enemies,stats)
    local center=hero:get_point()
    local x,y=xy(center)
    local reserved={}
    for _,u in ipairs(enemies) do
        if live(u) then
            local d=stats[u]
            local v=d.values
            local slow=d.slowUntil and t<d.slowUntil and d.slow or 0
            if slow~=d.appliedSlow then
                d.appliedSlow=slow
                M.apply(u,d,slow,'speed')
            end
            local p=u:get_point()
            local r=distance(p,center)
            local front=math.max(85,v.range*.83)
            local a=math.atan(p:get_y()-y,p:get_x()-x)
            local chosen
            -- 前排够用时优先自己的最近点，拥堵时从两侧包抄，再退至下一圈。
            for ring=0,3 do
                local radius=front+ring*(v.body*2+10)
                local slots=math.max(3,math.floor(math.pi*radius/(v.body+3)))
                for j=0,slots-1 do
                    local z=a+math.ceil(j/2)*(j%2==0 and -1 or 1)*2*math.pi/slots
                    local q=at(x+radius*math.cos(z),y+radius*math.sin(z))
                    local free=clear(center,q)
                    if free then
                        for _,s in ipairs(reserved) do
                            if distance(q,s.p)<(v.body+s.r)*.96 then free=false;break end
                        end
                    end
                    if free then chosen=q;break end
                end
                if chosen then break end
            end
            if chosen then reserved[#reserved+1]={p=chosen,r=v.body} end
            if not chosen or r>v.range+350 or not wall.lineClear(p,center)
               or (r<=v.range+12 and distance(p,chosen)<=v.body+55 and distance(chosen,center)<v.range+5) then
                d.dest=nil
                wall.hunt(u,hero)
            elseif not d.dest or distance(chosen,d.dest)>48 or (not u:is_moving() and distance(p,chosen)>38) then
                d.dest=chosen
                if not wall.move(u,chosen) then u:move_to_pos(chosen,0) end
            end
        end
    end
end
return M
