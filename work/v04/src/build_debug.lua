-- 只登记公开操作。价格、占地、施工、耐久与伤害均由实际玩法读取。
local R=require 'debug_registry'
local B=require 'buildings'
local wall=require 'wall'
local M={}
function M.init()
    local group,order='建造',0
    local function item(d)
        order=order+1
        d.category,d.group,d.order='建筑',group,order
        d.id='build.'..d.id
        d.scope=d.scope or '重开保留'
        if d.default~=nil then d.reset=function() d.set(d.default) end end
        d.defaultSource=d.id=='build.hp' and '所选建筑最大耐久' or 'buildings / 建造规则'
        assert(R.register(d))
    end
    local function flag(id,label,description,default,when)
        item{id=id,label=label,description=description,kind='toggle',default=default or false,
            when=when,get=function() return B.rules[id] or false end,set=function(v) B.rules[id]=v end}
    end
    flag('free','免费建造','新订单实付零木，拆除不返木',false,'下次下单')
    flag('instant','瞬间建造','到达施工点后免工时，关闭后恢复设定值')
    item{id='seconds',label='建造工时',kind='slider',unit='秒',min=.5,max=5,step=.5,
        description='墙塔共用，瞬间建造优先',default=B.wall.seconds,
        get=function() return B.runtime.wall.seconds end,set=wall.setSeconds}
    flag('remote','忽略建造距离','免走近工地，仍检查占地和通路')
    flag('zone','忽略保护区','豁免出生点和来敌入口保护距离，仍检查边界与活单位')
    group='维修'
    flag('freeRepair','免费维修','新维修订单实付零木',false,'下次下单')
    flag('instantRepair','瞬间维修','走近后立即结算，仍受单次维修量限制')
    group='耐久'
    for _,kind in ipairs({'wall','tower'}) do
        item{id=kind..'Hp',label=B[kind].name..'最大耐久',kind='number',unit='点',min=2,max=9999,step=1,
            description='现有和新建建筑，降低上限时夹紧当前值',default=B[kind].maxHp,
            get=function() return B.runtime[kind].maxHp end,set=function(v) wall.setMaxHp(kind,v) end}
    end
    item{id='hp',label='当前耐久',kind='number',unit='点',min=1,max=9999,step=1,
        description='选中建筑，不能超过其最大耐久',scope='本局',
        enabled=function() return wall.selection()~=nil,'请先选中建筑' end,
        get=function() local w=wall.selection();return w and w.hp or 0 end,
        set=function(v)
            local w=wall.selection()
            if v>w.maxHp then return false,'上限 '..w.maxHp end
            w.hp=v
        end,
        reset=function() local w=wall.selection();if w then w.hp=w.maxHp end end}
    flag('invincible','建筑无敌','现有和新建建筑不受攻击伤害')
    item{id='repairAll',label='全部修复',kind='action',description='一次性回满所有存活建筑',scope='本局',run=wall.repairAll}
    group='射击塔'
    local function tower(id,label,unit,min,max,step,set)
        item{id=id,label=label,description='现有和新建射击塔',kind='number',
            unit=unit,min=min,max=max,step=step,default=B.tower[id],
            get=function() return B.runtime.tower[id] end,set=set or function(v) B.runtime.tower[id]=v end}
    end
    tower('damage','攻击力','点',1,9999,1)
    tower('radius','射程','厘米',100,3000,50)
    tower('interval','攻击间隔','秒',.1,10,.1,wall.setInterval)
    group='显示'
    flag('footprint','显示占地','标出选中建筑的九格占地')
    flag('showRange','显示射程','显示预览与选中射击塔的射程圈',true)
    flag('showHealth','显示全部耐久','满耐久也显示，关闭时仅显示受损建筑')
end
return M
