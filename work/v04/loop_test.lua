package.path='src/?.lua;'..package.path
y3={game={current_game_run_time=function() return 0 end}}
local m=require 'meme'
local B=require 'buildings'
assert(B.base and not B.wall and not B.tower and B.actions[1].key=='Q')
assert(m.bag.G==1)
local w={hp=60,maxHp=100}
assert(m.slots(w)[2].open and not w.slots[3].open)
m.swap(w,'Z',nil,1)
m.swap(w,'C',nil,2)
assert(m.has(w,'Z') and m.has(w,'C') and w.hp==120 and m.bag.C==0)
m.swap(w,'X',nil,3)
assert(m.bag.X==1)
m.retire(w)
assert(m.bag.Z==1 and m.bag.C==1 and m.count(w)==0)
