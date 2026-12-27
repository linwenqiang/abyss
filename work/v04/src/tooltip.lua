local meme=require 'meme'
local geometry=require 'battle_layout'
local T={width=454,height=206}
local details={
    Z={'耐久翻倍，受击反伤 24','承伤减半，受击反伤 24','生命 +40%，近战反伤 8','配生机，前排可持续自修'},
    X={'自动射击，攻击间隔减半','移速 +180，近身反击，工作加速','移速 +50%，攻速翻倍','配链弧高频弹射，配感能远程溅射'},
    C={'减速场与范围脉冲，强化射程','近身震荡，降低移速与攻速','520 cm 内降低人物移速 35%','配生机修复达 620 cm，配采集达 680 cm'},
    G={'520 cm 内每 1.5 秒采 1 木','手采速度与单次产量翻倍','追击采集构筑，吞噬附近活木','配链弧同时采两处，配感能扩大范围'},
    E={'每秒为自身与 450 cm 内友方恢复 8','每秒自愈 6，手动维修速度翻倍','每秒自愈 3，建议集中火力','配感能将修复半径扩大至 620 cm'},
    F={'命中后每跳 350 cm，最多再击 2 敌','普攻或受击时向附近敌人溅射 10','攻击波及 320 cm 内邻近构筑，伤害 6','配疾锋高频，配感能远射减速，配采集双采'},
}
local actions={
    [1]={'Q  ·  基础构筑','选中人物后放置，消耗 1 木，工时 2 秒。','空载可阻挡，装入模因赋予能力。'},
    [3]={'R  ·  维修','选中受损构筑后按 R，确认消耗后靠近维修。','人物装入生机可加快维修。'},
    [4]={'D  ·  拆除','选中构筑后按 D，确认返木后拆除。','已装模因自动回包。'},
}
function T.read(x,y,width,carrier,quote,busy,arming)
    if not x or not y then return end
    local _,slot,group,i=geometry.hit(x,y,width)
    local k,status
    if slot then
        if not carrier then return {'模因槽','请先选中人物、基础构筑或敌人'} end
        if not meme.slots(carrier)[slot].open then
            if carrier.enemy then return {'未解锁槽位','敌方只读'} end
            local wall=require 'wall'
            local price,wood=wall.unlimited() and 0 or meme.price[slot],wall.wood()
            local nextSlot=meme.capacityOf(carrier)+1
            local ready=nextSlot==slot
            return {ready and ('点击解锁第 %d 槽'):format(slot) or ('第 %d 槽 · 请先解锁第 %d 槽'):format(slot,nextSlot),
                ('消耗 %d 建材（当前建材 %d）'):format(price,wood),
                wood<price and ('还差 %d 建材'):format(price-wood) or '5、6、7、8、9、0 选槽 · 同类效果不叠加',
                affordable=ready and wood>=price}
        end
        k=meme.slots(carrier)[slot].item
        if not k then
            return {'空模因槽',carrier.enemy and '敌方只读 · 此槽未携带模因' or '5、6、7、8、9、0 选槽 · 点背包再点槽装入'}
        end
        status=carrier.enemy and '敌方生效中 · 只读 · 击杀该敌人精准掠夺'
            or arming and ('当前生效 · 点击尝试换入'..arming..' · Esc 取消选择')
            or (carrier==meme.hero and '人物' or '构筑')..'第 '..slot..' 槽生效中 · 点击拔出或选槽按 V'
    elseif group==2 then
        k=meme.keys[i]
        status=carrier and carrier.enemy and '敌方只读 · 选回人物或构筑后可装入' or '5～0 选槽后按 '..k..' 装入，也可点击背包再点目标'
    elseif group==1 then
        if i==4 and (busy or quote) then return {'取消操作','点击或按右键取消当前操作'} end
        if i==3 and quote then return {'确认操作','点击确认本次维修或拆除'} end
        if not busy or i==1 then return actions[i] end
    end
    if not k then return end
    local d=details[k]
    return {meme.name(k)..'   [ '..k..' ]     背包 × '..meme.bag[k],
        '【装在基础构筑】'..d[1],'【装在人物】'..d[2],'【敌方携带】'..d[3],'【双槽联动】'..d[4],status}
end
function T.anchor(x,width,height,h)
    return math.max(10,math.min(x-T.width/2,width-T.width-10)),math.min(313,height-h-10)
end
return T
