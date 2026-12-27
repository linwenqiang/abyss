-- 槽是唯一物品账本，socket 仅供旧存量对象与第一槽读回。
local M={capacity=6,open=2}
function M.slots(w)
    if not w.slots then
        w.slots={}
        for i=1,M.capacity do w.slots[i]={open=i<=M.open} end
        w.slots[1].item=w.socket
    end
    return w.slots
end
M.price={[3]=6,[4]=12,[5]=20,[6]=30}
function M.capacityOf(w)
    for i,s in ipairs(M.slots(w)) do if not s.open then return i-1 end end
    return M.capacity
end
function M.has(w,key)
    for _,slot in ipairs(M.slots(w)) do
        if slot.item==key then return true end
    end
    return false
end
function M.count(w)
    local n=0
    for _,slot in ipairs(M.slots(w)) do if slot.item then n=n+1 end end
    return n
end
M.pulseRadius=520
function M.active(w,key)
    return w.hp>0 and not (w.job and w.job.action=='拆除') and M.has(w,key)
end
function M.radius(w,base) return base+(M.has(w,'C') and 240 or 0) end
M.keys={'Z','X','C','G','E','F'}
M.badges={E='icon_wrench_green',F='icon_element_cyan',Z='meme_thorn_amber',X='meme_swift_cyan',C='wheel_vortex_core',G='icon_essence_purple'}
local names={E='生机',F='链弧',Z='棘甲',X='疾锋',C='感能',G='采集'}
function M.reset()
    M.reward=nil
    M.bag,M.hero={Z=0,X=1,C=0,G=1,E=0,F=0},{}
end
M.reset()
function M.name(k) return names[k] or '空' end
function M.status()
    return ('棘甲 x%d · 疾锋 x%d · 感能 x%d · 采集 x%d · 生机 x%d · 链弧 x%d'):format(M.bag.Z,M.bag.X,M.bag.C,M.bag.G,M.bag.E,M.bag.F)
end
function M.grant(k) M.bag[k]=M.bag[k]+1 end
function M.role(w)
    local parts={}
    for _,s in ipairs(M.slots(w)) do
        if s.item then parts[#parts+1]=names[s.item] end
    end
    if #parts==0 then return '空载' end
    if #parts==1 and parts[1]=='采集' then return '自动采集' end
    return table.concat(parts,'+')
end
function M.autoRadius(w) return M.has(w,'C') and 680 or 520 end
function M.drop(enemy)
    if not enemy or enemy.looted or M.count(enemy)==0 then return end
    enemy.looted=true
    local items={}
    for _,slot in ipairs(M.slots(enemy)) do
        if slot.item then
            M.grant(slot.item)
            items[#items+1]=names[slot.item]..' +1'
        end
    end
    local now=y3.game.current_game_run_time()
    local gained=table.concat(items,' · ')
    local simultaneous=M.reward and now+2==M.untilTime
    M.reward=(simultaneous and M.reward..' · ' or '掠夺 · ')..gained
    M.untilTime=now+2
    log.info('[Loot] 掠夺 · '..gained..' | '..M.status())
end
function M.rate(repair)
    return (M.has(M.hero,'X') and 2 or 1)*(repair and M.has(M.hero,'E') and 2 or 1)
end
function M.healRadius(w) return M.has(w,'C') and 620 or 450 end
-- 改基础移速、装卸疾锋时先撤销旧差额，再从新速度计算减速。
function M.drain(hero,enabled)
    if enabled==(M.hero.drain~=nil) then return end
    local speed=hero:get_attr('移动速度','基础')
    local delta=enabled and -speed*.35 or M.hero.drain
    hero:set_attr('移动速度',speed+delta)
    M.hero.drain=enabled and -delta or nil
    return speed+delta
end
function M.reduce(damage) return M.has(M.hero,'Z') and damage*.5 or damage end
function M.interval(w,base) return M.has(w,'X') and base*.5 or base end
function M.retire(w)
    for _,slot in ipairs(M.slots(w)) do
        if slot.item then M.grant(slot.item);slot.item=nil end
    end
    w.socket=nil
end
function M.swap(w,k,hero,index)
    if w.enemy then return "敌方模因只读" end
    local slot=M.slots(w)[index or 1]
    if not slot or not slot.open then return '尚未开放' end
    local old=slot.item
    if k=='V' then k=nil end
    if k and (not names[k] or old==k) then return '不可重复装入' end
    if not old and not k then return '空槽' end
    if k and M.bag[k]<=0 then return names[k]..'不足' end
    local already=k and M.has(w,k)
    local inserted,removed=k,old
    if old then M.grant(old) end
    if k then M.bag[k]=M.bag[k]-1 end
    slot.item=k
    w.socket,w.flash=w.slots[1].item,nil
    -- 物品按枚记账，属性只在首枚装入或末枚移除时变更。
    if already then k=nil end
    if old and M.has(w,old) then old=nil end
    if old=='G' or k=='G' then w.harvestAt,w.harvesting=nil,nil end
    -- 攻击冷却属于载体。卸下后停止执行，快速重装也不能提前攻击。
    if w==M.hero then
        if old=='X' or k=='X' then
            local drained=M.hero.drain~=nil
            M.drain(hero,false)
            hero:set_attr('移动速度',hero:get_attr('移动速度','基础')+(k=='X' and 180 or -180))
            M.drain(hero,drained)
        end
    else
        if old=='Z' then w.maxHp,w.hp=w.maxHp/2,math.max(1,math.floor(w.hp/2)) end
        if k=='Z' then w.maxHp,w.hp=w.maxHp*2,w.hp*2 end
        if w.job then
            w.job.hp=w.hp
            if w.job.action=='维修' then
                w.job.amount=math.min(w.maxHp-w.hp,math.floor(w.maxHp*w.spec.repairFraction))
            end
        end
        if w.lastShot then w.ready=w.lastShot+M.interval(w,w.spec.interval) end
    end
    return inserted and '已装入 '..names[inserted]..(already and '（同类不叠加）' or '') or names[removed]..'已回包'
end
function M.flash(w,msg)
    w.flash,w.expires=msg,y3.game.current_game_run_time()+.48
end
local function hurt(w,u,source,amount,msg)
    if not u:is_exist() or not u:is_alive() or not require('combat_debug').vulnerable() then return end
    local hp=u:get_hp()
    if hp<=amount and u.kill_by then u:kill_by(source) else u:set_hp(math.max(0,hp-amount)) end
    if u:is_exist() and u:is_alive() then
        require('wall').recordDamage(w.id and w or nil,u,y3.game.current_game_run_time(),hp-u:get_hp())
    end
    M.flash(w,msg..' -'..math.min(amount,hp))
    log.info(('[Meme] %s target=%d hp=%g->%g'):format(w.flash,u:get_id(),hp,u:is_alive() and u:get_hp() or 0))
end
function M.reflect(w,u,source)
    if M.has(w,'Z') then hurt(w,u,source,24,'反伤') end
end
function M.cut(w,t,units,source,near)
    if not M.has(w,'X') or t<(w.nextCut or 0) then return end
    for _,u in ipairs(units) do
        if u:is_exist() and u:is_alive() and near(u:get_point(),w) then
            hurt(w,u,source,12,w==M.hero and '反击' or '切割')
            w.nextCut=t+.5
        end
    end
end
function M.splash(u,units,hero,t)
    if not M.has(M.hero,'F') then return end
    local p=u:get_point()
    for _,v in ipairs(units) do
        if v~=u and v:is_exist() and v:is_alive() then
            local q=v:get_point()
            if (p:get_x()-q:get_x())^2+(p:get_y()-q:get_y())^2<=250^2 then
                require('tower_ring').arc(p,q,t)
                hurt(M.hero,v,hero,10,'链弧')
            end
        end
    end
end
return M
