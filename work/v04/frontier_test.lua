package.path='src/?.lua;'..package.path
local tech=require 'research'
local a={balance=30}
a.credit=function(n) a.balance=a.balance+n end
tech.reset(a)
assert(tech.ore==0 and tech.price(6)==30)
local hero={add_attr=function(_,_,v) assert(v==60) end}
local function learn(i) tech.learn(i,hero,1) end
tech.learn(1,hero,0)
assert(a.balance==30 and tech.level[1]==0)
learn(1)
local candidate={hp=10,account=a}
tech.evolve(candidate,1)
assert(not candidate.form and a.balance==28 and tech.level[1]==1 and tech.price(3)==4)
for i=1,3 do learn(i);learn(i) end
assert(tech.ore==0 and a.balance==12 and tech.yield()==3)
local towers={}
for i=1,3 do
 local w={hp=64,maxHp=100,account=a,x=i*150,y=0,slots={{item='F'},{item='X'}},ready=7}
 towers[i]=w
 tech.evolve(w,i)
 tech.evolve(w,1)
 assert(w.form==i and w.slots[1].item=='F' and w.ready==7)
end
assert(tech.ore==0 and towers[1].hp==192 and a.balance==0)
tech.collect(8)
tech.evolve(candidate,2)
assert(not candidate.form and a.balance==0 and tech.ore==8)
tech.exchange();tech.exchange()
assert(a.balance==24 and tech.ore==0)
tech.network(towers,1)
assert(towers[1].linked and towers[1].hp>192 and tech.absorb(towers[1],20)==0)
local e={hops=2,cutCast=true}
tech.amplify(towers[2],e)
assert(e.hops==4 and e.rangeBonus>=400 and e.cutPower==84)
tech.reset({})
assert(tech.ore==0 and tech.level[3]==0)
print('PASS dual currency, three branches, forms, aura, reset')

local C=require 'convergence'
local function fake()
    return {is_alive=function(u) return not u.dead end,is_exist=function() return true end}
end
local mine={node={left=8,rich=true}}
local g={index=3,name='pit',resources={mine},units={{u=fake(),id='ram',keys='Z'},{u=fake(),id='sac',keys='O'}}}
local w={seed=17,trace=function() end,groups={{index=1,units={},resources={}},g}}
local count,rewards=0,0
local function spawn(id,keys)
    if id=='boss' then assert(keys=='O') elseif id~='core' then count=count+1 end
    return fake()
end
C.start(w,0)
C.step(w,59,spawn)
assert(not w.tide.core)
C.step(w,60,spawn)
local old=w.tide.core
assert(w.tide.keys=='ZO' and w.tide.due==105)
g.units[1].u.dead=true
mine.node.left=0
C.step(w,105,spawn,function(u) assert(u==old) end)
assert(w.tide.boss and count==2 and not w.tide.core)
local boss=w.tide.boss
local function grant(k,n) rewards=rewards+n end
C.kill(w,old,106,grant)
C.kill(w,boss,190,grant)
C.kill(w,boss,191,grant)
assert(w.tide.done==1 and rewards==16 and w.tide.next==195)
C.step(w,195,spawn)
assert(w.tide.g.index==1 and w.tide.core)
w.closed=true
assert(not C.snapshot(w,197))
print('PASS supply, depletion, exact cadence, no duplicate rewards, exhausted fallback, closed snapshot')
