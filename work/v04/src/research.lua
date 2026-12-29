-- 单局研究与升阶
local R={names={'工程力学','原质增幅','深渊拓荒'},forms={'重垒堡垒','高能棱塔','共鸣中枢'},
    colors={{171,245,106},{65,211,255},{255,177,48}},revision=0}
function R.reset(a)
    R.account,R.level,R.ore,R.open=a,{0,0,0},0,false
    R.revision=R.revision+1
end
R.reset()
function R.collect(n) R.ore=R.ore+n end
function R.yield() return R.level[3]==2 and 3 or 2 end
function R.price(i)
    local n=require('meme_catalog').price[i]
    return R.level[1]>0 and math.floor(n*.75) or n
end
function R.learn(i,hero)
    local level=R.level[i]
    if not level or level==2 then return '已完成研究' end
    local a=R.account
    if not a or a.balance<4 or R.ore<level*4 then return '需要 4 活木'..(level==1 and '、4 晶髓' or '') end
    a.credit(-4,R.names[i])
    R.ore,R.level[i],R.revision=R.ore-level*4,level+1,R.revision+1
    if i==3 and level==0 then hero:add_attr('移动速度',60,'增益') end
    return R.names[i]..(level==1 and ' · 解锁'..R.forms[i] or ' · 初研完成')
end
function R.evolve(w,i)
    if not w or w.account~=R.account or w.hp<=0 or w.job then return '请选择空闲构筑' end
    if w.form then return '已升阶 · '..R.forms[w.form] end
    if R.level[i]~=2 then return '请先完成'..R.names[i] end
    if R.ore<4 then return '需要 4 晶髓' end
    R.ore,w.form=R.ore-4,i
    if i==1 then w.hp,w.maxHp=w.hp*3,w.maxHp*3 end
    if w.unit then
        w.unit:set_name(R.forms[i])
        w.unit:set_outlined_color(table.unpack(R.colors[i]))
        w.unit:set_outline_visible(true)
        w.unit:replace_model(134293110+i)
        require('wall').invalidateTarget(w)
    end
    return '升阶 · '..R.forms[i]
end
function R.amplify(w,e)
    if w.form==2 then
        e.shoot,e.cutCast,e.rangeBonus=true,true,(e.rangeBonus or 0)+480
    end
    local n=0
    for _,s in ipairs(w.slots or {}) do if s.item then n=n+1 end end
    if n>=2 and R.level[2]>0 then
        if e.hops then e.hops=e.hops+R.level[2] end
        if e.seed or e.split then e.blast=285 end
        if e.splashRadius then e.splashRadius=e.splashRadius+85 end
        if e.cutCast and R.level[2]==2 then e.cutPower=84 end
    end
end
function R.network(parts,t)
    for _,w in ipairs(parts) do
        local linked,adjacent=false,false
        for _,v in ipairs(parts) do
            if v~=w and v.hp>0 then
                local d=(v.x-w.x)^2+(v.y-w.y)^2
                adjacent=adjacent or d<=540^2
                linked=linked or v.form==3 and d<=760^2
            end
        end
        w.linked=linked
        if linked and w.hp>0 and t>=(w.repairAt or 0) then
            w.hp,w.repairAt=math.min(w.hp+6,w.maxHp),t+1
        end
        if adjacent and R.level[1]==2 then
            if t>=(w.shieldAt or 0) then w.shield,w.shieldAt=30,t+10 end
        else w.shield=nil end
    end
end
function R.absorb(w,n)
    n=n*(w.form==1 and .55 or 1)*(w.linked and .8 or 1)
    local spent=math.min(w.shield or 0,n)
    w.shield=(w.shield or 0)-spent
    return n-spent
end
return R
