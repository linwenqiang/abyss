-- 八格只读信息。面板与场上使用同一对象，英雄指令不会转移给被查看的单位。
local cfg=require 'sandbox'
local grove=require 'grove'
local wall=require 'wall'
local fmt=string.format
local orders={idle='待机',move='移动',attack='攻击',harvest='采集',stop='停止'}
local function combat(u,d,title,state)
    local a=d.values
    local speed=u:get_attr('移动速度')*(d.unitSpeed or 1)
    local range=u:get_attr('攻击范围')*(d.unitRange or 1)
    local period=u:get_attr('攻击间隔')
    if period<=0 then period=a.period end
    return {title,fmt('生命 %d / %d',math.ceil(u:get_hp()),math.ceil(u:get_attr('最大生命'))),
        fmt('攻击 %g',u:get_attr('物理攻击')),fmt('射程 %.0f',range),
        state,fmt('移速 %.0f',speed),fmt('间隔 %g 秒',period),fmt('每秒 %.2f 次',1/period)}
end
return function(hero,kind,obj,stats,order,build,t,alive)
    if not alive(hero) then return {'下潜者','已倒下','R 重开'} end
    if kind=='enemy' and alive(obj) and stats[obj] then
        local d=stats[obj]
        local state=d.id=='spit' and '远程' or '近战'
        state=state..((d.appliedSlow or 0)>0 and ' · 减速' or obj:is_moving() and ' · 追击' or ' · 对英雄')
        return combat(obj,d,cfg.names[d.id]..' '..d.index,state)
    elseif kind=='wood' and obj then
        local a=cfg.wood
        local empty=obj.left<=0
        local active=grove.active==obj
        local state=empty and ('再生 '..math.ceil(math.max(0,obj.empty+a.regen-t))..' 秒')
            or obj.station and '自动采集' or active and (obj.started and (obj.swing and '挥斧' or '正在砍伐') or '前往活木') or '可采集'
        local station=obj.station and obj.station.spec
        local remaining=station and obj.remaining or active and obj.started and ((obj.swing or obj.started+a.seconds)-t)
        return {'活木',fmt('储量 %d / %d',obj.left,obj.capacity or a.stock),
            fmt('每次 +%g 木',math.min(obj.left,station and a.auto or a.yield)),fmt('间隔 %g 秒',station and station.interval or a.seconds),
            state,station and '采集站接管' or active and '下潜者' or '无人采集',
            fmt('再生用时 %g 秒',a.regen),not empty and remaining and fmt('下次 %.1f 秒',math.max(0,math.ceil(remaining*10)/10)) or ''}
    elseif kind=='building' then
        local d=wall.details(obj)
        if d.valid then
            local a=d.spec
            local c={a.name,fmt('造价 %g 木',obj.spent or obj.quotedCost or a.cost),fmt('工时 %g 秒',obj.duration or a.seconds),
                fmt('数量 %d / %d',wall.count(d.kind),a.max),d.status,
                a.radius>0 and fmt('范围 %g',a.radius) or fmt('占地 %d × %d',obj.hx*2/50,obj.hy*2/50),'',''}
            if d.working then c[7]=fmt('队列 %d',wall.queueCount());return c end
            if a.damage then
                c[7]=fmt('伤害 %g / %g秒',a.damage,a.interval)
                c[8]=a.splash and fmt('溅射 %g',a.splash) or a.slow and fmt('减速 %.0f%%',100*a.slow) or ''
                local u=obj.target
                c[5]='待机'
                if alive(u) and stats[u] then
                    local p=u:get_point()
                    if (p:get_x()-obj.x)^2+(p:get_y()-obj.y)^2<=a.radius^2 then
                        c[5]='目标 '..cfg.names[stats[u].id]..' '..stats[u].index
                    end
                end
            elseif a.heal then
                c[7]=fmt('每秒 +%g 生命',a.heal)
                c[5]=wall.nearCore(hero) and '英雄在范围内' or '待机'
            elseif a.interval then
                local n=grove.nodes[obj.source]
                c[5]=n and (n.left==0 and '等待再生' or '自动采集') or '等待接管'
                c[7]=fmt('+%g 木 / %g秒',cfg.wood.auto,a.interval)
                if n then c[8]=fmt('剩余 %d 木',n.left) end
            else c[5]='阻挡通行' end
            return c
        end
    end
    local state=build=='work' and '施工' or build=='preview' and '建造选址' or orders[order] or '待机'
    if cfg.world.god==1 then state=state..' · 无敌' end
    return combat(hero,stats[hero],hero:get_name(),state)
end
