local research=require 'research'
local players=require 'players'
local book=require 'meme_catalog'
local function forPlayer(player_id)
    local slot=players.get(player_id)
    if slot.inventory then return slot.inventory end
    -- 槽是唯一物品账本，socket 仅供旧存量对象与第一槽读回。
    local M={player_id=player_id,forPlayer=forPlayer,capacity=6,open=2,keys=book.keys,badges=book.badges,price=book.price,catalog=book.byKey}
    local cache=setmetatable({},{__mode='k'})
    function M.slots(w)
        if not w.slots then
            w.slots={}
            for i=1,M.capacity do w.slots[i]={open=i<=M.open} end
            w.slots[1].item=w.socket
        end
        return w.slots
    end
    function M.effects(w)
        local family=w.enemy and 'enemy' or (w==M.hero or w.isHero) and 'hero' or 'base'
        local cached=cache[w]
        local slots=M.slots(w)
        if cached and cached.tech==research.revision and cached.form==w.form and cached.revision==book.revision and family==cached.family then
            local same=true
            for i,s in ipairs(slots) do
                if cached[i]~=(s.open and s.item or false) then same=false;break end
            end
            if same then return cached end
        end
        local e=book.resolve(slots,family)
        if family=='base' then research.amplify(w,e) end
        e.tech,e.form=research.revision,w.form
        e.revision,e.family=book.revision,family
        for i,s in ipairs(slots) do e[i]=s.open and s.item or false end
        cache[w]=e
        return e
    end
    function M.enabled(w)
        if w.hp>0 and not (w.job and w.job.action=='拆除') then return M.effects(w) end
    end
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
    function M.active(w,key)
        local e=M.enabled(w)
        return e and e.present[key] or false
    end
    function M.radius(w,base) return base+(M.effects(w).rangeBonus or 0) end
    function M.newBag(initial)
        local bag={}
        for _,k in ipairs(M.keys) do bag[k]=initial and M.catalog[k].initial or 0 end
        return bag
    end
    function M.reset()
        M.reward,M.untilTime,M.page,M.loot=nil,nil,1,nil
        M.bag,M.hero=M.newBag(true),{isHero=true,player_id=player_id}
        cache=setmetatable({},{__mode='k'})
    end
    M.reset()
    function M.name(k) return M.catalog[k] and M.catalog[k].name or '空' end
    function M.pageKey(i) return M.keys[(M.page-1)*6+i] end
    function M.pages() return math.ceil(#M.keys/6) end
    function M.turnPage() M.page=M.page%M.pages()+1 end
    function M.status()
        local parts={}
        for i,k in ipairs(M.keys) do parts[i]=M.name(k)..' x'..M.bag[k] end
        return table.concat(parts,' · ')
    end
    function M.grant(k)
        assert(M.catalog[k],'未知模因')
        M.bag[k]=(M.bag[k] or 0)+1
    end
    function M.role(w)
        local parts={}
        for _,s in ipairs(M.slots(w)) do
            if s.item then parts[#parts+1]=M.name(s.item) end
        end
        if #parts==0 then return '空载' end
        if #parts==1 and M.effects(w).gatherRadius then return '自动采集' end
        return table.concat(parts,'+')
    end
    function M.autoRadius(w) return M.effects(w).gatherRadius or 0 end
    function M.drop(enemy)
        if not enemy or enemy.looted or M.count(enemy)==0 then return end
        enemy.looted=true
        local items={}
        for _,slot in ipairs(M.slots(enemy)) do
            if slot.item then
                M.grant(slot.item)
                items[#items+1]=M.name(slot.item)..' +1'
            end
        end
        local now=y3.game.current_game_run_time()
        local gained=table.concat(items,' · ')
        if not M.loot or now+2~=M.untilTime then M.loot={} end
        for _,s in ipairs(M.slots(enemy)) do
            if s.item then M.loot[s.item]=(M.loot[s.item] or 0)+1 end
        end
        local display,total={},0
        for _,key in ipairs(M.keys) do
            if M.loot[key] then
                display[#display+1]=M.name(key)..' +'..M.loot[key]
                total=total+M.loot[key]
            end
        end
        M.reward='掠夺 · '..(#display>4 and ('%d 种共 %d 枚模因已入包'):format(#display,total) or table.concat(display,' · '))
        M.untilTime=now+2
        log.info('[Loot] 掠夺 · '..gained..' | '..M.status())
    end
    function M.rate(repair)
        local e=M.effects(M.hero)
        return (e.workRate or 1)*(repair and e.repairRate or 1)
    end
    function M.healRadius(w) return M.effects(w).healRadius or 0 end
    -- 改基础移速、装卸疾锋时先撤销旧差额，再从新速度计算减速。
    function M.drain(hero,ratio)
        ratio=ratio or nil
        if ratio==true then ratio=M.hero.drainRate end
        if ratio==M.hero.drainRate then return end
        local base=hero:get_attr('移动速度','基础')
        local previous=M.hero.drain or 0
        M.hero.drainRate=ratio
        M.hero.drain=ratio and base*ratio or nil
        local speed=base-(M.hero.drain or 0)
        hero:add_attr('移动速度',previous-(M.hero.drain or 0),'增益')
        return speed
    end
    function M.reduce(damage) return damage*(M.effects(M.hero).taken or 1) end
    function M.interval(w,base) return base*(M.effects(w).interval or 1)*(w.linked and .72 or 1) end
    function M.retire(w)
        if w.player_id and w.player_id~=player_id then return false end
        for _,slot in ipairs(M.slots(w)) do
            if slot.item then M.grant(slot.item);slot.item=nil end
        end
        w.socket=nil
    end
    function M.swap(w,k,hero,index)
        if w.player_id and w.player_id~=player_id then return "无操作权限" end
        if w.enemy then return "敌方模因只读" end
        local slot=M.slots(w)[index or 1]
        if not slot or not slot.open then return '尚未开放' end
        local old=slot.item
        if k=='V' then k=nil end
        if k and (not M.catalog[k] or old==k) then return '不可重复装入' end
        if not old and not k then return '空槽' end
        if k and M.bag[k]<=0 then return M.name(k)..'不足' end
        local before=M.effects(w)
        local already=k and before.present[k]
        local inserted,removed=k,old
        if old then M.grant(old) end
        if k then M.bag[k]=M.bag[k]-1 end
        slot.item=k
        require('combat_sound').play('insert',nil,y3.game.current_game_run_time())
        w.socket,w.flash=w.slots[1].item,nil
        -- 只按换装前后的有效差额修改状态。同类多枚的首装、末卸都只结算一次。
        local after=M.effects(w)
        if not after.shoot then w.shot=nil end
        if not after.reserve then w.rescue,w.fullTicks=nil,nil end
        if not after.spikes then w.impacts=nil end
        if not after.seed then w.volley=nil end
        if before.gatherRadius and not after.gatherRadius then w.harvestAt,w.harvesting=nil,nil end
        if w==M.hero then
            local delta=(after.speed or 0)-(before.speed or 0)
            if delta~=0 then
                local rate=M.hero.drainRate
                M.drain(hero,nil)
                hero:set_attr('移动速度',hero:get_attr('移动速度','基础')+delta)
                M.drain(hero,rate)
            end
        else
            local factor=(after.health or 1)/(before.health or 1)
            if factor~=1 then w.maxHp,w.hp=math.floor(w.maxHp*factor+.5),math.max(1,math.floor(w.hp*factor)) end
            if w.job then
                w.job.hp=w.hp
                if w.job.action=='维修' then
                    w.job.amount=math.min(w.maxHp-w.hp,math.floor(w.maxHp*w.spec.repairFraction))
                end
            end
            -- 已出手的冷却保留，换装只影响下一发。
        end
        return inserted and '已装入 '..M.name(inserted)..(already and '（同类不叠加）' or '') or M.name(removed)..'已回包'
    end
    -- A world hit identifies a carrier only. Replacing a slot needs its own gesture.
    function M.insert(w,k,hero)
        for i,slot in ipairs(M.slots(w)) do
            if slot.open and not slot.item then
                local result=M.swap(w,k,hero,i)
                if slot.item==k then w.activeSlot=i end
                return result
            end
        end
        return '已解锁槽位已满，请点花瓣槽替换'
    end
    function M.description(w)
        local e=M.effects(w)
        if w.rescue then return '救急囊已充满 · 残血自动释放' end
        if e.gatherRadius then
            if e.loads>1 then return ('%s · %d cm · 每 %g 秒最多采 %d 份'):format(e.loads==2 and '链弧双采' or '多点采集',e.gatherRadius,e.gatherEvery,e.loads) end
            return ('%s · 半径 %d cm%s'):format(w.harvesting and ('自动采集 · 每 %g 秒 1 份'):format(e.gatherEvery) or '采集待机',e.gatherRadius,
                e.shoot and ' · 自动射击' or '')
        end
        if e.heal then return ('生机 · 每 %g 秒修复 %g · 半径 %d cm'):format(e.healEvery,e.heal,e.healRadius) end
        if e.hops then return ('链弧 · 最多命中 %d 个目标'):format(e.hops+1) end
        if e.shoot then return ('自动射击 · 射程 %d · %g 秒/击'):format(M.radius(w,w.spec.radius),M.interval(w,w.spec.interval)) end
        if e.pulse then return '范围脉冲 · 减速场' end
        if e.reflect then return ('耐久 ×%g · 受击反伤 %g'):format(e.health or 1,e.reflect) end
        if M.count(w)>0 then return M.role(w) end
        return '空载 · 点击背包或按 '..table.concat(M.keys,' / ',1,math.min(#M.keys,6))..' 装入'
    end
    function M.flash(w,msg)
        w.flash,w.expires=msg,y3.game.current_game_run_time()+.48
    end
    local function hurt(w,u,source,amount,msg)
        if not u:is_exist() or not u:is_alive() or not require('combat_debug').vulnerable() then return end
        local t=y3.game.current_game_run_time()
        local factor=require('depth').factor(u,source:get_point(),t)
        amount=amount*factor
        local hp=u:get_hp()
        if factor==2 then require('combat_fx').number(u:get_point(),math.min(amount,hp),true,t) end
        if hp<=amount and u.kill_by then u:kill_by(source) else u:set_hp(math.max(0,hp-amount)) end
        if u:is_exist() and u:is_alive() then
            require('wall').recordDamage(w.id and w or nil,u,y3.game.current_game_run_time(),hp-u:get_hp())
        end
        M.flash(w,msg..' -'..math.min(amount,hp))
        log.info(('[Meme] %s target=%d hp=%g->%g'):format(w.flash,u:get_id(),hp,u:is_alive() and u:get_hp() or 0))
    end
    function M.reflect(w,u,source)
        local amount=M.effects(w).reflect
        if amount then hurt(w,u,source,amount,'反伤') end
    end
    function M.cut(w,t,units,source,near)
        local e=M.effects(w)
        if not e.cut or t<(w.nextCut or 0) then return end
        for _,u in ipairs(units) do
            if u:is_exist() and u:is_alive() and near(u:get_point(),e.cutRadius) then
                hurt(w,u,source,e.cut,w==M.hero and '反击' or '切割')
                w.nextCut=t+e.cutEvery
            end
        end
    end
    function M.splash(u,units,hero,t)
        local e=M.effects(M.hero)
        if not e.splash then return end
        local p=u:get_point()
        for _,v in ipairs(units) do
            if v~=u and v:is_exist() and v:is_alive() then
                local q=v:get_point()
                if (p:get_x()-q:get_x())^2+(p:get_y()-q:get_y())^2<=e.splashRadius^2 then
                    require('tower_ring').arc(p,q,t)
                    hurt(M.hero,v,hero,e.splash,'链弧')
                end
            end
        end
    end
    slot.inventory=M
    return M
end
return forPlayer(players.primary_id)
