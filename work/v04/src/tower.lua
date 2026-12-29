-- 构筑没有默认武器。每次战斗步进只按当前模因决定出手。
local B=require 'buildings'
local ring=require 'tower_ring'
local meme=require 'meme'
local combat=require 'combat_debug'
local depth=require 'depth'
local T={}
local charged=setmetatable({},{__mode='k'})
function T.chilled(u,t)
    local effect=charged[u]
    if effect and t<effect.expires then return effect.stats end
    charged[u]=nil
end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function distance2(x,y,p)
    return (p:get_x()-x)^2+(p:get_y()-y)^2
end
local function nearest(w,units)
    local best,r=nil,meme.radius(w,w.spec.radius)^2
    for _,u in ipairs(units) do
        if live(u) then
            local d=distance2(w.x,w.y,u:get_point())
            if d<r or (d==r and not best) then best,r=u,d end
        end
    end
    return best
end
local function deal(w,u,t,damage,record,shot)
    if not combat.vulnerable() then return 0 end
    local weak=(require('tide').get(u) or {}).exposed
    local hp=u:get_hp()
    w.unit:damage{target=u,type='物理',damage=damage,no_miss=true}
    local actual=hp-(live(u) and u:get_hp() or 0)
    if weak and weak>t then require('combat_fx').number(u:get_point(),actual,true,t) end
    if shot then depth.hit(u,t,actual,shot,w.unit) end
    if record and actual>0 then record(w,u,t,actual) end
    return actual
end
local function shoot(w,units,t,record,owner,e)
    local pending=w.shot
    if not pending then
        if t+.00001<(w.ready or 0) then return end
        local u=nearest(w,units)
        if not u then return end
        local interval=meme.interval(w,w.spec.interval)*((w.slowUntil or 0)>t and 1.6 or 1)
        w.ready=t+interval
        w.shot={target=u,started=t,due=t+math.min(.16,interval*.4)}
        return
    end
    local u=pending.target
    if not live(u) or distance2(w.x,w.y,u:get_point())>meme.radius(w,w.spec.radius)^2 then
        w.shot=nil
        return
    end
    if t+.00001<pending.due then
        if not e.hops then
            local progress=(t-pending.started)/(pending.due-pending.started)
            ring.fire(owner,w,u:get_point(),t,.32+.68*progress)
        end
        return
    end
    w.shot=nil
    w.lastShot=pending.started
    local impact=u:get_point()
    require('combat_sound').play('shot',impact,t)
    local spec=w.spec
    local arc=e.hops
    if arc then ring.arc(y3.point.create(w.x,w.y),impact,t)
    else ring.fire(owner,w,impact,t,1) end
    local targets={impact}
    local actual=deal(w,u,t,spec.damage*(w.form==2 and 2.2 or 1),record,e)
    local splash=0
    if actual>0 and arc then
        local chill=e.chill and {stats=e,expires=t+e.chill}
        if chill then charged[u]=chill end
        local seen={[u]=true}
        for i=1,arc do
            local target,r=nil,e.arcRadius^2
            for _,v in ipairs(units) do
                if not seen[v] and live(v) then
                    local d=distance2(impact:get_x(),impact:get_y(),v:get_point())
                    if d<=r then target,r=v,d end
                end
            end
            if not target then break end
            seen[target]=true
            if chill then charged[target]=chill end
            local p=target:get_point()
            ring.arc(impact,p,t)
            impact=p
            targets[#targets+1]=p
            splash=splash+deal(w,target,t,spec.damage*e.arcDamage,record,e.relay and e or nil)
            log.info('[Construct] ARC hop='..i)
        end
    elseif actual>0 and e.splashRadius then
        for _,v in ipairs(units) do
            if v~=u and live(v) and distance2(impact:get_x(),impact:get_y(),v:get_point())<=e.splashRadius^2 then
                splash=splash+deal(w,v,t,spec.damage*e.splashDamage,record)
            end
        end
    end
    meme.flash(w,arc and '链弧' or splash>0 and '溅射' or '连射')
    if actual>0 then depth.shot(w,targets,t,e) end
    log.info(('[Construct] FIRE id=%d actual=%g splash=%g'):format(w.id,actual,splash))
end
local function pulse(w,units,t,record,e)
    local total=0
    for _,u in ipairs(units) do
        if live(u) and distance2(w.x,w.y,u:get_point())<=e.pulseRadius^2 then
            total=total+deal(w,u,t,e.pulse,record)
        end
    end
    if total>0 then
        w.nextPulse=t+e.pulseEvery
        meme.flash(w,'感能脉冲')
        log.info(('[Construct] PULSE id=%d actual=%g'):format(w.id,total))
    end
end
function T.tick(parts,units,time,fight,record,owner,selected,preview,reason)
    for _,w in ipairs(parts) do
        local e=fight and live(w.unit) and meme.enabled(w)
        if e and e.shoot then shoot(w,units,time,record,owner,e) else w.shot=nil end
        if e and e.pulse and time>=(w.nextPulse or 0) then
            pulse(w,units,time,record,e)
        end
    end
    local radius
    if selected and B.rules.showRange then
        local e=meme.enabled(selected)
        if e then radius=e.gatherRadius or e.healRadius or e.shoot and meme.radius(selected,selected.spec.radius) or e.pulseRadius end
    end
    if preview then ring.draw(owner,time,preview,B.rules.showRange and preview.spec.radius,reason,true)
    else ring.draw(owner,time,radius and selected,radius) end
end
function T.depart(u) charged[u]=nil end
function T.reset() charged=setmetatable({},{__mode='k'});ring.reset() end
return T
