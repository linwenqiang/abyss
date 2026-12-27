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
M.badges={Z='meme_thorn_amber',X='meme_swift_cyan',C='wheel_vortex_core',G='icon_essence_purple'}
local names={Z='棘甲',X='疾锋',C='感能',G='采集'}
function M.reset()
    M.reward=nil
    M.bag,M.hero,M.first={Z=1,X=1,C=1,G=1},{},{}
end
M.reset()
function M.name(k) return names[k] or '空' end
function M.status()
    return ('棘甲 x%d · 疾锋 x%d · 感能 x%d · 采集 x%d'):format(M.bag.Z,M.bag.X,M.bag.C,M.bag.G)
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
function M.drop(k,wave)
    if not names[k] then return end
    M.grant(k)
    M.reward='击杀入包 · '..names[k]..' +1'
    if wave and not M.first[wave] then
        M.first[wave]=true
        local bonus=({'G','C','X','Z'})[(wave-1)%4+1]
        M.grant(bonus)
        M.reward='首杀 · '..names[k]..' +1 · '..names[bonus]..' +1'
    end
    M.untilTime=y3.game.current_game_run_time()+2
end
function M.rate() return M.has(M.hero,'X') and 2 or 1 end
function M.reduce(damage) return M.has(M.hero,'Z') and damage*.5 or damage end
function M.interval(w,base) return M.has(w,'X') and base*.5 or base end
function M.retire(w)
    for _,slot in ipairs(M.slots(w)) do
        if slot.item then M.grant(slot.item);slot.item=nil end
    end
    w.socket=nil
end
function M.swap(w,k,hero,index)
    local slot=M.slots(w)[index or 1]
    if not slot or not slot.open then return '尚未开放' end
    local old=slot.item
    if k=='V' then k=nil end
    if k and (not names[k] or M.has(w,k)) then return '不可重复装入' end
    if not old and not k then return '空槽' end
    if k and M.bag[k]<=0 then return names[k]..'不足' end
    if old then M.grant(old) end
    if k then M.bag[k]=M.bag[k]-1 end
    slot.item=k
    w.socket,w.flash=w.slots[1].item,nil
    if old=='G' or k=='G' then w.harvestAt,w.harvesting=nil,nil end
    -- 攻击冷却属于载体。卸下后停止执行，快速重装也不能提前攻击。
    if w==M.hero then
        if old=='X' or k=='X' then
            hero:set_attr('移动速度',hero:get_attr('移动速度','基础')+(k=='X' and 180 or -180))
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
    return k and '已装入 '..names[k] or names[old]..'已回包'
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
return M
