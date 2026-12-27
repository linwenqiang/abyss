-- 每个载体六槽，第一槽沿用原有战斗属性 socket，重开不继承。
local M={}
function M.slots(w)
    if not w.slots then
        w.slots={}
        for i=1,6 do w.slots[i]={open=i==1} end
    end
    w.slots[1].item=w.socket
    return w.slots
end
local names={Z='棘甲',X='疾锋'}
function M.reset()
    M.reward=nil
    M.bag,M.hero,M.drops={Z=1,X=1},{},{}
end
M.reset()
function M.name(k) return names[k] or '空' end
function M.status()
    return ('棘甲 x%d · 疾锋 x%d'):format(M.bag.Z,M.bag.X)
end
function M.grant(k) M.bag[k]=M.bag[k]+1 end
function M.drop(wave)
    if M.drops[wave] then return end
    M.drops[wave]=true
    local k=wave%2==1 and 'Z' or 'X'
    M.grant(k)
    M.reward='首杀入包 · '..names[k]..' +1'
    M.untilTime=y3.game.current_game_run_time()+2
end
function M.rate() return M.hero.socket=='X' and 2 or 1 end
function M.reduce(damage) return M.hero.socket=='Z' and damage*.5 or damage end
function M.interval(w,base) return w.socket=='X' and base*.5 or base end
function M.retire(w)
    if w.socket then M.grant(w.socket);w.socket=nil;M.slots(w) end
end
function M.swap(w,k,hero)
    local old=w.socket
    if k=='V' then k=nil end
    if k==old then return k and '已经装入' or '空槽' end
    if k and M.bag[k]==0 then return names[k]..'不足' end
    M.retire(w)
    if k then M.bag[k]=M.bag[k]-1 end
    w.socket,w.flash=k,nil
    M.slots(w)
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
function M.label(w,t)
    return '['..names[w.socket]..']'..(w.flash and t<w.expires and ' '..w.flash or '')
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
    if w.socket=='Z' then hurt(w,u,source,24,'反伤') end
end
function M.cut(w,t,units,source,near)
    if w.socket~='X' or t<(w.nextCut or 0) then return end
    for _,u in ipairs(units) do
        if u:is_exist() and u:is_alive() and near(u:get_point(),w) then
            hurt(w,u,source,12,w==M.hero and '反击' or '切割')
            w.nextCut=t+.5
        end
    end
end
return M
