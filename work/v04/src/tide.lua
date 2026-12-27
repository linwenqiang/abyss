-- 520020 仅提供战斗属性。原生模型、24 fps 命中帧和世界空间拾取体。
local T={}
local meme=require 'meme'
local kinds={
    fin={name='逐热镰鳍',model=134255819,size=.445,peak=11,top=75,rx=80,ry=106,hp=68,power=11,speed=345,armor=0,color={255,163,66}},
    ram={name='伏棘吞垒兽',model=134249948,size=.500,peak=15,top=165,rx=96,ry=120,hp=210,power=19,speed=165,armor=8,color={175,235,88},siege=2},
    bell={name='悬潮鸣囊',model=134266583,size=.565,peak=18,top=250,rx=82,ry=112,hp=105,power=13,speed=210,armor=1,color={70,224,255},reach=500},
    boss={name='渊潮巨饕',model=134270756,size=1.010,peak=25,top=345,rx=225,ry=250,hp=780,power=28,speed=155,armor=5,color={255,52,89},siege=1.5},
}
local waves={{'fin','fin','ram'},{'ram','fin','bell','fin'},{'ram','fin','bell','fin','ram','bell'}, {'boss'}}
local affixes={{'G','X'},{'Z','E'},{'F',[3]='C'},{'ZC'}}
local function variant(base,keys)
    local k={enemy=true,boss=base==kinds.boss,fin=base==kinds.fin,ram=base==kinds.ram}
    for key,value in pairs(base) do k[key]=value end
    for i=1,#keys do meme.slots(k)[i].item=keys:sub(i,i) end
    if meme.has(k,'Z') then k.hp=math.floor(k.hp*14/10) end
    if meme.has(k,'X') then k.speed=k.speed*1.5 end
    return k
end
function T.manual()
    local k=variant(kinds.fin,'')
    k.hp,k.power,k.speed,k.armor=162,18,nil,nil
    return k
end
function T.elite(key)
    return variant(kinds[({Z='ram',X='fin',C='bell',G='fin',E='fin',F='ram'})[key]],key)
end
function T.pick(wave,i)
    local row=waves[wave] or waves[3]
    return variant(kinds[row[i] or 'fin'],(affixes[wave] or affixes[3])[i] or '')
end
function T.count(i) return waves[i] and #waves[i] or 3 end
local types=setmetatable({},{__mode='k'})
function T.get(u) return types[u] end
function T.attach(u,k,t)
    if not k.enemy then k=variant(k,'') end
    types[u]=k
    if meme.has(k,'X') then u:set_attr('攻击速度',u:get_attr('攻击速度','基础')*2) end
    u:replace_model(k.model)
    u:set_scale(k.size)
    u:set_blood_bar_type('无')
    if u.set_name then u:set_name(k.name) end
    if k.speed then u:set_attr('移动速度',k.speed) end
    if k.armor then u:set_attr('物理防御',k.armor) end
    if k.reach then u:set_attr('攻击范围',k.reach) end
    if k.boss then T.boss={unit=u,next=t+4} end
end
-- 原生避让会在两次 Lua 更新之间重新转向。只在固定攻击位持有状态，移交移动和蓄力前释放。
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
    if k and k.fixedYaw and math.abs((u:get_facing()-yaw+180)%360-180)<.1 then return end
    T.releaseFacing(u)
    if k then u:add_state('禁止移动');u:stop() end
    u:set_facing(yaw,0)
    if k then u:add_state('禁止转向');k.fixedYaw=yaw end
end
function T.motion(u,t)
    local k=types[u]
    if not k or t<(k.untilTime or 0) then return end
    local pose=u:is_moving() and 'walk' or 'idle1'
    if pose~=k.pose then
        k.pose=pose
        u:play_animation(pose,1,0,-1,true,false,.08)
    end
end
function T.attack(u,t,interval)
    local k=types[u]
    if not k then
        u:play_animation('attack1_x',1,0,-1,false,true,.06,true)
        return 0
    end
    local rate=math.max(1,(k.peak/24+.28)/interval,k.peak/24/math.max(.01,interval-.07))
    local delay=k.peak/24/rate
    k.pose,k.untilTime=nil,t+delay+.22/rate
    u:play_animation('attack1_x',rate,0,-1,false,true,.06,true)
    return delay
end
function T.inside(area,x,y)
    local dx,dy=x-area.x,y-area.y
    local depth=dx*area.fx+dy*area.fy
    return depth>=0 and depth<=area.length and math.abs(dx*area.fy-dy*area.fx)<=area.half
end
function T.tick(t,target,summon,smash)
    local b=T.boss
    if not b then return end
    local u=b.unit
    if not u:is_exist() or not u:is_alive() then return end
    if not b.called and u:get_hp()*2<=u:get_attr('最大生命') then
        b.called,b.rally=true,t+2.5
        summon(4,kinds.fin)
    end
    if b.area then
        -- 原生避让会重写朝向。预警落地后锁住方向，不跟踪玩家或改写位置。
        if math.abs((u:get_facing()-b.yaw+180)%360-180)>.5 then u:set_facing(b.yaw,0) end
        if not b.winding and t>=b.due-25/24 then
            b.winding=true
            T.attack(u,t,2)
        end
        if t>=b.due then
            u:remove_state('禁止转向')
            u:remove_state('禁止移动')
            smash(u,b.area)
            b.area,b.next=nil,t+5
        end
    elseif t>=b.next and target then
        local p=u:get_point()
        local x,y=p:get_x(),p:get_y()
        local a=math.atan(target.y-y,target.x-x)
        T.releaseFacing(u)
        b.area={length=520,half=205,x=x,y=y,fx=math.cos(a),fy=math.sin(a)}
        b.due,b.winding=t+2,false
        -- Y3 状态按次数叠加，与 F8 冻结各自成对释放。
        u:add_state('禁止移动')
        u:stop()
        b.yaw=p:get_angle_with(y3.point.create(target.x,target.y))
        u:set_facing(b.yaw,0)
        u:add_state('禁止转向')
    end
end
function T.charging(u) return T.boss and T.boss.unit==u and T.boss.area end
function T.status(t)
    local b=T.boss
    if not b or not b.unit:is_exist() or not b.unit:is_alive() then return end
    local hp,max=math.ceil(b.unit:get_hp()),math.ceil(b.unit:get_attr('最大生命'))
    local msg=b.area and ('破阵蓄力 %.1f 秒 · 避开红区'):format(math.max(0,b.due-t))
        or b.rally and t<b.rally and '半血招群 · 镰鳍来袭' or '第一关首领'
    return ('渊潮巨饕    %d / %d    %s'):format(hp,max,msg),hp/max
end
return T
