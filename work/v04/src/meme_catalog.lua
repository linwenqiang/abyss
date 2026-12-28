-- 模因目录。新增已有机制的变体只需填一行，图标复用 V4 白名单。
-- 同类仅计一次。不同种类提供相同属性时取较强值，随后按表顺序应用组合覆盖。
local C={keys={},byKey={},badges={},revision=0,price={[3]=6,[4]=12,[5]=20,[6]=30}}
local reserved={Q=true,R=true,D=true,V=true,M=true,S=true,B=true,T=true}
local actions={}
function C.register(d)
    assert(type(d.key)=='string' and d.key:match('^[A-Z]$') and not reserved[d.key] and not C.byKey[d.key],'模因快捷键冲突')
    assert(d.id and not actions[d.id] and d.name and d.badge and #d.help==4,'模因条目不完整')
    for _,target in ipairs({'base','hero','enemy'}) do
        assert(type(d[target])=='table' and next(d[target]),'缺少载体效果 '..target)
    end
    actions[d.id]=true
    C.keys[#C.keys+1],C.byKey[d.key],C.badges[d.key]=d.key,d,d.badge
    C.revision=C.revision+1
end

C.register{
    key='Z',id='thorn',name='棘甲',badge='meme_thorn_amber',elite='ram',
    base={health=2,reflect=24},hero={taken=.5,reflect=24},enemy={health=1.4,reflect=8,reflectRadius=240},
    help={'耐久翻倍，受击反伤 24','承伤减半，受击反伤 24','生命 +40%，近战反伤 8','配生机，前排可持续自修'},
}
C.register{
    key='X',id='swift',name='疾锋',badge='meme_swift_cyan',initial=1,
    base={shoot=true,interval=.5},hero={speed=180,cut=12,cutEvery=.5,cutRadius=180,workRate=2},
    enemy={moveRate=1.5,attackRate=2},
    help={'自动射击，攻击间隔减半','移速 +180，近身反击，工作加速','移速 +50%，攻速翻倍','配链弧高频弹射，配感能远程溅射'},
}
C.register{
    key='C',id='pulse',name='感能',full='感能脉囊',badge='wheel_vortex_core',elite='bell',
    base={pulse=9,pulseEvery=1.8,pulseRadius=520,moveLoss=.48,attackLoss=.4},
    hero={shockRadius=325,shockEvery=2,shockSeconds=1.45,moveLoss=.48,attackLoss=.4},
    enemy={drainRadius=520,drain=.35},
    help={'减速场与范围脉冲，强化射程','近身震荡，降低移速与攻速','520 cm 内降低人物移速 35%','配生机修复达 620 cm，配采集达 680 cm'},
}
C.register{
    key='G',id='gather',name='采集',full='采集模因',badge='icon_essence_purple',initial=1,
    base={gatherRadius=520,gatherEvery=1.5,loads=1},
    hero={handRate=2,handYield=2},enemy={devourRadius=300,biteEvery=1,farmThreat=850},
    help={'520 cm 内每 1.5 秒采 1 木','手采速度与单次产量翻倍','追击采集构筑，吞噬附近活木','配链弧同时采两处，配感能扩大范围'},
}
C.register{
    key='E',id='life',name='生机',badge='icon_wrench_green',
    base={heal=8,healEvery=1,healRadius=450},hero={heal=6,healEvery=1,repairRate=2},enemy={heal=3,healEvery=1},
    help={'每秒为自身与 450 cm 内友方恢复 8','每秒自愈 6，手动维修速度翻倍','每秒自愈 3，建议集中火力','配感能将修复半径扩大至 620 cm'},
}
C.register{
    key='F',id='arc',name='链弧',badge='icon_element_cyan',elite='ram',
    base={shoot=true,hops=2,arcRadius=350,arcDamage=.65},
    hero={splash=10,splashRadius=250},enemy={splash=6,splashRadius=320},
    help={'命中后每跳 350 cm，最多再击 2 敌','普攻或受击时向附近敌人溅射 10','攻击波及 320 cm 内邻近构筑，伤害 6','配疾锋高频，配感能远射减速，配采集双采'},
}

C.register{
    key='O',id='overload',name='过载',badge='icon_hammer_red',elite='sac',
    base={health=1.15},hero={splash=8,splashRadius=180},enemy={health=1.1},
    help={'耐久 +15% · 棘甲挨三击爆刺','近身溅射 8','生命 +10%，爆囊死后 1.2 秒炸裂','疾锋三射挂爆，链弧分爆，生机满血三拍存救急囊'},
}
C.register{
    key='L',id='siphon',name='汲能',badge='wheel_energy_ring',elite='eel',
    base={heal=2,healEvery=1,healRadius=120},hero={heal=3,healEvery=1},enemy={heal=2,healEvery=1},
    help={'每秒修复 2 · 棘甲顶重击减速自修','每秒自愈 3','每秒恢复 2，灯鳗吸附抽速','疾锋截蓄能，链弧传断拍，采集自动护林'},
}
-- 三枚以上同时匹配全部子组合。链弧优先于单次溅射，采集和开火相互独立。
C.reactions={
    {target='base',need='ZO',set={spikes=true}},
    {target='base',need='XO',set={seed=true}},
    {target='base',need='EO',set={reserve=true}},
    {target='base',need='FO',set={split=true}},
    {target='base',need='XL',set={cutCast=true}},
    {target='base',need='ZL',set={riposte=true}},
    {target='base',need='FL',set={relay=true}},
    {target='base',need='GL',set={protect=true}},
    {target='base',need='GC',set={gatherRadius=680}},
    {target='base',need='GF',set={loads=2}},
    {target='base',need='EC',set={healRadius=620}},
    {target='base',need='XC',set={rangeBonus=240,pulse=false,splashRadius=265,splashDamage=.7}},
    {target='base',need='FC',set={rangeBonus=240,pulse=false,chill=1.25}},
    {target='base',need='XFC',set={splashRadius=false,splashDamage=false}},
}
local low={taken=true,interval=true,gatherEvery=true,healEvery=true,cutEvery=true,pulseEvery=true,
    biteEvery=true,shockEvery=true}
function C.resolve(slots,target)
    local e={present={}}
    for _,slot in ipairs(slots) do
        local key=slot.item
        if key and slot.open and not e.present[key] then
            local d=assert(C.byKey[key],'未知模因 '..tostring(key))
            e.present[key]=true
            for name,value in pairs(d[target]) do
                if e[name]~=nil and type(value)=='number' then
                    value=(low[name] and math.min or math.max)(e[name],value)
                end
                e[name]=value
            end
        end
    end
    for _,rule in ipairs(C.reactions) do
        if rule.target==target then
            local match=true
            for i=1,#rule.need do
                if not e.present[rule.need:sub(i,i)] then match=false;break end
            end
            if match then
                for name,value in pairs(rule.set) do e[name]=value end
            end
        end
    end
    if e.gatherRadius then
        e.loads=e.loads or 1
        assert(e.loads>=1 and e.loads%1==0 and e.gatherEvery>0,'采集参数无效')
    end
    return e
end
return C
