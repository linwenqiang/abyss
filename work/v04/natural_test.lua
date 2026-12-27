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
    for i=1,270 do
        step(.1)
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
    else assert(AbyssV01Debug.state().alive==0 and wall.valid(w)) end
end
