-- Same opening and same point of contact test, independently moving all pursuers every 40ms.
-- Use data-table speed and range; no native separation or windup. Hit events are generated here.
advance(1.45)
h=units[1]
local results={}
local function run(n,kind)
    reset()
    assert(view.stage=='ready')
    pressKey('KEY_'..n)
    assert(view.info.total==n)
    assert(require('tune').delay()==0)
    advance(35)
    assert(#monsters()==0 and view.stage=='ready')
    if kind~='open' then
        pressKey('B')
        pressKey('Q')
        if kind=='horizontal' then pressKey('T') end
        for i,t in ipairs({0,150,-150,300,-300}) do
            local x=325+(kind=='horizontal' and t or 0)
            local y=(kind=='off' and 925 or 125)+(kind~='horizontal' and t or 0)
            assert(view.build=='preview' and wall.yaw()==(kind=='horizontal' and 0 or 90))
            place(x,y)
            arrive()
            advance(2.25)
            assert(wall.count()==i and wall.wood()==5-i)
        end
        assert(not view.build)
        assert(has('◇ 起点'))
        right(-260,105)
        drive(h,6)
        assert(at(h.pos,-260,105),h.pos:get_x())
    end
    pressKey('S')
    assert(view.stage=='ready' and #monsters()==0)
    local enter=now
    key('SPACE')
    advance(.01)
    local group=monsters()
    assert(#group==n)
    local strikes,paths={},{}
    for i,u in ipairs(group) do paths[i]=0 end
    local first,down
    for step=1,1200 do
        for i,u in ipairs(group) do
            local p=u.cmd=='move' and u.dest or u.cmd==h and h.pos
            if p and h.hp>0 then
                local a=u.pos
                local len=dist(a,p)
                if u.cmd==h and len<=110 then
                    if not strikes[i] or now-strikes[i]>=1.35 then
                        assert(before(u,h)==nil)
                        strikes[i]=now
                        first=first or now
                        hit(u,h)
                        if h.hp<=0 then down=now;die(h) end
                    end
                elseif len>0 then
                    local d=math.min(len,210*.04)
                    local q=P(a:get_x()+(p:get_x()-a:get_x())*d/len,a:get_y()+(p:get_y()-a:get_y())*d/len)
                    assert(wall.lineClear(a,q),'wall crossing')
                    paths[i]=paths[i]+d
                    u.pos=d==len and p or q
                end
            end
        end
        advance(.04)
        if h.hp<=0 then break end
    end
    assert(first and view.stage=='lose' and #strikes==n)
    print(('TRIAL n=%d mode=%s first=%.2f down=%.2f lengths=%s'):format(n,kind,first-enter,down-enter,table.concat(paths,',')))
    assert(has('首次受击') and has('累计回血'))
    return {first=first-enter,down=down-enter}
end
for _,n in ipairs({1,2,3,4,5}) do
    local open=run(n,'open')
    local off=run(n,'off')
    local v=run(n,'vertical')
    local a=run(n,'horizontal')
    assert(math.abs(off.first-open.first)<.2)
    assert(v.first>open.first+.3 and v.first>a.first+.1)
    if n<=3 then assert(v.down>open.down+.2) end
end
assert(#errors==0 and bad==0)
print('PASS twenty matched encounters; no player movement after return; 210cm/s; synthetic contact damage only')


