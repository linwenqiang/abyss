local R=require 'debug_registry'
local meme=require 'meme'
for _,key in ipairs{'plain','Z','X'} do
    assert(R.apply('game.defaults'))
    assert(R.apply('game.pause',true))
    local hero
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then hero=u end end
    local p=makePt(225,125)
    assert(wall.begin(playerObj,hero,'wall'))
    assert(wall.place(p))
    step(5)
    local w=assert(wall.at(p))
    if key~='plain' then meme.swap(w,key) end
    assert(R.apply('game.now'))
    local enemy,recorded
    for _,v in pairs(units) do
        if v._owner==enemyObj and v:is_alive() then enemy=v end
    end
    for i=1,270 do
        step(.1)
        local d=wall.decision(enemy)
        if d and d.source==w.id then recorded=d.damage end
        if not wall.valid(w) or AbyssV01Debug.state().alive==0 then break end
    end
    local hits=wall.hits()
    print('NATURAL',key,#hits,w.hp,AbyssV01Debug.state().alive)
    assert(#hits>=3,'single wall bypassed: '..key)
    for i,v in ipairs(hits) do
        assert(v.target==w.id and v.actual==18)
        if i>1 then assert(v.time-hits[i-1].time<2.3) end
    end
    if key=='plain' then assert(hits[#hits].lethal and not wall.valid(w))
    else
        assert(AbyssV01Debug.state().alive==0 and wall.valid(w))
        assert(recorded==(key=='Z' and 24 or 12),'missing retaliatory source')
    end
end

-- 同一只巨蝎先接敌，建筑者随后靠近，单纯贴脸不能抢走锁定。
assert(R.apply('game.defaults'))
assert(R.apply('game.pause',true))
local hero,enemy
for _,u in pairs(units) do if u._key==520010 and u:is_alive() then hero=u end end
local site=makePt(225,125)
assert(wall.begin(playerObj,hero,'wall') and wall.place(site))
step(5)
local w=assert(wall.at(site))
meme.swap(w,'Z')
assert(R.apply('game.now'))
for _,u in pairs(units) do if u._owner==enemyObj and u:is_alive() then enemy=u end end
step(4.5)
assert(#wall.hits()==1)
local pos=enemy:get_point()
hero:set_point(makePt(pos:get_x()+95,pos:get_y()))
step(.15)
assert(wall.decision(enemy).target==w.id)
meme.swap(meme.hero,'X',hero)
step(.2)
local d=wall.decision(enemy)
assert(d.target==0 and d.source==0 and d.damage==12)
print('PASS closer hero counter takes focus only after damage')

-- 五只从同一波入口出发，观察整个接敌过程，不直接写怪物坐标。
for _,kind in ipairs({'wall','tower','hero'}) do
    assert(R.apply('game.defaults'))
    assert(R.apply('game.pause',true))
    assert(R.apply('game.first',5))
    local h
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
    if kind~='hero' then
        assert(wall.begin(playerObj,h,kind) and wall.place(site))
        step(5)
        meme.swap(assert(wall.at(site)),'Z')
    end
    assert(R.apply('game.now'))
    local group={}
    for _,u in pairs(units) do if u._owner==enemyObj and u:is_alive() then group[#group+1]=u end end
    assert(#group==5)
    local minimum,contact,advanced=1e6,{},{}
    for tick=1,120 do
        step(.1)
        for i,u in ipairs(group) do
            if u:is_alive() then
                if kind=='hero' and u._target==h then contact[u:get_id()]=true end
                local a=u:get_point()
                local target=kind=='hero' and h:get_point() or site
                if (a:get_x()-target:get_x())^2+(a:get_y()-target:get_y())^2<460^2 then
                    advanced[u]=true
                end
                for j=1,i-1 do
                    if group[j]:is_alive() then
                        local b=group[j]:get_point()
                        minimum=math.min(minimum,math.sqrt((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2))
                    end
                end
            end
        end
        for _,v in ipairs(wall.hits()) do contact[v.source]=true end
    end
    local n=0
    for _ in pairs(contact) do n=n+1 end
    for _,u in ipairs(group) do assert(advanced[u],'rear unit failed to approach '..kind) end
    print('PACK',kind,minimum,n)
    assert(minimum>100 and n>=3,'overlap or stalled formation')
end
