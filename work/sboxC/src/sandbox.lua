-- 沙盒的可调模板。场上单位使用副本，调整“以后生成”不影响旧单位。
local B=require 'buildings'
local M={
    world={wood=5,free=0,instant=0,god=0,speed=1},
    hero={hp=420,attack=48,speed=450,period=1.1,range=155},
    scorp={hp=162,attack=15,speed=210,period=1.35,range=175,body=74,scale=1.2},
    bug={hp=58,attack=7,speed=335,period=.9,range=126,body=43,scale=.68},
    spit={hp=98,attack=11,speed=172,period=1.9,range=460,body=60,scale=.97},
    wood={stock=10,yield=1,seconds=1.5,regen=12,auto=1},
    wave={count=3,kind=1,dir=1,delay=0,auto=0,period=35},
    names={scorp='巨蝎',bug='疾行虫',spit='酸液虫',mixed='混合'},
    types={'scorp','bug','spit','mixed'},
    kinds={'wall','core','station','tower','trap','burst'},
    spec={}
}
local function group(id,group,name,fields)
    local v=B[id] or M[id]
    M.spec[#M.spec+1]={id=id,group=group,name=name,values=v,fields=fields,
        single=function() if M.selected and M.selected.id==id and M.selected.valid() then return M.selected.values end end}
end
local function flag(key,title) return {key,title,0,1,1,''} end
group('world','全局','沙盒规则',{
    {'wood','初始木材',0,999,1,'木','调整时同步增减本局余额'},
    flag('free','免费建造'),flag('instant','瞬间施工'),flag('god','英雄无敌'),
    {'speed','游戏速度',.5,2,.25,'倍'}
})
local function stats(minRange,maxRange)
    return {{'hp','生命上限',10,5000,10,'','按当前比例调整生命'},
    {'attack','攻击力',1,500,1,''},{'speed','移速',50,750,10,'厘米/秒'},
    {'period','攻击间隔',.4,5,.1,'秒'},{'range','攻击距离',minRange,maxRange,5,'厘米'}}
end
group('hero','英雄','下潜者',stats(100,500))
for _,k in ipairs({'scorp','bug','spit'}) do
    local f=stats(k=='spit' and 250 or 100,k=='spit' and 900 or 330)
    f[#f+1]={'body','分隔半径',30,115,5,'厘米','调整围攻间距'}
    f[#f+1]={'scale','模型大小',.5,1.8,.05,'倍'}
    group(k,'怪物',M.names[k],f)
end
for _,k in ipairs(M.kinds) do
    local a=B[k]
    local f={{'cost','建造费用',0,99,1,'木','下一笔订单',false},
             {'seconds','施工时长',.5,12,.5,'秒','下一笔订单',false},
             {'max','数量上限',1,k=='station' and 3 or k=='core' and 1 or 30,1,'座','不拆除已有建筑',false}}
    if k=='core' then table.remove(f) end
    if k=='core' then f[#f+1]={'heal','每秒恢复',1,100,1,''} end
    if k=='trap' then f[#f+1]={'slow','减速比例',.1,.9,.05,''} end
    if k~='wall' and k~='station' then f[#f+1]={'radius','影响半径',80,1500,10,'厘米'} end
    if a.damage then f[#f+1]={'damage','单次伤害',1,500,1,''} end
    if a.interval then f[#f+1]={'interval',k=='station' and '产出间隔' or '触发间隔',.5,60,.5,'秒'} end
    group(k,'建筑',a.name,f)
end
group('wood','资源','活木',{
    {'stock','每处储量',1,200,1,'木','重开或再生时生效'},
    {'yield','每次采得',1,30,1,'木'},{'seconds','采集用时',.5,10,.25,'秒'},
    {'regen','采空再生',1,90,1,'秒'},{'auto','采集站产量',1,30,1,'木'}
})
group('wave','波次','来敌设置',{
    {'kind','种类',1,4,1,'','1 巨蝎  2 疾行虫  3 酸液虫  4 混合'},
    {'count','每批数量',1,12,1,'只','场上最多 24 只'},
    {'dir','方向',1,3,1,'','1 东侧  2 北侧  3 交替'},
    {'delay','开战等待',0,60,1,'秒','空格可跳过'},
    flag('auto','自动出怪'),{'period','波次间隔',3,180,1,'秒'}
})
function M.copy(v)
    local out={}
    for k,x in pairs(v) do out[k]=x end
    return out
end
function M.link(id,values,valid) M.selected={id=id,values=values,valid=valid} end
return M
