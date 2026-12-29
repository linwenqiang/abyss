-- 本局唯一聚集事件。选区和反哺仅消耗本局种子，界面只读快照。
local C={}
local function live(u) return u and u:is_exist() and u:is_alive() end
function C.start(world,t)
    world.tide={done=0,next=t+60,rng=world.seed,spent={}}
end
local function pick(s,n)
    s.rng=s.rng*48271%2147483647
    return 1+s.rng%n
end
local function supply(g)
    local keys,stock='',0
    for _,p in ipairs(g.units) do
        if live(p.u) and p.keys then keys=keys..p.keys:sub(1,1) end
    end
    for _,p in ipairs(g.resources) do
        if p.node.left>0 and p.node.rich then stock=stock+1 end
    end
    return keys,stock
end
function C.step(world,t,spawn,retire)
    local s=world.tide
    if not s or s.done==3 or s.boss then return end
    if not s.core then
        if t<s.next then return end
        local candidates={}
        for _,g in ipairs(world.groups) do
            local keys,stock=supply(g)
            if g.index>1 and not s.spent[g] and keys~='' and stock>0 then candidates[#candidates+1]=g end
        end
        local g=candidates[pick(s,math.max(1,#candidates))] or world.groups[1]
        local u=spawn('core','',g,s.done+1)
        if not u then s.next=t+1;return end
        s.core,s.g,s.due,s.next,s.spent[g]=u,g,t+45,t+135,true
        world.trace('GATHER round=%d zone=%s group=%d due=%.2f',s.done+1,g.name,g.index,s.due)
    end
    s.keys,s.stock=supply(s.g)
    if t<s.due then return end
    local g=s.g
    local boss=spawn('boss',s.keys,g,s.done+1)
    if not boss then return end
    local core=s.core
    s.core,s.boss,world.boss=nil,boss,boss
    retire(core)
    local count=0
    for i=1,2+s.done*2+s.stock*2 do
        local p=g.units[pick(s,math.max(1,#g.units))]
        local j=pick(s,math.max(1,#s.keys))
        if spawn(p and p.id or 'ram',s.keys:sub(j,j),g,s.done+1) then count=count+1 end
    end
    world.trace('HATCH round=%d zone=%s keys=%s stock=%d minions=%d',s.done+1,g.name,s.keys,s.stock,count)
end
function C.kill(world,u,t,grant)
    local s=world.tide
    if not s or not u or u~=s.core and u~=s.boss then return false end
    local denied=u==s.core
    s.done,s.core,s.boss,world.boss=s.done+1,nil,nil,nil
    s.next=math.max(s.next,t)
    local bonus=denied and 0 or 12+4*s.done
    local rare=pick(s,2)==1 and 'L' or 'O'
    grant(rare,bonus,denied)
    world.trace('BREACH done=%d denied=%s bonus=%d rare=%s',s.done,tostring(denied),bonus,rare)
    return s.done==3
end
function C.snapshot(world,t)
    local s=world and world.tide
    if not s or world.closed or not (s.core or s.boss) then return end
    local u=s.core or s.boss
    local p=u:get_point()
    local names={}
    for i=1,#s.keys do names[i]=require('meme').name(s.keys:sub(i,i)) end
    local phase=s.core and ('聚集 %ds'):format(math.max(0,math.ceil(s.due-t))) or '反哺攻营'
    return {id='convergence',name=phase,seconds=math.max(0,math.ceil(s.due-t)),x=p:get_x(),y=p:get_y(),phase='active',direction='',color={255,149,57},
        title=' · '..s.g.name..' · '..phase,
        hint=(#names>0 and table.concat(names,' / ') or '无模因')..(s.core and '  清精英削弱 · 破核免潮' or '  击杀首领夺晶髓')}
end
return C
