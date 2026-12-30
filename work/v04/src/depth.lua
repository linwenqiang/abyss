-- 战斗时钟由 wall.defend 推进。状态附着于本局载体，死亡爆囊仅保存落点。
local meme=require 'meme'
local tide=require 'tide'
local fx=require 'tower_ring'
local combat=require 'combat_debug'
local vfx=require 'combat_fx'
local D={}
local blasts={}
local function live(u) return u and u:is_exist() and u:is_alive() end
local function xy(u)
    local p=u:get_point()
    return p:get_x(),p:get_y()
end
local function near(x,y,w,r) return (x-w.x)^2+(y-w.y)^2<=r*r end
local function emit(name,subject,t,duration,state)
    if D.onSignal then D.onSignal(name,subject,t,t+duration,state) end
    log.info(('[Depth] %s t=%.2f duration=%g'):format(name,t,duration))
end
D.signal=emit
local pushes={}
function D.moving(u) return pushes[u]~=nil end
function D.removeMover(u)
    local m=pushes[u]
    if not m then return end
    pushes[u]=nil
    local k=tide.get(u)
    if k then k.pushed=nil end
    m:remove()
end
function D.reset()
    blasts={}
    for u in pairs(pushes) do D.removeMover(u) end
end
function D.pending() return #blasts>0 end
function D.warnings(t,pop)
    for _,b in ipairs(blasts) do
        if b.hostile and b.due>t then
            pop(y3.point.create(b.x,b.y),('爆囊 %.1f 秒'):format(b.due-t),168,0,false,true,b)
        end
    end
end
function D.release(u,k)
    if k.cast or k.stunned then
        if u:is_exist() then u:remove_state('禁止移动') end
        k.cast,k.stunned=nil,nil
    end
end
local function lock(u,k)
    tide.releaseFacing(u)
    if not k.cast and not k.stunned then u:add_state('禁止移动') end
    u:stop()
end
local function stun(u,k,t,duration,expose)
    require('attack_clock').cancel(u)
    lock(u,k)
    if k.id=='eel' and k.cast then vfx.snap(u,t) end
    if k.windup and k.windup.rateNow then u:set_animation_speed(1) end
    k.windup=nil
    k.stunned,k.cast=t+duration,nil
    if expose then
        k.exposed,tide.visualDirty=k.stunned,true
        vfx.expose(u,t)
        emit('expose',u,t,duration,k)
    end
end
function D.factor(u,p,t)
    local k=tide.get(u)
    if not k then return 1 end
    if (k.exposed or 0)>t then return 2 end
    if k.id=='ram' and p then
        local yaw=u:get_point():get_angle_with(p)
        if math.abs((yaw-u:get_facing()+180)%360-180)<=65 then return .5 end
    end
    return 1
end
local function wound(u,amount,source,t)
    if not live(u) or not combat.vulnerable() then return end
    local factor=D.factor(u,nil,t)
    local hp=u:get_hp()-amount*factor
    if factor==2 then vfx.number(u:get_point(),math.min(u:get_hp(),amount*factor),true,t) end
    if hp>0 then tide.hurt(u,t) end
    if hp<=0 and u.kill_by then u:kill_by(live(source) and source or u) else u:set_hp(math.max(0,hp)) end
end
function D.push(u,dx,dy,length,done)
    local x,y=xy(u)
    local d=math.max(1,math.sqrt(dx*dx+dy*dy))
    if dx==0 and dy==0 then return end
    local pad=(tide.get(u) or {}).radius or 65
    for step=length,20,-20 do
        local p=y3.point.create(x+dx*step/d,y+dy*step/d)
        if require('wall').enemySpace(u:get_point(),p,pad) then
            local k=tide.get(u)
            D.removeMover(u)
            require('attack_clock').cancel(u)
            if u.stop then u:stop() end
            local function release(m)
                if pushes[u]~=m then return end
                pushes[u]=nil
                if k then k.pushed=nil end
                if done and u:is_exist() then done() end
            end
            local m=u:mover_line{angle=u:get_point():get_angle_with(p),speed=1050,distance=step,
                terrain_block=true,face_angle=false,on_remove=release,on_finish=release,on_break=release}
            pushes[u]=m
            if k then k.pushed=m end
            return m
        end
    end
end
function D.parry(u,w,t)
    local k=tide.get(u)
    if not k or not live(u) then return end
    local fin=k.id=='fin'
    if fin then
        local x,y=xy(u)
        D.push(u,x-w.x,y-w.y,180)
    end
    stun(u,k,t,fin and 1.5 or 3,not fin)
    emit('parry',u,t,fin and 1.5 or 3,w)
    meme.flash(w,fin and '弹退' or '卡停 · 掀甲')
end
function D.hit(u,t,amount,e,source)
    local k=tide.get(u)
    if not k or not live(u) or amount<=0 then return end
    local b=k.encounter
    if b and b.area and b.energy then
        b.energy=math.max(0,b.energy-amount-(e.cutCast and (e.cutPower or 42) or 0))
        if b.energy==0 then
            require('boss_skills').cancel(b)
            require('combat_sound').play('cut',nil,t)
            b.next,b.index=t+3.5,1
            stun(u,k,t,2.5,true)
        end
    elseif k.cast and (e.cutCast or e.relay or k.id=='bell' and e.rangeBonus) then
        if e.cutCast then require('combat_sound').play('cut',nil,t) end
        stun(u,k,t,1,false)
        k.nextCast=t+4
        if k.id=='bell' then wound(u,38,source,t) end
        meme.flash(k,'断拍')
    end
end
local function schedule(x,y,t,r,damage,hostile,source)
    local b={x=x,y=y,due=t+1.2,r=r,damage=damage,hostile=hostile,source=source}
    if hostile then require('combat_sound').play('fuse',nil,t) end
    blasts[#blasts+1]=b
    emit('fuse',source,t,1.2,b)
end
function D.fuse(u,t)
    local x,y=xy(u)
    schedule(x,y,t,420,86,true,u)
end
function D.shot(w,targets,t,e)
    if not e.seed and not e.split then return end
    if e.seed then
        w.volley=((w.volley or 0)+1)%3
        if w.volley~=0 then return end
    end
    local count=e.split and math.min(3,#targets) or 1
    for i=1,count do
        local p=targets[i]
        schedule(p:get_x(),p:get_y(),t,e.blast or 205,(e.seed and 54 or 18)/count,false,w.unit)
    end
    meme.flash(w,'挂囊 ×'..count)
end
local function burst(x,y,r,amount,hostile,source,units,t)
    for _,u in ipairs(units) do
        if live(u) then
            local a,b=xy(u)
            local dx,dy=a-x,b-y
            if dx*dx+dy*dy<=r*r then
                local k=tide.get(u)
                if hostile and k and k.boss then
                    k.armor=math.max(0,k.armor-3)
                    u:set_attr('物理防御',k.armor)
                    meme.flash(k,'爆裂 · 削甲')
                end
                local before=u:get_hp()
                wound(u,amount,source,t)
                local origin=tide.get(source)
                local report
                if hostile and origin and origin.home and k and k.home then
                    local after=live(u) and u:get_hp() or 0
                    report=function()
                        local q=u:get_point()
                        log.info(('CHAIN group=%d target=%d kind=%s hp=%.1f->%.1f push=%.1f'):format(
                            origin.home.index,k.home.index,k.id,before,after,((a-q:get_x())^2+(b-q:get_y())^2)^.5))
                    end
                end
                -- 回调在运动结束时量实际距离。未起动时同步记录零位移。
                local moving=hostile and live(u) and not (k and k.boss) and D.push(u,dx,dy,200,report)
                if report and not moving then report() end
            end
        end
    end
end
function D.direct(w,u,t,units,heavy)
    local e=meme.effects(w)
    local k=tide.get(u)
    if not k then return end
    if e.spikes then
        w.impacts=((w.impacts or 0)+1)%3
        if w.impacts==0 then
            fx.field(w.x,w.y,325)
            burst(w.x,w.y,325,48,false,w.unit,units,t)
            meme.flash(w,'爆刺破围')
        end
    end
    if e.riposte and heavy and w.hp>0 then
        k.delayed=true
        w.hp=math.min(w.maxHp,w.hp+20)
        meme.flash(w,'断拍 · 自修')
    end
    if k.id=='fin' and e.reflect then D.parry(u,w,t) end
end
function D.store(w,e)
    if e.reserve and not w.rescue then
        w.fullTicks=w.hp>=w.maxHp and (w.fullTicks or 0)+1 or 0
        if w.fullTicks>=3 then
            w.fullTicks,w.rescue=0,true
            meme.flash(w,'救急囊就绪')
        end
    end
end
function D.save(w)
    if w.rescue and w.hp<=w.maxHp*.3 then
        w.rescue=nil
        w.hp=math.min(w.maxHp,w.hp+math.ceil(w.maxHp*.45))
        meme.flash(w,'救急囊 · 修复')
    end
end
function D.guard(parts,p,u,t)
    for _,w in ipairs(parts) do
        local e=meme.enabled(w)
        if e and e.protect and near(p:get_x(),p:get_y(),w,e.gatherRadius) then
            fx.arc(y3.point.create(w.x,w.y),p,t)
            meme.flash(w,'护林 · 截断')
            wound(u,12,w.unit,t)
            return true
        end
    end
end
local function active(w,t)
    local e=meme.enabled(w)
    return e and (e.shoot and t-(w.lastShot or -10)<1.6 or e.gatherRadius and w.harvesting)
end
D.active=active
local function engage(u,k,t,parts,strike,units)
    if k.planted or k.pushed then return end
    local x,y=xy(u)
    local c=k.cast
    if c then
        local w=c.target
        if not meme.enabled(w) or k.id=='eel' and (not active(w,t) or not near(x,y,w,340)) then
            if k.id=='eel' then vfx.snap(u,t) end
            D.release(u,k);return
        end
        if not combat.canAttack() then D.release(u,k);return end
        if k.id=='eel' then
            w.slowUntil=t+.3
            if t>=c.beam then
                local dx,dy=w.x-x,w.y-y
                local d=math.sqrt(dx*dx+dy*dy)
                -- Start beyond the raised jaw. Never draw backwards through a close target.
                local offset=math.min(112,d-12)
                if offset>80 then
                    fx.arc(u:get_point(),y3.point.create(w.x,w.y),t,true,c.started)
                end
                c.beam=t+.12
            end
        end
        if t+1e-6<c.due then return end
        if k.id=='eel' then
            u:set_hp(math.min(u:get_attr('最大生命'),u:get_hp()+10))
            meme.flash(w,'吸能 · 减速')
            c.due=t+1
            strike(w,u,6,false)
            return
        end
        if k.id=='bell' then
            tide.attack(u,t,.5)
            -- 液束在结算时取实际落点。
            strike(w,u,k.power,false)
            c.left,c.due=c.left-1,t+.5
            if c.left>0 then return end
        else
            local e=meme.effects(w)
            D.release(u,k)
            D.push(u,w.x-x,w.y-y,270)
            if e.reflect then
                D.direct(w,u,t,units,true)
                D.parry(u,w,t)
            else strike(w,u,meme.count(w)==0 and w.hp or 64,true) end
        end
        if k.cast then D.release(u,k) end
        k.nextCast=t+5
        return
    end
    if t<(k.nextCast or 0) then return end
    local r=k.id=='ram' and 335 or k.id=='bell' and 580 or k.id=='eel' and 250
    if not r then return end
    local best
    for _,w in ipairs(parts) do
        local d=math.sqrt((w.x-x)^2+(w.y-y)^2)
        if d<=r and meme.enabled(w) and (k.id~='eel' or active(w,t)) then best,r=w,d end
    end
    if not best then return end
    lock(u,k)
    u:set_facing(u:get_point():get_angle_with(y3.point.create(best.x,best.y)),0)
    local delay=k.id=='ram' and 1.5 or 1
    k.cast={target=best,due=t+delay,left=3,beam=t}
    if k.id=='eel' and k.skillClip then
        k.cast.started=t
        k.pose=k.skillClip
        u:play_animation(k.skillClip,1,0,-1,true,false,.12,true)
    end
    if k.id=='bell' then
        fx.field(best.x,best.y,420,true)
        for _,w in ipairs(parts) do
            if near(best.x,best.y,w,420) then w.slowUntil=t+3;meme.flash(w,'脉波减速') end
        end
    elseif k.id=='ram' then tide.attack(u,t,1.5,1.5) end
    vfx.charge(u,t,k.id)
    emit('charge',u,t,delay,k.cast)
end
function D.tick(t,parts,units,strike,ready,hero)
    for i=#blasts,1,-1 do
        local b=blasts[i]
        if t+1e-6>=b.due then
            table.remove(blasts,i)
            vfx.blast(b,t)
            if b.hostile then
                if live(hero) and not combat.hero.god then
                    local x,y=xy(hero)
                    if (x-b.x)^2+(y-b.y)^2<=b.r^2 then
                        local hp=hero:get_hp()-meme.reduce(42)
                        if hp<=0 then hero:kill_by(hero) else hero:set_hp(hp) end
                        vfx.number(hero:get_point(),meme.reduce(42),false,t)
                    end
                end
                for _,w in ipairs(parts) do
                    if meme.enabled(w) and near(b.x,b.y,w,b.r) then strike(w,b.source,62,false,true) end
                end
            end
            burst(b.x,b.y,b.r,b.damage,b.hostile,b.source,units,t)
        else
            fx.field(b.x,b.y,b.r,b.hostile and 'blast')
            fx.field(b.x,b.y,b.r*(b.due-t)/1.2,b.hostile and 'fuse')
        end
    end
    for _,u in ipairs(units) do
        local k=tide.get(u)
        if k and live(u) then
            if k.stunned and t>=k.stunned then D.release(u,k) end
            if not k.stunned and ready(u,t) and (k.cast or combat.canAttack()) then engage(u,k,t,parts,strike,units) end
        end
    end
end
function D.label(k,t)
    if k.boss and (k.exposed or 0)>t then return ('破绽 ×2 %.1f'):format(k.exposed-t) end
    if k.stunned then return ('%s %.1f'):format((k.exposed or 0)>t and '掀甲 ×2' or '失衡',math.max(0,k.stunned-t)) end
    if k.cast then
        if k.id=='eel' then return '汲光' end
        return ('%s %.1f'):format(k.id=='ram' and '蓄撞' or '扎根 ×'..k.cast.left,math.max(0,k.cast.due-t))
    end
end
return D
