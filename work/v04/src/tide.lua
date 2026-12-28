-- 独立变体只持有本体的战斗状态，静态动作、天性和阶段定义不写回。
local book=require 'bestiary'
local skills=require 'boss_skills'
local fx=require 'combat_fx'
local meme=require 'meme'
local types=setmetatable({},{__mode='k'})
local corpses={}
local T={inside=skills.inside,bosses={}}
function T.create(id,keys)
    local base=assert(book.kinds[id],id)
    local k={enemy=true}
    for key,value in pairs(base) do k[key]=value end
    for i=1,#(keys or '') do
        local slot=meme.slots(k)[i]
        slot.item,slot.open=keys:sub(i,i),true
    end
    local e=meme.effects(k)
    k.hp=math.floor(k.hp*(e.health or 1)+.00001)
    k.speed=k.speed*(e.moveRate or 1)
    k.attackSpeed=k.attackSpeed*(e.attackRate or 1)
    return k
end
function T.manual()
    local k=T.create(book.default)
    for key,value in pairs(book.manual) do k[key]=value end
    return k
end
function T.elite(key)
    return T.create(meme.catalog[key].elite or book.default,key)
end
function T.pick(wave,i)
    local row=book.waves[wave] or book.waves[3]
    return T.create(row[i] or book.default,(book.affixes[wave] or book.affixes[3])[i])
end
function T.count(i) return book.waves[i] and #book.waves[i] or 3 end
function T.get(u) return types[u] end
function T.attach(u,k,t)
    if types[u] then T.depart(u) end
    types[u]=k
    u:replace_model(k.model)
    u:set_scale(k.size)
    u:set_blood_bar_type('无')
    if u.set_name then u:set_name(k.name) end
    u:set_attr('移动速度',k.speed)
    u:set_attr('物理防御',k.armor)
    u:set_attr('攻击范围',k.ranged and k.reach or k.heroReach)
    u:set_attr('攻击速度',k.attackSpeed)
    u:set_attr('攻击间隔',k.interval)
    if k.boss then
        k.encounter=skills.new(u,k,t)
        T.bosses[#T.bosses+1]=k.encounter
        T.boss=T.boss or k.encounter
    end
end
function T.releaseFacing(u)
    local k=types[u]
    if k and k.fixedYaw then
        if u:is_exist() then u:remove_state('禁止转向');u:remove_state('禁止移动') end
        k.fixedYaw=nil
    end
end
function T.face(u,w)
    local k=types[u]
    local yaw=u:get_point():get_angle_with(y3.point.create(w.x,w.y))
    if k and k.fixedYaw and math.abs((u:get_facing()-yaw+180)%360-180)<.0001 then return end
    T.releaseFacing(u)
    if k then u:add_state('禁止移动');u:stop() end
    u:set_facing(yaw,0)
    if k then u:add_state('禁止转向');k.fixedYaw=yaw end
end
function T.plant(u,target)
    local k=types[u]
    if k and not k.planted then
        u:add_state('禁止移动')
        k.planted,k.plantedTarget=k.untilTime,target
    end
end
local function release(u,k)
    if k and k.planted then
        if u:is_exist() then u:remove_state('禁止移动') end
        k.planted,k.plantedTarget=nil,nil
    end
end
function T.motion(u,t)
    local k=types[u]
    if not k or k.dying then return end
    if k.planted and t>=k.planted then release(u,k) end
    if k.exposed and t>=k.exposed then
        k.exposed,T.visualDirty=nil,true
    end
    if k.hurtUntil and t>=k.hurtUntil then k.hurtUntil,T.visualDirty=nil,true end
    if t<(k.untilTime or 0) then return end
    local pose=u:is_moving() and k.clips.walk or k.clips.idle
    if pose~=k.pose then
        k.pose=pose
        local idle=pose==k.clips.idle
        u:play_animation(pose,idle and k.idleRate or 1,idle and k.idlePhase or 0,-1,true,false,.08)
    end
end
function T.attack(u,t,interval,peakAfter)
    local k=types[u]
    if not k then
        u:play_animation(book.kinds[book.default].clips.attack,1,0,-1,false,true,.06,true)
        return 0
    end
    local peak=k.peak/k.fps
    local rate=peakAfter and peak/peakAfter or math.max(1,(peak+.28)/interval,peak/math.max(.01,interval-.07))
    local delay=peak/rate
    k.pose,k.untilTime=nil,t+delay+.22/rate
    k.windup={start=t,due=t+delay,rate=rate}
    u:play_animation(k.clips.attack,k.id=='ram' and rate*.69 or rate,0,-1,false,true,.06,true)
    return delay
end
function T.hurt(u,t,source)
    local k=types[u]
    if k and not k.dying then
        k.hurtUntil,T.visualDirty=t+.16,true
        fx.hurt(u,t,source)
    end
end
function T.charging(u)
    local k=types[u]
    return k and (k.cast or k.stunned or k.encounter and k.encounter.area)
end
function T.depart(u)
    local k=types[u]
    T.releaseFacing(u)
    release(u,k)
    if k then require('depth').release(u,k) end
    if k and k.encounter then
        skills.cancel(k.encounter)
        for i,b in ipairs(T.bosses) do
            if b==k.encounter then table.remove(T.bosses,i);break end
        end
        k.encounter=nil
        T.boss=T.bosses[1]
    end
end
function T.die(u,t)
    local k=types[u]
    if not k or k.dying then return end
    T.depart(u)
    k.dying=true
    if k.id=='sac' then require('depth').fuse(u,t) end
    if u:is_exist() then
        fx.death(u,t,k)
        if u.set_outline_visible then u:set_outline_visible(false) end
        u:set_scale(k.size)
        if u.set_height then u:set_height(0,0) end
        u:play_animation(k.clips.death,1,0,-1,false,true,.05,true)
        corpses[u]=t+k.deathSeconds
    end
end
function T.reap(t)
    for u,expires in pairs(corpses) do
        if t>=expires then
            if u:is_exist() and not u:is_alive() then u:remove() end
            corpses[u]=nil
        end
    end
end
function T.pendingDeaths()
    local n=0
    for _ in pairs(corpses) do n=n+1 end
    return n
end
function T.reset()
    fx.reset()
    require('depth').reset()
    for _,b in ipairs(T.bosses) do skills.cancel(b) end
    T.boss,T.bosses,T.visualDirty=nil,{},nil
    T.reap(math.huge)
    types=setmetatable({},{__mode='k'})
end
function T.tick(t,aim,summon,smash)
    for i=#T.bosses,1,-1 do
        local b=T.bosses[i]
        skills.tick(b,t,aim(b.unit,skills.skill(b).trigger),summon,smash,T)
    end
end
function T.status(t)
    if T.boss then return skills.status(T.boss,t) end
end
return T
