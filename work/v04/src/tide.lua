-- model 可替换为已注册模型，原型与战斗规则互相独立。
local T={}
local meme=require 'meme'
local kinds={
    fin={name='逐热镰鳍',model=0,size=.38,hp=68,power=11,speed=345,armor=0,color={255,163,66}},
    ram={name='伏棘吞垒兽',model=0,size=.76,hp=210,power=19,speed=165,armor=8,color={175,235,88},siege=2},
    bell={name='悬潮鸣囊',model=0,size=.55,hp=105,power=13,speed=210,armor=1,color={70,224,255},reach=505},
    boss={name='渊潮巨饕',model=0,size=1.24,hp=780,power=28,speed=155,armor=5,color={255,52,89},siege=1.5},
}
local waves={{'fin','fin','ram'},{'ram','fin','bell','fin'},{'ram','fin','bell','fin','ram','bell'}, {'boss'}}
local affixes={{'G','X'},{'Z','E'},{'F',[3]='C'},{'ZC'}}
local function variant(base,keys)
    local k={enemy=true,boss=base==kinds.boss}
    for key,value in pairs(base) do k[key]=value end
    for i=1,#keys do meme.slots(k)[i].item=keys:sub(i,i) end
    if meme.has(k,'Z') then k.hp=math.floor(k.hp*14/10) end
    if meme.has(k,'X') then k.speed=k.speed*1.5 end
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
    if k.model~=0 then u:replace_model(k.model) end
    if meme.count(k)>0 then u:set_blood_bar_type('无')
    elseif u.set_name then u:set_name(k.name);u:set_name_show_type('单位名') end
    u:set_attr('移动速度',k.speed)
    u:set_attr('物理防御',k.armor)
    if k.reach then u:set_attr('攻击范围',k.reach) end
    if k.boss then T.boss={unit=u,next=t+4} end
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
        if t>=b.due then
            smash(u,b.area)
            b.area,b.next=nil,t+5
        end
    elseif t>=b.next and target then
        local p=u:get_point()
        local x,y=p:get_x(),p:get_y()
        local a=math.atan(target.y-y,target.x-x)
        b.area={length=520,half=205,x=x,y=y,fx=math.cos(a),fy=math.sin(a)}
        b.due=t+2
        u:stop()
        u:set_facing(math.deg(a)%360,0)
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
