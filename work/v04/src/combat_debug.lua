-- 对局配置只活在脚本进程内，当前波的对象由 main 独立持有。
local meme=require 'meme'
local tide=require 'tide'
local C={total=4,start=1,index=1,prep=24,rest=10,infinite=false,counts={},
    position='默认入口',x=940,y=105,amount=1,hero={},monster={}}
function C.row(i) return math.min(i,C.total) end
function C.count(i)
    i=C.row(i)
    return C.counts[i] or tide.count(i)
end
function C.canAttack() return not C.monster.disarmed end
function C.vulnerable() return not C.monster.god end

-- 新对象先记物编和玩法设置后的基础值。只撤回本模块写入的差值，保留后续增益。
local records=setmetatable({},{__mode='k'})
local attrs={max='最大生命',power='物理攻击',speed='移动速度',rate='攻击速度',
    range='攻击范围',armor='物理防御',regen='生命恢复',interval='攻击间隔'}
local function change(u,key,v)
    local r=records[u]
    if key=='frozen' or key=='disarmed' then
        if (r[key] or false)==(v or false) then return end
        local state=key=='frozen' and '禁止移动' or '禁止普攻'
        if v then u:add_state(state);u:stop() else u:remove_state(state) end
        r[key]=v
        return
    end
    local attr=attrs[key]
    if not attr or (not v and not r[key]) then return end
    local bonus=key=='speed' and u:get_key()==520010 and meme.effects(meme.hero).speed or 0
    if key=='speed' and tide.get(u) then bonus=tide.get(u).surge or 0 end
    local slow=key=='speed' and tide.get(u) and require('wall').releaseSlow(u)
    local drained=key=='speed' and u:get_key()==520010 and meme.hero.drainRate
    if drained then meme.drain(u,false) end
    local old=u:get_attr(attr,'基础')
    local base=old-(r[key] or 0)
    if v and key=='interval' then v=v*u:get_attr('攻击速度')/100 end
    local health=u:get_hp()
    u:set_attr(attr,v and v+bonus or base)
    r[key]=v and u:get_attr(attr,'基础')-base or nil
    if drained then meme.drain(u,drained) end
    if slow then require('wall').applySlow(u,slow.stats,slow.untilTime) end
    if key=='max' then u:set_hp(math.min(health,u:get_attr(attr))) end
end
function C.attach(u,settings)
    records[u]={}
    for key,v in pairs(settings) do change(u,key,v) end
    u:set_hp(u:get_attr('最大生命'))
end

function C.init(ctx)
    local R=require 'debug_registry'
    local wall=require 'wall'
    local category,group,scope,prefix,order='对局','进程','本局','game.',0
    local priority={boss=-5.25,status=-6,now=-5.5,pause=-5,first=-4,prep=-3,rest=-2}
    local function add(id,label,kind,data)
        order=order+1
        data.id,data.label,data.kind=prefix..id,label,kind
        data.category,data.group,data.order=category,group,order
        if prefix=='game.' then
            data.quick=id=='restart'
            if priority[id] then
                data.order=priority[id]
                data.group=data.order<=-5 and '波次进度' or '来敌设置'
            end
        end
        data.scope=data.scope or scope
        data.when=data.when or '即时'
        data.description=data.description or (group..' · '..label)
        data.defaultSource=prefix=='game.' and 'combat_debug / buildings' or '出生属性与正常增益'
        R.install(data)
    end
    local function action(id,label,run,enabled,desc)
        add(id,label,'action',{run=run,enabled=enabled,description=desc,scope='一次'})
    end
    local function waveTiming(id,value)
        local stage,locked,info,alive=ctx.phase()
        if stage=='boot' or stage=='reset' then return '准备中' end
        if stage=='win' or stage=='lose' then return '重开 '..value end
        if id=='start' or id=='prep' then
            if stage=='prep' then return '即时 · '..value end
            return '实值 '..info[id]..' · 重开 '..value
        end
        if id=='rest' then return (stage=='rest' and '即时 · ' or '下次休整 ')..value end
        if stage=='fight' and locked then
            local actual=id=='total' and ('总波 '..info.waveLimit) or ('场上 '..alive)
            return actual..' 下次 '..value..' · 点结束本波'
        end
        if id=='total' then return '即时 · '..value end
        local row=id=='first' and 1 or C.index
        if stage=='fight' and row==info.waveRow then return '实存 '..alive..' · 修改即时' end
        return '第 '..row..' 波下次生成 '..value
    end
    local function number(id,label,min,max,step,unit,get,set,reset,when,desc,enabled)
        local timing
        if prefix=='game.' and when and when~='即时' then
            local write,restore=set,reset
            timing=function() return waveTiming(id,get()) end
            set=function(v)
                local ok,msg=write(v)
                if ok~=false then ctx.syncWave(id) end
                return ok,msg
            end
            -- 整类恢复交给恢复波表统一写入，避免逐项改变战场。
            reset=function(batch)
                if not batch then restore();ctx.syncWave(id) end
            end
        end
        add(id,label,'number',{unit=unit,min=min,max=max,step=step,get=get,set=set,
            reset=reset,timing=timing,when=when,description=desc,enabled=enabled})
    end
    local function toggle(id,label,get,set,desc)
        add(id,label,'toggle',{get=get,set=set,reset=function() set(false) end,description=desc})
    end
    local function field(id,label,min,max,unit,when,write)
        local default=C[id]
        local set=write or function(v) C[id]=v end
        number(id,label,min,max,1,unit,function() return C[id] end,set,function() set(default) end,when)
    end
    action('restart','重开本局',ctx.restart)
    if ctx.ecological then
        add('status','探索种子','text',{get=ctx.status})
    else
    action('now','立即来敌',ctx.now,ctx.waiting)
    action('boss','跳至第 4 波（Boss 战）',ctx.boss,ctx.active)
    action('end','结束本波',ctx.finish,ctx.fighting,'只移除本波敌人，保留手动怪')
    scope='重开保留'
    toggle('pause','暂停自动出怪',ctx.paused,ctx.pause,'只冻结倒计时，重开保留')
    add('status','当前波次','text',{get=ctx.status})
    group='特殊事件'
    local events=require 'world_events'
    for _,id in ipairs(events.order) do
        local spec=events.recipes[id]
        action(id,spec.name,function() ctx.event(id) end,ctx.active,'替换当前事件，先预告再生效 · '..spec.hint)
    end
    scope,group='重开保留','波表'
    field('total','总波数',1,99,'波','下一波',function(v)
        C.total,C.index,C.start=v,math.min(C.index,v),math.min(C.start,v)
    end)
    local function within(key)
        return function(v)
            if v>C.total then return false,'不能超过总波数' end
            C[key]=v
        end
    end
    field('start','起始波次',1,99,'波','重开',within('start'))
    number('first','首波数量',1,30,1,'只',function() return C.count(1) end,
        function(v) C.counts[1]=v end,function() C.counts[1]=nil end,'下次生成')
    field('index','编辑或跳至',1,99,'波','即时',within('index'))
    number('count','所选波数量',1,30,1,'只',function() return C.count(C.index) end,
        function(v) C.counts[C.index]=v end,function() C.counts[C.index]=nil end,'下次生成',
        '调整当前波时即时增减，保留手动怪')
    action('jump','跳至所选波',ctx.jump,ctx.active,'直接替换本波，保留手动怪')
    field('prep','准备时间',0,600,'秒','重开')
    field('rest','波间休整',0,600,'秒','下一波')
    toggle('infinite','无限波',function() return C.infinite end,function(v) C.infinite=v end,'超过总波数后重复末波')
    local function resetTable()
        C.total,C.start,C.index,C.prep,C.rest,C.infinite,C.counts=4,1,1,24,10,false,{}
        ctx.syncWave("table")
    end
    -- 类别恢复时清空隐藏波的数量覆盖。
    add('table','恢复波表','action',{run=resetTable,reset=resetTable,scope='一次'})
    end
    local initial=require 'buildings'.initialWood
    group,scope='建材','本局'
    local woodLimit=999999
    number('wood','木材',0,woodLimit,1,'木',wall.wood,wall.setWood,function() wall.setWood(initial) end)
    action('plus','增加 10 木',function()
        if wall.wood()>=woodLimit then return false,'已达调试上限' end
        wall.addWood(math.min(10,woodLimit-wall.wood()),'调试')
    end)
    action('expand','测试扩一槽',function()
        local w=ctx.carrier()
        if not w then return false,'请选己方单位' end
        local i=meme.capacityOf(w)+1
        if not meme.price[i] then return false,'已满槽' end
        if not wall.unlimited() then wall.addWood(meme.price[i],'调试扩槽') end
        wall.unlock(w,i)
    end,ctx.active)
    action('minus','减少 10 木',function() wall.setWood(wall.wood()-10) end)
    scope='重开保留'
    toggle('unlimited','无限资源',wall.unlimited,wall.setUnlimited,'免费支付，已有订单按实付结算，重开保留')
    action('defaults','恢复默认并重开',function()
        local ok,why=R.resetGameplay()
        if not ok then return false,why end
        ctx.restart()
    end,nil,'清除玩法覆盖，保留操作偏好')
    group='模因背包'
    action('all','每种各发一枚',function() for _,k in ipairs(meme.keys) do meme.grant(k) end end,ctx.active)
    for _,k in ipairs(meme.keys) do
        local d=meme.catalog[k]
        action(d.id,'发放'..(d.full or d.name)..'(+1)',function() meme.grant(k) end,ctx.active)
    end
    action('empty','清空模因',function() meme.bag=meme.newBag() end,ctx.active,'只清空背包，已装入的保留')
    local function attr(key,label,min,max,step,unit,default)
        local settings=prefix=='hero.' and C.hero or C.monster
        local list=settings==C.hero and ctx.heroes or ctx.monsters
        local function set(v)
            settings[key]=v
            for _,u in ipairs(list()) do change(u,key,v) end
        end
        local function get()
            local u=list()[1]
            if not u then return settings[key] or default end
            if key=='interval' then return y3.helper.tonumber(u.handle:api_get_unit_attack_interval()) end
            if key=='speed' and settings==C.hero then
                return u:get_attr('移动速度','基础')+(meme.hero.drain or 0)-(meme.effects(meme.hero).speed or 0)
            end
            return u:get_attr(attrs[key])
        end
        number(key,label,min,max,step,unit,get,set,function() set(nil) end,'即时',
            settings==C.hero and key=='speed' and '基础移速，疾锋额外增加 180' or
            settings==C.hero and '建筑者基础值，显示含增益的实值' or '现存及新生深渊怪，显示首只实值')
    end
    local function switch(settings,key,label)
        toggle(key,label,function() return settings[key] or false end,function(v)
            settings[key]=v
            if settings==C.monster then
                for _,u in ipairs(ctx.monsters()) do change(u,key,v) end
            end
        end,settings==C.hero and '当前及重开后的建筑者' or '现存及新生深渊怪')
    end
    category,prefix,group,scope='英雄','hero.','建筑者','重开保留'
    local function heal()
        local h=ctx.heroes()[1]
        if h then h:set_hp(h:get_attr('最大生命')) end
    end
    attr('max','最大生命',1,99999,1,'点',320)
    scope='本局'
    number('hp','当前生命',1,99999,1,'点',ctx.hp,function(v)
        local h=ctx.heroes()[1]
        h:set_hp(math.min(v,h:get_attr('最大生命')))
    end,heal,nil,'不超过实际最大生命',ctx.active)
    action('heal','回满生命',heal,ctx.active)
    scope='重开保留'
    attr('speed','移动速度',10,1500,1,'厘米/秒',450)
    attr('power','攻击力',1,9999,1,'点',48)
    attr('rate','攻击速度',10,500,5,'%',80)
    attr('range','攻击范围',50,3000,1,'厘米',125)
    attr('armor','物理防御',0,999,1,'点',0)
    attr('regen','生命恢复',0,999,1,'点/秒',0)
    switch(C.hero,'god','无敌')
    category,prefix,group='怪物','monster.','手动生成'
    add('type','类型','text',{get=function() return '逐热镰鳍' end,description='手动生成逐热镰鳍，波次使用独立怪型'})
    field('amount','数量',1,30,'只','下次生成')
    add('position','位置','choice',{options={'默认入口','指定坐标'},get=function() return C.position end,
        set=function(v) C.position=v end,reset=function() C.position='默认入口' end,when='下次生成'})
    field('x','指定 X',-5000,5000,'厘米','下次生成')
    field('y','指定 Y',-5000,5000,'厘米','下次生成')
    for _,k in ipairs(meme.keys) do
        action('elite'..k,'生成精英 · '..meme.name(k),function() ctx.elite(k) end,ctx.active)
    end
    action('spawn','生成逐热镰鳍',ctx.spawn,ctx.active,'首只位于指定点，其余分散排列，不计入波次')
    if ctx.ecological then action('clear','清除手动怪物',ctx.clear,ctx.active,'保留群落守卫')
    else action('clear','清除所有怪物',ctx.clear,ctx.active,'无奖励，清除后用结束本波继续') end
    group='现存及新生深渊怪'
    attr('max','最大生命',1,99999,1,'点',162)
    attr('power','攻击力',1,9999,1,'点',18)
    attr('speed','移动速度',10,1500,1,'厘米/秒',210)
    attr('interval','攻击间隔',.2,10,.1,'秒',1.35/.65)
    switch(C.monster,'god','无敌')
    switch(C.monster,'frozen','停止移动')
    switch(C.monster,'disarmed','停止攻击')
end
return C
