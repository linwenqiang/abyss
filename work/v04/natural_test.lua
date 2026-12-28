local R=require 'debug_registry'
local meme=require 'meme'
for _,key in ipairs{'plain','Z','X'} do
    assert(R.apply('game.defaults'));meme.grant('Z')
    assert(R.apply('game.pause',true))
    local hero
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then hero=u end end
    local p=makePt(225,125)
    assert(wall.begin(playerObj,hero,'base'))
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
    assert(key=='X' or #hits>=3,'single wall bypassed: '..key)
    for i,v in ipairs(hits) do
        assert(v.target==w.id and v.actual==18)
        if i>1 then assert(v.time-hits[i-1].time<2.3) end
    end
    if key=='plain' then assert(hits[#hits].lethal and not wall.valid(w))
    else
        assert(AbyssV01Debug.state().alive==0 and wall.valid(w))
        assert(recorded==(key=='Z' and 24 or 15),'missing retaliatory source')
    end
end

-- 同一只巨蝎先接敌，建筑者随后靠近，单纯贴脸不能抢走锁定。
assert(R.apply('game.defaults'));meme.grant('Z')
assert(R.apply('game.pause',true))
local hero,enemy
for _,u in pairs(units) do if u._key==520010 and u:is_alive() then hero=u end end
local site=makePt(225,125)
assert(wall.begin(playerObj,hero,'base') and wall.place(site))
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
assert(d.target==w.id and d.reason=='贴身破障',table.concat({d.target,w.id,d.reason,d.distance},','))
print('PASS contact takes priority even after hero counter')

-- 五只从同一波入口出发，观察整个接敌过程，不直接写怪物坐标。
for _,kind in ipairs({'base','hero'}) do
    assert(R.apply('game.defaults'));meme.grant('Z')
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
                if kind=='hero' and (require('attack_clock').get(u) or {}).victim==h then contact[u:get_id()]=true end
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
    assert(minimum>=151.99 and n>=3,'overlap or stalled formation')
end

-- 1/30 秒采样，移动积分仍由 replay 的模拟时钟推进。
local function separation(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function blows(u)
    local n=0
    for _,pose in ipairs(u._anims) do if pose=='attack1_x' then n=n+1 end end
    return n
end
local record=os.getenv('ABYSS_SIEGE_TRACE')
for _,case in ipairs({'single','corner','queue'}) do
    local n=case=='queue' and 9 or 5
    assert(R.apply('game.defaults'));meme.grant('Z')
    assert(R.apply('game.pause',true))
    assert(R.apply('game.first',n))
    assert(R.apply('build.baseHp',3000))
    assert(R.apply('build.free',true))
    assert(R.apply('build.remote',true))
    for _,u in pairs(units) do if u._key==520010 and u:is_alive() then hero=u end end
    local function place(x,y)
        assert(wall.begin(playerObj,hero,'base') and wall.place(makePt(x,y)))
        step(5)
        assert(wall.at(makePt(x,y)))
    end
    place(225,125)
    if case=='corner' then place(225,275);place(375,275) end
    assert(R.apply('game.now'))
    local pack={}
    for _,u in pairs(units) do
        if u._owner==enemyObj and u:is_alive() then
            u.set_point=function() error('unexpected teleport') end
            pack[#pack+1]=u
        end
    end
    assert(#pack==n)
    local sampling=y3.timer.loop(1/30,function() end)
    local minimum,peak=1e6,0
    local last,stationary,attacks={},{},{}
    local front,reserve,vacancy,assigned,joined
    local function tick(frame)
        step(1/30)
        for i,u in ipairs(pack) do
            if u:is_alive() then
                local a,d=u:get_point(),wall.decision(u)
                for j=1,i-1 do
                    local v=pack[j]
                    if v:is_alive() then minimum=math.min(minimum,separation(a,v:get_point())) end
                end
                if record then
                    local prev=last[u]
                    local dt=prev and movedAt-prev.t or 0
                    print(('SIEGE_FRAME %s,%d,%d,%.9f,%.9f,%.9f,%.9f,%.9f,%s,%d,%d'):format(
                        case,frame,u:get_id(),a:get_x(),a:get_y(),dt,prev and separation(a,prev.a) or 0,
                        dt*u:get_attr('移动速度'),d and d.slot and (d.waiting and 'wait' or 'front') or 'route',
                        d and d.target or -1,blows(u)))
                end
                if last[u] then
                    local delta=separation(a,last[u].a)
                    peak=math.max(peak,delta)
                    assert(delta<=u:get_attr('移动速度')*(movedAt-last[u].t)+.00001)
                end
                last[u]={a=a,t=movedAt}
                if frame==300 then
                    assert(d.slot and separation(a,d.slot)<11,case..u:get_id()..':'..tostring(d.slot and d.slot:get_x())..','..tostring(d.slot and d.slot:get_y()))
                    stationary[u]={a=a,slot=d.slot,wait=d.waiting,seq=blows(u)}
                    if d.waiting and d.target==wall.at(site).id and (not reserve or
                        separation(a,makePt(438,125))<separation(reserve:get_point(),makePt(438,125))) then reserve=u end
                    if d.slot and separation(d.slot,makePt(438,125))<1 then front=u end
                elseif frame>300 and (frame<=600 or u~=reserve) then
                    local fixed=stationary[u]
                    assert(separation(a,fixed.a)<.001 and separation(d.slot,fixed.slot)<.001 and d.waiting==fixed.wait)
                end
                if frame>600 and u==reserve and not d.waiting then
                    assert(separation(vacancy,d.slot)<.001)
                    assigned=assigned or frame
                    if blows(u)>0 then joined=joined or frame end
                end
            end
        end
    end
    for frame=1,600 do tick(frame) end
    for _,u in ipairs(pack) do
        local d=wall.decision(u)
        if d.waiting then assert(blows(u)==0)
        elseif d.target~=0 then
            assert(blows(u)-stationary[u].seq>=4)
            local center=d.target==1 and site or d.target==3 and makePt(375,275) or makePt(225,275)
            assert(math.abs(u:get_facing()-u:get_point():get_angle_with(center))<.001)
            local count=0
            for _,hit in ipairs(wall.hits()) do if hit.source==u:get_id() then count=count+1 end end
            assert(count<=blows(u) and count>=blows(u)-1,'one attack animation per strike plus pending windup')
            attacks[#attacks+1]=u
        end
    end
    assert(#attacks>=(case=='corner' and 4 or 5))
    if case=='queue' then
        assert(front and reserve)
        vacancy=stationary[front].slot
        front:set_hp(0)
        for frame=601,750 do tick(frame) end
        assert(assigned and assigned<=603 and joined and joined<=660)
        print('QUEUE',front:get_id(),reserve:get_id(),(assigned-600)/30,(joined-600)/30)
    end
    sampling:remove()
    assert(peak<=7.00001)
    print('SIEGE',case,#attacks,minimum,peak)
    assert(minimum>=151.99)
end
