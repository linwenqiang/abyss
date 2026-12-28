y3={game={current_game_run_time=function() return 1 end}}
package.path='src/?.lua;'..package.path
local m=require 'meme'
for _,key in ipairs(m.keys) do
    m.reset()
    local w={hp=100,maxHp=100}
    local first=key=='X' and 'G' or 'X'
    local s=m.slots(w)
    m.grant(key)
    m.insert(w,first)
    local stock=m.bag[key]
    w.activeSlot=1
    m.insert(w,key)
    assert(s[1].item==first and s[2].item==key and m.bag[key]==stock-1)
    m.grant('C')
    local before=m.bag.C
    assert(m.insert(w,'C'):find('已满') and m.bag.C==before and s[3].item==nil)
    s[3].open=true
    m.insert(w,'C')
    assert(s[1].item==first and s[2].item==key and s[3].item=='C')
    m.swap(w,'V',nil,1)
    m.insert(w,first)
    assert(s[1].item==first and s[2].item==key and s[3].item=='C')
end
print('PASS first open, locked, full, hole reuse for all registered memes')
