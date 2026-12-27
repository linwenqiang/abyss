-- 前排稳定，后排在接触圆上向两侧寻找可通行落点，不把动态单位写进寻路图。
local pad=require('buildings').enemyClearance
local function distance2(x,y,b)
    return (x-b.x)^2+(y-b.y)^2
end
return function(enemies,hero,wall)
    if not hero or not hero:is_alive() then return end
    local center=hero:get_point()
    local units={[0]={p=center,x=center:get_x(),y=center:get_y(),gap=90}}
    for _,u in ipairs(enemies) do
        if u:is_exist() and u:is_alive() then
            local p=u:get_point()
            local x,y=p:get_x(),p:get_y()
            local d=wall.decision(u)
            units[#units+1]={u=u,x=x,y=y,p=p,id=u:get_id(),gap=158,target=d and d.target,
                rank=d and d.distance or math.sqrt(distance2(x,y,units[0]))}
        end
    end
    table.sort(units,function(a,b) return a.rank<b.rank or a.rank==b.rank and a.id<b.id end)
    for i,a in ipairs(units) do
        local function overlap(x,y)
            for j=0,i-1 do
                local b=units[j]
                if distance2(x,y,b)<b.gap^2-.1 then return b end
            end
        end
        local b=overlap(a.x,a.y)
        if b then
            local angle=math.rad(b.p:get_angle_with(a.p))
            local best,score
            -- 同线追兵优先向侧方挪一步，避免每帧沿原路线被顶回。
            local queued=b.target and b.target==a.target and a.rank>b.rank+80
            for n=0,23 do
                local delta=((n+1)//2)*(n%2==0 and 1 or -1)*math.pi/12
                local x=b.x+b.gap*math.cos(angle+delta)
                local y=b.y+b.gap*math.sin(angle+delta)
                local cost=distance2(x,y,a)+(queued and n==0 and 2500 or 0)
                if not overlap(x,y) and (not score or cost<score) then
                    local q=y3.point.create(x,y)
                    if wall.enemySpace(a.p,q,pad) then
                        best,score=q,cost
                        if n==0 and not queued or queued and n>=1 then break end
                    end
                end
            end
            if best then
                a.u:set_point(best,false)
                a.p,a.x,a.y=best,best:get_x(),best:get_y()
            end
        end
    end
end
