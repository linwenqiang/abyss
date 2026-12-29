-- 只从出生点的连通分量抽样。端点与边中点均留 100，母脉另留 170。
local E={}
local wildlife=require 'wildlife'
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
function E.generate(seed,clear,retry)
    retry=retry or 0
    assert(retry<8,"no safe habitat layout")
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
            return E.generate(17,clear,retry+1)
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
    -- 保留每只守卫到出生点的树路径，矿点只能放在保留路径外的枝端。
    -- 资源间距至少 200，朝父节点方向留出 153 cm 的采集站位。
    local function reserve(q)
        while q do q.route=true;q=q.parent end
    end
    for _,g in ipairs(world.groups) do for _,p in ipairs(g.units) do reserve(p) end end
    for _,q in ipairs(cells) do if q.parent then q.parent.branch=true end end
    local function mineral(p,c,lo,hi)
        local function accept(q)
            if gap(q,world.groups[1])<300^2 or q.route or q.mine or not q.parent or q.d<lo^2 or gap(q,c)>hi^2 then return end
            local parent=q.parent
            while parent do
                if parent.mine then return end
                parent=parent.parent
            end
            if not valid(q) then return end
            reserve(q.parent)
            q.mine=true
            return q
        end
        if not p.branch and accept(p) then return p end
        for _,q in ipairs(cells) do if not q.branch and accept(q) then return q end end
        if accept(p) then return p end
        for _,q in ipairs(cells) do if accept(q) then return q end end
    end
    for i,p in ipairs(world.camp) do
        world.camp[i]=assert(mineral(p,{x=-260,y=105},380,699),'camp stand')
    end
    for _,g in ipairs(world.groups) do
        for i,p in ipairs(g.resources) do
            local q=mineral(p,g,1100,700) or mineral(p,g,1100,890)
            if not q then return E.generate(seed+7919,clear,retry+1) end
            g.resources[i],g.points[#g.units+i]=q,q
        end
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
    seed=world.seed
    E.current=world
    world.trace=trace
    if not E.reference then
        world.groups[1].units={}
        -- 同一种群中精英的模因来自当地词池。
        for _,g in ipairs(world.groups) do
            if g.index>1 and g.name~='菌林' then
                local pool=g.name=='腐殖潮坑' and 'OZF' or 'LCF'
                local shift=roll(g.units[1],3)
                for i,p in ipairs(g.units) do
                    if p.keys then local j=1+(shift+i)%3;p.keys=pool:sub(j,j) end
                end
            end
        end
    end
    for _,g in ipairs(world.groups) do
        for _,p in ipairs(g.units) do
            p.u,p.kind=spawn(p)
            p.kind.home,p.kind.ai=g,'IDLE'
            p.hp=p.u:get_hp()
            p.nextWalk=y3.game.current_game_run_time()+.4+roll(p,560)/100
            p.kind.idlePhase=roll(p,45)/100
            p.kind.idleRate=.88+roll(p,25)/100
        end
        trace('HABITAT seed=%d group=%d name=%s x=%d y=%d resources=%d guards=%d',seed,g.index,g.name,g.x,g.y,#g.resources,#g.units)
    end
    world.boss=E.reference and world.groups[1].units[1].u or nil
    return world
end
-- 订阅归本轮地图所有。进出事件锁存短暂穿越，低频校正处理创建时已在圈内的单位。
function E.close(world)
    if not world or world.closed then return end
    world.closed=true
    local count=0
    for _,g in ipairs(world.groups) do
        if g.area then
            g.enter:remove()
            g.leave:remove()
            g.area:remove()
            g.area,g.enter,g.leave=nil,nil,nil
            count=count+1
        end
    end
    world.trace('AREA_CLEAR count=%d',count)
    if E.current==world then E.current=nil end
end
function E.watch(world,hero)
    if not y3.area or not y3.area.create_circle_area then return end
    for _,g in ipairs(world.groups) do
        local function sense(inside)
            return function(_,d)
                if world.closed or d.unit~=hero then return end
                g.inside=inside
                if inside then g.crossed=true end
                world.trace('AREA_EVENT group=%d enter=%s',g.index,tostring(inside))
            end
        end
        g.area=assert(y3.area.create_circle_area(point(g),900))
        g.enter=g.area:event('区域-进入',sense(true))
        g.leave=g.area:event('区域-离开',sense(false))
    end
    world.trace('AREA_CREATE count=%d',#world.groups)
end
function E.step(world,hero,t,parts)
    if world.closed then return end
    local h=hero:get_point()
    local pos={x=h:get_x(),y=h:get_y()}
    local cleared,active=0,0
    for _,g in ipairs(world.groups) do
        local alive,reason,engaged=0,nil,false
        for _,p in ipairs(g.units) do
            if live(p.u) then
                alive=alive+1
                local hp=p.u:get_hp()
                if hp<p.hp then reason='damage' end
                p.hp=hp
                local k=p.kind
                if k.pushed or k.planted or k.cast or k.stunned or k.encounter and k.encounter.area then engaged=true end
            elseif not p.dead then p.dead=true;reason='kill' end
        end
        if not g.area or t>=(g.verifyAt or 0) then
            g.inside=gap(pos,g)<900^2
            g.verifyAt=t+1
        end
        if g.inside or g.crossed then reason='hero' end
        g.crossed=nil
        for _,w in ipairs(parts) do if gap(w,g)<890^2 then reason='build' end end
        for _,p in ipairs(g.resources) do
            if p.node.total>(p.taken or 0) then reason='harvest' end
            p.taken=p.node.total
        end
        if reason then g.lastContact=t end
        if g.alert and not engaged and gap(pos,g)>2100^2 and t-(g.lastContact or 0)>3 then
            g.alert=false
            world.trace('LEASH group=%d t=%.2f',g.index,t)
            for _,p in ipairs(g.units) do
                if live(p.u) then
                    require('wall').forgetTarget(p.u)
                    wildlife.enter(p.u,p.kind,'RETURN_HOME')
                    p.walking=nil
                end
            end
        end
        if alive==0 then cleared=cleared+1
        elseif not g.alert then
            if reason then
                g.alert=true
                world.trace('ALERT group=%d via=%s t=%.2f',g.index,reason,t)
                require('combat_sound').play('wave',nil,t)
                for _,p in ipairs(g.units) do if live(p.u) then wildlife.enter(p.u,p.kind,'CHASE') end end
            else
                for i,p in ipairs(g.units) do
                    if live(p.u) and not wildlife.returning(p,t) and g.index~=1 and t>=p.nextWalk
                        and not require('combat_debug').monster.frozen then
                        if p.walking then
                            if not p.u:is_moving() or t>=p.walking then
                                wildlife.enter(p.u,p.kind,'IDLE')
                                p.walking=nil
                                p.nextWalk=t+.65+roll(p,350)/100
                            end
                        else
                            local a=p.u:get_point()
                            p.nextWalk=t+.4+roll(p,130)/100
                            for attempt=1,8 do
                                local c=g.points[1+roll(p,#g.points)]
                                local dest=y3.point.create(c.x+roll(p,421)-210,c.y+roll(p,421)-210)
                                if (dest:get_x()-a:get_x())^2+(dest:get_y()-a:get_y())^2>110^2
                                    and require('wall').enemySpace(a,dest,85) then
                                    wildlife.enter(p.u,p.kind,'PATROL')
                                    wildlife.move(p.u,p.kind,'PATROL',dest)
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
