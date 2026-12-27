-- 每波独立的短时反击记录。寻路与施工共用同一张可见图和净空判定。
local B=require 'buildings'
local combat=require 'combat_debug'
local function clearance(body) return math.max(B.enemyClearance,body.radius) end
local function at(x,y) return y3.point.create(x,y) end
local function clamp(x,c,r) return math.max(c-r,math.min(c+r,x)) end
local function edge(w,p)
    if not w.id then return w.point end
    return at(clamp(p:get_x(),w.x,w.hx),clamp(p:get_y(),w.y,w.hy))
end
local function along(a,b,t)
    return at(a:get_x()+(b:get_x()-a:get_x())*t,a:get_y()+(b:get_y()-a:get_y())*t)
end
local function live(u) return u and u:is_exist() and u:is_alive() end
local spacing=require 'spacing'
local S={}
local ALERT,LEASH,MEMORY=300,360,3
local HERO={} -- 持久键，建筑者的坐标每次决策取新值。
local function key(w) return w.id and w or HERO end
function S.hero(h,u)
    return {point=h:get_point(),range=u:get_attr('攻击范围')}
end
function S.new(nav)
    local distance=nav.distance
    local function clear(layout,a,b,radius,ignore)
        return nav.clear(layout,a,b,radius,ignore) and nav.terrain(a,b,radius)
    end
    local agents={}
    local function state(u)
        if not agents[u] then agents[u]={sources={}} end
        return agents[u]
    end
    local function canHit(layout,p,w,body)
        local pad=clearance(body)
        local q=edge(w,p)
        local d=distance(p,q)
        -- 贴身落墙后允许就地破墙，不要求先从窄缝退出。
        return d<=(w.range or body.reach)+.00001 and (nav.stand(layout,p,pad)
            or w.id and d>0 and d<pad and nav.stand(layout,p,0))
            and clear(layout,p,q,0,w)
    end
    -- 从起点和每个可达拐点向脚印投影，另采四边、角点，避免贴墙目标丢失。
    local function route(layout,a,w,body,avoid)
        local pad=clearance(body)
        local range=w.range or body.reach
        if canHit(layout,a,w,body) then return {cost=0,point=a,line={a}} end
        local best
        local function finish(node,p)
            local cost=node.cost+distance(node.p,p)
            if best and cost>=best.cost or avoid and distance(avoid,p)<30 then return end
            if not canHit(layout,p,w,body) or not clear(layout,node.p,p,pad) then return end
            local line={p}
            local n=node
            while n do table.insert(line,1,n.p);n=n.parent end
            best={cost=cost,line=line,point=p}
        end
        local function project(node)
            local q=edge(w,node.p)
            local d=distance(node.p,q)
            local p=along(node.p,q,math.max(0,1-range/math.max(.001,d)))
            -- 原生点坐标可能向外舍入；仅在采样越界时内收，不放宽命中判定。
            if range>0 and distance(p,edge(w,p))>range+.00001 then p=along(p,q,.05/range) end
            finish(node,p)
        end
        local root={cost=0,p=a}
        project(root)
        if best then return best end
        -- 直达失败才为沿途静态阻挡生成临时拐点。两种路长都复用同一净空图，
        -- 不把地形加进实际建筑列表，避免误选为破障目标。
        local terrain={}
        nav.terrain(a,edge(w,a),pad,terrain)
        local graph=layout
        if #terrain>0 then
            for _,part in ipairs(layout.parts) do terrain[#terrain+1]=part end
            graph={parts=terrain}
        end
        local nodes=nav.network(graph,pad)
        local front,seen={},{}
        for i,v in ipairs(nodes) do
            local d=distance(a,v.p)
            if d>nav.turn and nav.stand(layout,v.p,pad) and clear(layout,a,v.p,pad) then
                front[i]={cost=d,p=v.p,parent=root}
            end
        end
        local reachable={root}
        while true do
            local k,node
            for i=1,#nodes do
                local n=front[i]
                if not seen[i] and n and (not node or n.cost<node.cost) then k,node=i,n end
            end
            if not node or best and node.cost>=best.cost then break end
            seen[k]=true
            reachable[#reachable+1]=node
            project(node)
            for j,length in pairs(nodes[k].edges) do
                local cost=node.cost+length
                if not seen[j] and (not front[j] or cost<front[j].cost) and nav.stand(layout,nodes[j].p,pad)
                    and nav.terrain(node.p,nodes[j].p,pad) then
                    front[j]={cost=cost,p=nodes[j].p,parent=node}
                end
            end
        end
        for i=0,7 do
            local dx,dy=math.cos(i*math.pi/4),math.sin(i*math.pi/4)
            local x,y=w.x or w.point:get_x(),w.y or w.point:get_y()
            local function sign(d) return math.abs(d)<.01 and 0 or d<0 and -1 or 1 end
            local p=at(x+sign(dx)*(w.hx or 0)+dx*range,y+sign(dy)*(w.hy or 0)+dy*range)
            for _,node in ipairs(reachable) do finish(node,p) end
        end
        return best
    end
    -- 二分定位净空首次不足处，末段只检查攻击线。相切和圆角完全沿用移动判定。
    local function first(layout,path,w,pad)
        local line=path.line
        for i=1,#line do
            local a,b=line[i],line[i+1] or edge(w,line[i])
            local radius=line[i+1] and pad or 0
            local best,when=nil,math.huge
            for _,part in ipairs(layout.parts) do
                local one={parts={part}}
                if part~=w and not nav.clear(one,a,b,radius) then
                    local lo,hi=0,1
                    for _=1,24 do
                        local t=(lo+hi)/2
                        if nav.clear(one,a,along(a,b,t),radius) then lo=t else hi=t end
                    end
                    if hi<when or hi==when and part.id<best.id then best,when=part,hi end
                end
            end
            if best then return best end
        end
    end
    local function choose(layout,a,h,s,t,speed,stuck,body,kind)
        local function plan(w)
            if speed<=0 and not canHit(layout,a,w,body) then return end
            local stalls=s.d and s.d.primary==(w.id or 0) and stuck or 0
            local real=route(layout,a,w,body)
            local base=route({parts=w.id and {w} or {}},a,w,body)
            local d={primary=w.id or 0,speed=speed,actualLength=real and real.cost or math.huge,
                     baseLength=base and base.cost or math.huge,time=t}
            d.extra=base and (d.actualLength-d.baseLength)/math.max(speed,.001) or 0
            local block=base and first(layout,base,w,clearance(body))
            local locked=s.d and s.d.primary==d.primary and s.block==block
            d.reason=w.id and '反击' or block and '绕行' or '追人'
            local target=w
            if block and (locked or d.extra>=1 or stalls>=2 or not real) then
                local approach=route(layout,a,block,body)
                if approach then
                    d.reason=stalls>=2 and '脱困破障' or '破障'
                    real,target=approach,block
                end
            end
            if not real then return end
            if stalls==1 then real=route(layout,a,target,body,s.endpoint) or real end
            d.target=target.id or 0
            -- 连续两秒没有推进时只跳过刚试过的路段；在本轮继续检查其他塔和英雄。
            if real.cost>0 and d.reason~='脱困破障' then
                if stalls>=2 and s.d.target==d.target then
                    s.failed={first=s.firstLeg,last=s.leg,untilTime=t+1}
                end
                local f=s.failed
                if f and (distance(f.first,real.line[2])<nav.turn or distance(f.last,real.line[2])<nav.turn) then return end
            end
            local source=s.sources[key(w)]
            if source then d.source,d.sourceTime,d.damage=w.id or 0,source.time,source.actual end
            return d,target,real
        end
        local function current(k) return k==HERO and h or k end
        local function gap(k) return distance(a,edge(current(k),a)) end
        local function nearer(x,y)
            local dx,dy=gap(x),gap(y)
            return dx<dy or dx==dy and (x.id or 0)<(y.id or 0)
        end
        if kind and require('meme').has(kind,'G') then
            local farms={}
            for _,w in ipairs(layout.parts) do
                if nav.valid(w) and require('meme').active(w,'G') and gap(w)<=1100 then farms[#farms+1]=w end
            end
            table.sort(farms,nearer)
            for _,w in ipairs(farms) do
                local d,target,path=plan(w)
                if d then d.reason='噬源';return d,target,path end
            end
        end
        local lock=s.engaged
        local lease=s.lease
        if not lock and lease and lease.layout==layout and not next(s.sources)
            and lease.key~=HERO and nav.valid(lease.key)
            and gap(lease.key)<=LEASH then
            lock=lease.key
        end
        local attackers={}
        for k in pairs(s.sources) do
            if not lock or k~=lock and (not s.sources[lock] or
                gap(k)<gap(lock) and canHit(layout,a,current(k),body)) then
                attackers[#attackers+1]=k
            end
        end
        table.sort(attackers,function(x,y)
            if not lock and s.d and gap(x)>ALERT and gap(y)>ALERT then
                if x==y then return false end
                if s.d.primary==(x.id or 0) then return true end
                if s.d.primary==(y.id or 0) then return false end
            end
            return nearer(x,y)
        end)
        for _,k in ipairs(attackers) do
            local d,target,path=plan(current(k))
            if d then
                if target==current(k) then d.reason='反击' end
                return d,target,path
            end
        end
        if lock then
            local d,target,path=plan(current(lock))
            if d then
                if target==current(lock) then d.reason=s.sources[lock] and '反击' or '接敌' end
                return d,target,path
            end
            s.engaged=nil
        end
        local nearby={}
        if gap(HERO)<=ALERT then nearby[1]=HERO end
        for _,w in ipairs(layout.parts) do
            if gap(w)<=math.max(ALERT,body.reach) and nav.valid(w) then nearby[#nearby+1]=w end
        end
        table.sort(nearby,nearer)
        for _,k in ipairs(nearby) do
            local d,target,path=plan(current(k))
            if d then
                if target==current(k) then d.reason=k==HERO and '近战' or '警戒' end
                return d,target,path
            end
        end
        return plan(h)
    end
    local function hunt(u,hero,layout,t,c)
        local s,body=state(u),spacing.profile(u)
        local pad=clearance(body)
        local a,h,speed=u:get_point(),S.hero(hero,u),u:get_attr('移动速度')
        if combat.monster.frozen then speed=0 end
        if s.frozen~=combat.monster.frozen or s.disarmed~=combat.monster.disarmed then
            s.frozen,s.disarmed=combat.monster.frozen,combat.monster.disarmed
            s.sent,s.review,s.sample=nil,nil,nil
        end
        if s.stationary~=(speed<=0) then s.stationary,s.review=speed<=0,nil end
        local changed=layout~=s.layout
        local direct=canHit(layout,a,h,body)
        local lock=s.engaged
        if lock and (lock~=HERO and not nav.valid(lock) or
            distance(a,edge(lock==HERO and h or lock,a))>math.max(LEASH,body.reach+40)) then
            s.engaged,s.review,s.lease=nil,nil,nil
        end
        if not s.engaged then
            local nearest,range=nil,math.max(ALERT,body.reach)
            local function consider(w)
                local r=distance(a,edge(w,a))
                if r<range or r==range and (not nearest or (w.id or 0)<(nearest.id or 0)) then
                    nearest,range=key(w),r
                end
            end
            consider(h)
            for _,w in ipairs(layout.parts) do consider(w) end
            if nearest~=s.near then s.near,s.review=nearest,nil end
        end
        for w,r in pairs(s.sources) do
            if t-r.time>MEMORY or w~=HERO and (not nav.valid(w) or r.epoch~=w.disarm or not u:is_enemy(w.unit)) then
                s.sources[w]=nil
                s.review=nil
            end
        end
        if changed then
            s.layout,s.failed,s.stuck,s.sample=layout,nil,0,nil
            s.review=nil
        end
        if direct~=(s.direct or false) then s.direct,s.review=direct,nil end
        if s.failed and t>=s.failed.untilTime then s.failed=nil end
        local leg=s.leg
        if leg and (distance(a,leg)<=nav.turn or not clear(layout,a,leg,pad)) then s.review=nil end
        -- 每帧先记旧路段的推进，再更换拐点；跨段比较剩余距离会把正常转弯算成卡住。
        if s.sample then
            local remaining=distance(a,s.leg)
            s.progress=s.progress+s.remaining-remaining
            s.remaining=remaining
        end
        if s.sample and t-s.sample>=1 then
            if s.progress<10 then
                if s.stuck==0 then s.firstLeg=s.leg end
                s.stuck=s.stuck+1
                s.review,s.sent=nil,nil
            else s.stuck=0 end
            s.sample=nil
        end
        if not s.review or t>=s.review then
            local d,target,path=choose(layout,a,h,s,t,speed,s.stuck,body,require('tide').get(u))
            s.review=t+1
            if not d then
                nav.trace('NO_ROUTE t=%.3f actor=%d reason=%s',t,u:get_id(),s.failed and '连续卡住' or '无路')
                u:stop()
                s.d,s.sent,s.leg,s.sample,s.target,s.stuck,s.lease=nil,nil,nil,nil,nil,0,nil
                if s.failed then s.review=s.failed.untilTime end
                return
            end
            local swap=not s.d or s.d.primary~=d.primary or s.d.target~=d.target
            d.changed=swap and t or s.d.changed
            d.distance=distance(a,edge(target,a))
            s.d,s.target,s.endpoint=d,target,path.point
            s.block=target.id~=nil and target.id~=d.primary and target or nil
            if swap then s.sample,s.stuck=nil,0 end
            if s.engaged~=key(target) then s.engaged=nil end
            s.leg=path.line[2]
            nav.trace('CHOICE t=%.3f actor=%d primary=%d target=%d reason=%s changed=%.3f distance=%.2f real=%.3f base=%.3f speed=%.3f extra=%.4f source=%s at=%s damage=%s',
                t,u:get_id(),d.primary,d.target,d.reason,d.changed,d.distance,d.actualLength,d.baseLength,speed,d.extra,
                tostring(d.source),tostring(d.sourceTime),tostring(d.damage))
        end
        local target=s.target
        if not target then return end
        if not target.id then target=h end
        s.d.distance=distance(a,edge(target,a))
        local function finish(order)
            if (not order or order.hold and not order.wait or speed<=0) and canHit(layout,a,target,body) then
                s.engaged=key(target)
                s.leg,s.sample,s.stuck=nil,nil,0
                if not combat.canAttack() then
                    if s.sent~='hold' then u:stop();s.sent='hold' end
                    return
                end
                if target.id then
                    if s.sent~='hold' then u:stop();s.sent='hold' end
                    return target
                end
                if s.sent~='hero' then u:attack_target(hero,0);s.sent='hero' end
                return
            end
            if order then
                if not order.seat and s.leg then
                    if order.next and not order.detour then
                        if not s.sample then s.sample,s.progress=t,0 end
                        s.remaining=distance(a,s.leg)
                    else
                        s.sample,s.stuck=nil,0
                    end
                end
                if order.next then
                    u:move_to_pos(order.next,0)
                    s.sent=order.next
                elseif s.sent~='hold' then u:stop();s.sent='hold' end
                return
            end
            if speed<=0 then u:stop();s.review=nil;return end
            if not s.leg then s.review=nil;return end
            local p=s.leg
            if distance(p,s.endpoint)<.01 then
                -- 原生移动会提前停步；终点向内留一段，仍逐段验净空。
                local q=edge(target,p)
                local inner=along(p,q,nav.turn/math.max(nav.turn,distance(p,q)))
                if nav.stand(layout,inner,pad) and clear(layout,a,inner,pad) then p=inner end
            end
            if not s.sample then s.sample,s.progress=t,0 end
            s.remaining=distance(a,s.leg)
            if not s.sent or s.sent=='hold' or s.sent=='hero' or distance(s.sent,p)>1 then
                u:move_to_pos(p,0)
                s.sent=p
            end
        end
        if not c then s.lease=nil;return finish() end
        c.s,c.target,c.key,c.speed,c.leg,c.finish=s,target,key(target),speed,s.leg,finish
        c.clear=function(p,q)
            return nav.stand(layout,q,pad) and clear(layout,p,q,pad)
        end
        c.hit=function(p) return canHit(layout,p,target,body) end
    end
    local function pack(list,hero,plan)
        local group,attacks={},{}
        for _,u in ipairs(list) do
            if live(u) and require('tide').charging(u) then
                local p=u:get_point()
                group[#group+1]={u=u,a=p,seat=p,stationary=true}
                local s=state(u)
                s.sent,s.review,s.sample=nil,nil,nil
            elseif live(u) and u:is_enemy(hero) then
                if spacing.profile(u).ranged then
                    local target=plan(u,hero)
                    if target then attacks[#attacks+1]={source=u,target=target} end
                else group[#group+1]={u=u,a=u:get_point()} end
            end
        end
        table.sort(group,function(a,b) return a.u:get_id()<b.u:get_id() end)
        for _,c in ipairs(group) do
            if not c.stationary then c.targetHit=plan(c.u,hero,#group>1 and c or nil) end
        end
        if #group>1 then spacing.assign(group) end
        for _,c in ipairs(group) do
            if c.targetHit then attacks[#attacks+1]={source=c.u,target=c.targetHit} end
        end
        return attacks
    end
    return {
        pack=pack,hunt=hunt,
        canHit=function(layout,p,w,u) return canHit(layout,p,w,spacing.profile(u)) end,
        record=function(w,u,t,actual)
            if actual>0 and live(u) then
                local s=state(u)
                w=w or HERO
                if not s.sources[w] then s.review=nil end
                s.sources[w]={time=t,actual=actual,epoch=w.disarm}
                nav.trace('SOURCE t=%.3f actor=%d source=%d actual=%g',t,u:get_id(),w.id or 0,actual)
            end
        end,
        decision=function(u) return agents[u] and agents[u].d end,
        forget=function(u) agents[u]=nil end,
        reset=function() agents={} end,
    }
end
return S
