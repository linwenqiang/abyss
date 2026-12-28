-- 只从出生点的连通分量抽样。端点与边中点均留 100，母脉另留 170。
local E={}
local function grid()
    local blocked,large={},{}
    local function mark(x,y)
        for i=math.ceil((x-195+260)/100),math.floor((x+195+260)/100) do
            for j=math.ceil((y-195-105)/100),math.floor((y+195-105)/100) do
                local key=i*256+j
                large[key]=true
                local offset=math.max(math.abs(x+260-i*100),math.abs(y-105-j*100))
                if offset<=125 then blocked[key]=true end
            end
        end
    end
    for _,name in ipairs{'scenery_cells','shelf_cells'} do require(name)(mark,function() end) end
    local queue={{x=-260,y=105,d=0}}
    blocked[0]=true
    for _,a in ipairs(queue) do
        for _,delta in ipairs{{200,0},{-200,0},{0,200},{0,-200}} do
            local x,y=a.x+delta[1],a.y+delta[2]
            local id=(x+260)/100*256+(y-105)/100
            if not blocked[id] and not blocked[id-delta[1]*1.28-delta[2]/200] and math.abs(x)<4820 and math.abs(y)<4820 then
                blocked[id]=true
                queue[#queue+1]={x=x,y=y,d=(x+260)^2+(y-105)^2,parent=a,large=not large[id]}
            end
        end
    end
    return queue
end
local function gap(p,q) return (p.x-q.x)^2+(p.y-q.y)^2 end
local types={
    {'原质母脉',{'boss','ZC'}},
    {'菌林',{'fin','G'},{'fin','X'},{'ram','Z'}},
    {'腐殖潮坑',{'sac','O'},{'ram','F'},{'sac'}},
    {'原质晶簇',{'eel','L'},{'bell','C'},{'eel'}},
    {'菌林',{'fin','E'},{'fin','X'}},
    {'腐殖潮坑',{'sac','O'},{'ram','Z'}},
    {'原质晶簇',{'eel','L'},{'bell','C'}},
}
function E.generate(seed,clear)
    local state=seed%2147483646+1
    local function pick(n)
        state=state*48271%2147483647
        return 1+state%n
    end
    local cells=grid()
    for i=#cells,2,-1 do
        local j=pick(i)
        cells[i],cells[j]=cells[j],cells[i]
    end
    local world={seed=seed,camp={},groups={}}
    local function valid(p)
        if p.valid==nil then
            p.valid=not clear or ((not p.parent or valid(p.parent)) and clear(p,p.parent or p))
        end
        return p.valid
    end
    for _,p in ipairs(cells) do
        if p.d>=380^2 and p.d<700^2 and valid(p) then
            world.camp[#world.camp+1]=p
            if #world.camp==5 then break end
        end
    end
    assert(#world.camp>=4)
    for index,row in ipairs(types) do
        local size=index==1 and 5 or 2+pick(2)-1
        local function collect(c,spacing)
            if index==1 and not c.large or c.used or c.d<(index==1 and 4320 or 1450)^2 or index>1 and c.d>(row[1]=='菌林' and 2450 or 4250)^2 then return end
            for _,other in ipairs(world.groups) do if gap(other,c)<spacing^2 then return end end
            if not valid(c) then return end
            local pts={c}
            for _,p in ipairs(cells) do
                if not p.used and p.d>1100^2 and gap(p,c)<=450^2 and gap(p,c)>=(index==1 and 300 or 200)^2 and valid(p) then
                    pts[#pts+1]=p
                    if #pts==size+#row-1 then return pts end
                end
            end
        end
        local function choose()
            for _,spacing in ipairs{2100,1600,1200} do
                for _,c in ipairs(cells) do
                    local pts=collect(c,spacing)
                    if pts then return pts end
                end
            end
        end
        local pts=choose()
        -- 罕见的贪心布局无剩余空间时，重建经过实机核验的完整布局，绝不跳过净空检查。
        if not pts then
            assert(seed~=17,'母脉地图碰撞数据已变更')
            return E.generate(17,clear)
        end
        local g={name=row[1],x=pts[1].x,y=pts[1].y,points=pts,units={},resources={},index=index}
        world.groups[index]=g
        for i,p in ipairs(pts) do
            p.used=true
            if row[i+1] then
                p.id,p.keys=table.unpack(row[i+1])
                g.units[i]=p
            else
                g.resources[#g.resources+1]=p
            end
        end
    end
    for _,g in ipairs(world.groups) do
        for _,p in ipairs(g.units) do
            p.state=pick(2147483646)
        end
    end
    return world
end
local function roll(p,n)
    p.state=p.state*48271%2147483647
    return p.state%n
end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function point(p) return y3.point.create(p.x,p.y) end
function E.start(round,spawn,trace)
    local args=require 'y3.develop.arg'
    local seed=E.seed or tonumber(args and args.lua_abyss_seed) or (y3.game.get_game_init_time_stamp()+round*7919)%2147483646
    local wall=require 'wall'
    local world=E.generate(seed,function(p,q)
        local a=point(p)
        return wall.enemySpace(a,a,p.large and 145 or 85) and wall.enemySpace(a,point(q),65)
    end)
    E.current=world
    world.trace=trace
    for _,g in ipairs(world.groups) do
        for _,p in ipairs(g.units) do
            p.u,p.kind=spawn(p)
            p.kind.home=g
            p.nextWalk=y3.game.current_game_run_time()+.4+roll(p,560)/100
            p.kind.idlePhase=roll(p,45)/100
            p.kind.idleRate=.88+roll(p,25)/100
        end
        trace('HABITAT seed=%d group=%d name=%s x=%d y=%d resources=%d guards=%d',seed,g.index,g.name,g.x,g.y,#g.resources,#g.units)
    end
    world.boss=world.groups[1].units[1].u
    return world
end
function E.step(world,hero,t,parts)
    local h=hero:get_point()
    local pos={x=h:get_x(),y=h:get_y()}
    local cleared,active=0,0
    for _,g in ipairs(world.groups) do
        local alive,reason=0,nil
        for _,p in ipairs(g.units) do
            if live(p.u) then
                alive=alive+1
                if p.u:get_hp()<p.kind.hp then reason='damage' end
            else reason='kill' end
        end
        if alive==0 then cleared=cleared+1
        elseif not g.alert then
            if gap(pos,g)<900^2 then reason='hero' end
            for _,w in ipairs(parts) do if gap(w,g)<890^2 then reason='build' end end
            for _,p in ipairs(g.resources) do if p.node.total>0 then reason='harvest' end end
            if reason then
                g.alert=true
                world.trace('ALERT group=%d via=%s t=%.2f',g.index,reason,t)
                require('combat_sound').play('wave',nil,t)
                for _,p in ipairs(g.units) do if live(p.u) then p.u:stop() end end
            elseif g.index~=1 then
                for i,p in ipairs(g.units) do
                    if t>=p.nextWalk then
                        if p.walking then
                            if not p.u:is_moving() or t>=p.walking then
                                p.u:stop()
                                p.walking=nil
                                p.nextWalk=t+.65+roll(p,350)/100
                            end
                        else
                            local a=p.u:get_point()
                            p.nextWalk=t+.4+roll(p,130)/100
                            for attempt=1,8 do
                                local c=g.points[1+roll(p,#g.points)]
                                local dest=y3.point.create(c.x+roll(p,221)-110,c.y+roll(p,221)-110)
                                if (dest:get_x()-a:get_x())^2+(dest:get_y()-a:get_y())^2>110^2
                                    and require('wall').enemySpace(a,dest,85) then
                                    p.u:move_to_pos(dest,0)
                                    p.walking=t+5
                                    p.nextWalk=t+.3
                                    if not p.seenWalk then
                                        world.trace('PATROL group=%d actor=%d t=%.2f',g.index,i,t)
                                        p.seenWalk=true
                                    end
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
        if alive>0 and g.alert then active=active+1 end
    end
    world.cleared,world.active=cleared,active
end
return E
