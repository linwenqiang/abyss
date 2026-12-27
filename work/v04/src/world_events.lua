-- 事件跟随当前局的战斗时钟。各事件只管理自己的世界对象和临时增量。
local grove=require 'grove'
local tide=require 'tide'
local M={}
local function live(u) return u and u:is_exist() and u:is_alive() end
local function locate(e,p)
    if p then e.x,e.y=p:get_x(),p:get_y() end
end
local function boost(e,u,enabled)
    if not live(u) then e.affected[u]=nil;return end
    local old=e.affected[u]
    if enabled==(old~=nil) then return end
    local amount=enabled and e.spec.speed or -old
    u:set_attr('移动速度',u:get_attr('移动速度','基础')+amount)
    e.affected[u]=enabled and amount or nil
    local k=tide.get(u)
    if k then k.surge=e.affected[u] end
end
local recipes={
    ore={
        name='原质富矿涌现',direction='西侧',notice=4,duration=18,color={255,195,58},hint='原质双倍 · 右键或建采集站',
        prepare=function(e) e.point=grove.richPoint();locate(e,e.point) end,
        preview=function(e,t)
            if t>=(e.recheck or 0) then
                e.recheck=t+.2
                e.point=grove.richPoint(e.point)
                locate(e,e.point)
            end
        end,
        start=function(e)
            e.node=grove.openMine(e.due,e.point)
            if not e.node then return '矿位被占' end
            locate(e,e.node.p)
        end,
        update=function(e)
            e.gain=e.node.total
            if e.node.left<=0 then return '富矿采尽' end
        end,
        finish=function(e)
            local gain=e.node and e.node.total or 0
            grove.closeMine(e.node)
            e.node=nil
            return ('富矿消退 · 采获 %d 木'):format(gain)
        end,
    },
    raid={
        name='游荡词条精英突袭',direction='南侧',notice=3,duration=18,color={255,112,61},hint='拦截精英 · 击杀掠夺链弧',
        x=-525,y=1260,
        start=function(e,ctx)
            e.unit=ctx.spawn(tide.create('ram','F'),e.x,e.y)
            if not e.unit then return '侧翼已封锁' end
        end,
        update=function(e)
            if live(e.unit) then locate(e,e.unit:get_point());return end
            return (tide.get(e.unit) or {}).looted and '成功拦截 · 链弧已入包' or '精英已撤离'
        end,
        finish=function(e,ctx)
            -- 死亡表现由 tide 单独回收，击杀和撤退都应即时释放寻路与敌军列表的引用。
            if e.unit then ctx.retire(e.unit) end
            e.unit=nil
            return '精英已撤离'
        end,
    },
    surge={
        name='深渊潮汐异变',direction='东侧',notice=4,duration=18,color={220,118,255},hint='紫色潮区内敌军移速 +70',
        x=785,y=105,hx=525,hy=630,speed=70,
        start=function(e) e.affected={} end,
        update=function(e,ctx)
            for _,u in ipairs(ctx.units()) do
                if live(u) then
                    local p=u:get_point()
                    boost(e,u,math.abs(p:get_x()-e.x)<=e.spec.hx and math.abs(p:get_y()-e.y)<=e.spec.hy)
                end
            end
        end,
        finish=function(e)
            for u in pairs(e.affected or {}) do boost(e,u,false) end
            e.affected=nil
            return '潮汐退去 · 增速解除'
        end,
    },
}
M.order={'ore','raid','surge'}
M.recipes=recipes
function M.new(ctx)
    local pending,seen={},{}
    local e
    local function logPhase()
        log.info(('[WorldEvent] %s %s x=%.1f y=%.1f due=%.2f %s'):format(e.id,e.phase,e.x or 0,e.y or 0,e.due,e.message or ''))
    end
    local function complete(t,result)
        if e.phase=='active' then
            local summary=e.spec.finish(e,ctx)
            e.message=result or summary
        end
        e.phase,e.due='result',t+2.25
        logPhase()
    end
    local function clear()
        if e and e.phase=='active' then e.spec.finish(e,ctx) end
        e=nil
    end
    local function trigger(id,t)
        local spec=assert(recipes[id])
        clear()
        seen[id]=true
        e={id=id,spec=spec,phase='forecast',due=t+spec.notice,x=spec.x,y=spec.y}
        if spec.prepare then spec.prepare(e) end
        logPhase()
    end
    local function schedule(id)
        if not seen[id] then
            seen[id]=true
            pending[#pending+1]=id
        end
    end
    local function step(t,stage,wave,elapsed,paused)
        if not paused then
            if stage=='prep' and elapsed>=6 and wave==1 then schedule('ore') end
            if stage=='rest' and wave==3 then schedule('raid') end
            if stage=='rest' and wave==4 then schedule('surge') end
        end
        if e and e.phase=='result' and t>=e.due then e=nil end
        if not e and #pending>0 then trigger(table.remove(pending,1),t) end
        if not e then return end
        if e.phase=='forecast' and e.spec.preview then e.spec.preview(e,t) end
        if e.phase=='forecast' and t>=e.due then
            e.phase,e.due='active',t+e.spec.duration
            local unavailable=e.spec.start(e,ctx)
            logPhase()
            if unavailable then complete(t,unavailable);return end
        end
        if e.phase=='active' then
            local result=e.spec.update(e,ctx)
            if result or t>=e.due then complete(t,result) end
        end
    end
    local function snapshot(t)
        if not e then return end
        local left=math.max(0,math.ceil(e.due-t))
        local label=e.phase=='forecast' and ('%ds 后'):format(left) or ('剩 %ds'):format(left)
        return {id=e.id,name=e.spec.name,phase=e.phase,x=e.x,y=e.y,hx=e.spec.hx,hy=e.spec.hy,
            direction=e.spec.direction,seconds=left,color=e.spec.color,gain=e.node and e.node.total or e.gain,
            title=e.phase=='result' and '事件结束' or e.spec.direction..' · '..e.spec.name..'  '..label,
            hint=e.message or e.spec.hint}
    end
    return {
        trigger=function(id,t) pending={};trigger(id,t) end,
        step=step,snapshot=snapshot,
        reset=function() clear();pending,seen={},{} end,
        clearRaid=function() if e and e.id=='raid' then clear() end end,
    }
end
return M
