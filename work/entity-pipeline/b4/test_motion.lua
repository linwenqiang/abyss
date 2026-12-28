local m=require 'whale_motion'
for i=0,3 do
    local x,y,yaw=m.cardinal(i)
    assert(yaw==i*90)
    local wall={x=x*900,y=y*900,r=m.block}
    local whale={x=0,y=0,r=m.radius}
    assert(m.move(whale,x*1400,y*1400,{wall})==wall)
    assert(m.distance(wall,whale)>=438 and m.distance(wall,whale)<443)
    local hero={x=0,y=0,r=m.hero}
    assert(m.move(hero,x*1000,y*1000,{whale})==whale)
    assert(m.distance(hero,whale)>=380)
end
assert(m.inCone({x=0,y=0},{x=1150,y=165},1,0))
assert(not m.inCone({x=0,y=0},{x=1150,y=166},1,0))
local x,y,deg=m.aim({x=-380,y=0},{x=0,y=-910})
assert(math.abs(x/y+380/910)<.00001 and deg<0)
print('PASS cardinal sweeps, hero collision and warning boundary')
