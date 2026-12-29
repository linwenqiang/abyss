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
-- 距离判定只需投影到脚印边界的标量，实际寻路和净空检查才创建引擎点。
local function edgeDistance(p,w)
    local x,y=p:get_x(),p:get_y()
    local dx,dy
    if w.id then
        dx,dy=x-clamp(x,w.x,w.hx),y-clamp(y,w.y,w.hy)
    else
        dx,dy=x-w.point:get_x(),y-w.point:get_y()
    end
    return math.sqrt(dx*dx+dy*dy)
end
local function along(a,b,t)
    return at(a:get_x()+(b:get_x()-a:get_x())*t,a:get_y()+(b:get_y()-a:get_y())*t)
end
local function live(u) return u and u:is_exist() and u:is_alive() end
local tide=require 'tide'
local spacing=require 'spacing'
local S={}
local wildlife=require 'wildlife'
local ALERT,LEASH,MEMORY=1100,1300,3
local HERO={} -- 持久键，建筑者的坐标每次决策取新值。
local function key(w) return w.id and w or HERO end
function S.hero(h,u)
    return {point=h:get_point(),range=spacing.nativeReach(u,h)}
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
            if range>0 and edgeDistance(p,w)>range+.00001 then p=along(p,q,.05/range) end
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
            d.reason=w.id and '反击' or block and '绕行' or '追人'
            local target=w
            if block and not (kind and kind.threat and kind.threat.active and real and stalls<2 and require('meme').count(block)==0) then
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
        local function gap(k) return edgeDistance(a,current(k)) end
        local meme=require 'meme'
        local huntFarm=kind and meme.effects(kind).farmThreat
        local function farm(w)
            local e=huntFarm and w.id and meme.enabled(w)
            return e and e.gatherRadius
        end
        local choices={}
        local weights=kind and kind.threat or {}
        local function consider(k)
            local w=current(k)
            local r=gap(k)
            local last=s.d and s.d.primary==(w.id or 0)
            if w.id and r>(last and LEASH or ALERT) then return end
            local source=s.sources[k]
            local carrier=w.id and w or meme.hero
            local effects=meme.effects(carrier)
            local firing=t-(carrier.lastShot or -10)<1.6 and (not w.id or effects.shoot)
            local hot=firing or carrier.harvesting or t-(carrier.workAt or -10)<.5
            -- 普通空载墙只在近处参与竞争，远处由前进路径的首个阻挡拦截。
            if w.id and not (kind and kind.invasion) and not last and not source and not hot and r>math.max(400,body.reach)
                and meme.count(w)==0 and not weights.seekEmpty then return end
            local score=1200/(1+r/430)
            if source then score=score+(450+math.min(650,source.actual*14))*(1-(t-source.time)/4) end
            if hot then score=score+350 end
            if (carrier.healAt or 0)>t and effects.heal then score=score+200 end
            if hot and w.id then score=score+(weights.active or 0) end
            if w.id then
                if farm(w) then score=score+huntFarm end
                score=score+(weights.structure or 0)+math.min(weights.durabilityCap or 0,(w.maxHp or 0)*(weights.durability or 0))
                if weights.nearby then
                    for _,v in ipairs(layout.parts) do
                        if v~=w and (v.x-w.x)^2+(v.y-w.y)^2<=420^2 then score=score+weights.nearby end
                    end
                end
                if firing then score=score+(weights.fire or 0) end
                if weights.socket then score=score+weights.socket*meme.count(w) end
            end
            local contact=w.id and r<=(body.ranged and 110 or body.reach)+1e-6 and canHit(layout,a,w,body)
            -- 候补圈未接敌，允许沿相邻空位补防，避免队尾一直挤同一墙角。
            if last and r<=LEASH and not (s.d.waiting and w.id and #layout.parts>1) then score=score*(t-s.d.changed<.45 and 10 or 1.25) end
            choices[#choices+1]={w=w,priority=not not (weights.active and w.id and (hot or effects.reflect and contact)),score=score,contact=not not contact}
        end
        if not kind or not kind.invasion or gap(HERO)<=480 then consider(HERO) end
        for _,w in ipairs(layout.parts) do if nav.valid(w) then consider(w) end end
        local nearest=kind and kind.reselect
        table.sort(choices,function(x,y)
            if nearest then
                local dx,dy=edgeDistance(a,x.w),edgeDistance(a,y.w)
                if dx~=dy then return dx<dy end
            end
            if x.priority~=y.priority then return x.priority end
            if x.contact~=y.contact then return x.contact end
            if x.score~=y.score then return x.score>y.score end
            return (x.w.id or 0)<(y.w.id or 0)
        end)
        for _,choice in ipairs(choices) do
            local d,target,path=plan(choice.w)
            if d then
                if nearest then kind.reselect=nil end
                d.score=choice.score
                if target==choice.w then
                    d.reason=farm(target) and '噬源' or choice.contact and '贴身破障' or d.source and '反击' or target.id and '威胁' or '追人'
                end
                return d,target,path
            end
        end
    end
    local function hunt(u,hero,layout,t,c)
        local s,body=state(u),spacing.profile(u)
        local pad=clearance(body)
        local a,h,speed=c and c.a or u:get_point(),S.hero(hero,u),u:get_attr('移动速度')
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
            edgeDistance(a,lock==HERO and h or lock)>math.max(LEASH,body.reach+40)) then
            s.engaged,s.review,s.lease=nil,nil,nil
        end
        local contact
        for _,w in ipairs(layout.parts) do
            if edgeDistance(a,w)<=(body.ranged and 110 or body.reach)+1e-6 then contact=w;break end
        end
        if contact~=s.contact then s.contact,s.review=contact,nil end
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
            -- Spread periodic replans over six logic frames. All invalidations above
            -- still run immediately, then rejoin this actor's deterministic phase.
            local frame=math.floor(t*30+.5)
            s.review=(frame+1+(u:get_id()-frame-1)%6)/30-.00001
            if not d then
                tide.releaseFacing(u)
                nav.trace('NO_ROUTE t=%.3f actor=%d reason=%s',t,u:get_id(),s.failed and '连续卡住' or '无路')
                local k=tide.get(u)
                if k and k.invasion and speed>0 then
                    wildlife.chase(u,k,hero:get_point(),t)
                else u:stop() end
                s.d,s.sent,s.leg,s.sample,s.target,s.stuck,s.lease=nil,nil,nil,nil,nil,0,nil
                if s.failed then s.review=s.failed.untilTime end
                return
            end
            local swap=not s.d or s.d.primary~=d.primary or s.d.target~=d.target
            d.changed=swap and t or s.d.changed
            d.distance=edgeDistance(a,target)
            s.d,s.target,s.endpoint=d,target,path.point
            if swap then s.sample,s.stuck=nil,0 end
            if s.engaged~=key(target) then s.engaged=nil end
            s.leg=path.line[2]
            nav.trace('CHOICE t=%.3f actor=%d primary=%d target=%d reason=%s changed=%.3f distance=%.2f real=%.3f base=%.3f speed=%.3f extra=%.4f score=%.2f source=%s at=%s damage=%s',
                t,u:get_id(),d.primary,d.target,d.reason,d.changed,d.distance,d.actualLength,d.baseLength,speed,d.extra,d.score,
                tostring(d.source),tostring(d.sourceTime),tostring(d.damage))
        end
        local target=s.target
        if not target then return end
        if not target.id then target=h end
        s.d.distance=edgeDistance(a,target)
        local function finish(order)
            -- 攻城先站稳分配的攻击位，候补不能挤占前排。对英雄一进射程立即定身。
            local ready=(not target.id or not order or order.hold and not order.wait or speed<=0)
                and canHit(layout,a,target,body)
            if not ready or not target.id then tide.releaseFacing(u) end
            if ready then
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
                if s.sent~='hold' then u:stop();s.sent='hold' end
                nav.engage(u,hero)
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
                    if wildlife.chase(u,tide.get(u),order.next,t) then s.sent=order.next end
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
                if wildlife.chase(u,tide.get(u),p,t) then s.sent=p end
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
            local alive=live(u)
            local planted=alive and (tide.get(u) or {}).planted
            if alive and (planted or tide.charging(u)) then
                local p=u:get_point()
                local target=planted and tide.get(u).plantedTarget
                if target and not tide.charging(u) then attacks[#attacks+1]={source=u,target=target} end
                group[#group+1]={u=u,a=p,seat=p,stationary=true}
                local s=state(u)
                s.sent,s.review,s.sample=nil,nil,nil
            elseif alive and u:is_enemy(hero) then
                if spacing.profile(u).ranged then
                    local target=plan(u,hero)
                    if target then attacks[#attacks+1]={source=u,target=target} end
                else group[#group+1]={u=u,a=u:get_point()} end
            end
        end
        for _,c in ipairs(group) do c.uid=c.u:get_id() end
        table.sort(group,function(a,b) return a.uid<b.uid end)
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
                tide.hurt(u,t,w)
                s.sources[w]={time=t,actual=actual,epoch=w.disarm}
                nav.trace('SOURCE t=%.3f actor=%d source=%d actual=%g',t,u:get_id(),w.id or 0,actual)
            end
        end,
        decision=function(u) return agents[u] and agents[u].d end,
        invalidate=function(u,w)
            local s=agents[u]
            if not s then return false end
            s.sources[w]=nil
            if s.target==w or s.engaged==w or s.contact==w or s.lease and s.lease.key==w
                or s.d and (s.d.primary==w.id or s.d.target==w.id) then
                agents[u]=nil
                return true
            end
        end,
        forget=function(u) tide.releaseFacing(u);agents[u]=nil end,
        reset=function() for u in pairs(agents) do tide.releaseFacing(u) end;agents={} end,
    }
end
return S
