-- 从 work/sboxC3 用 Lua 5.4 执行。只推进游戏时间，断言动作、入账与中断的先后。
package.path=(arg[1] or 'src')..'/?.lua;'..package.path
local function noop() end
local function point(x,y)
    return {get_x=function() return x end,get_y=function() return y end,
        get_angle_with=function(_,q) assert(q:get_x()<x);return 180 end}
end
y3={point={create=point},unit={create_unit=noop}}
log={info=noop}
local stations,balance={},0
package.loaded.wall={sources=noop,stop=noop,move=function() return true end,
    list=function(k) return k=='station' and stations or {} end,
    addWood=function(v) balance=balance+v end,wood=function() return balance end}
local cfg=require 'sandbox'
local g=require 'grove'
local swings,cancels=0,0
local h={stop=noop,is_exist=function() return true end,is_alive=function() return true end,
    get_point=function(self) return self.pos or point(-650,105) end,is_moving=function(self) return self.moving end}
function h:set_facing(y,t) assert(y==180 and t==0);self.faced=true end
function h:play_animation(name,s,a,b,loop,back)
    assert(self.faced and name=='attack1' and s>0 and a==0 and b==-1 and not loop and back)
    swings=swings+1
end
function h:stop_animation(name) assert(name=='attack1');cancels=cancels+1 end
local function step(t) g.step(t,{}, {}) end
g.reset({},h,function(msg) error('unexpected tip '..msg) end)
local n=g.nodes[1]
local texts={}
local widget=setmetatable({set_text=function(_,v) texts[#texts+1]=v end},{__index=function() return noop end})
y3.ui={get_window_width=function() return 1920 end,get_window_height=function() return 1080 end,
    get_ui=function() return {create_child=function() return widget end} end}
y3.game={world_pos_to_camera_pos=function() return 700,500 end}
g.draw(0,{},{})
assert(#texts==3 and texts[1]=='活木 10')
assert(g.pick(point(-765,290))==n and not g.pick(point(-765,340)))
assert(not g.pickBase(point(-765,290)) and g.pickBase(point(-765,105))==n)
assert(not g.pick(point(-765,-55)))
local scale
n.u={remove=noop,is_exist=h.is_exist,set_scale=function(_,v) scale=v end}
assert(g.begin(n,0))
assert(h.faced and n.started==0 and g.progress:find('砍伐') and balance==0)
local card=require 'inspect_card'
local function detail(t) return card(h,'wood',n,{},'harvest',nil,t,h.is_alive) end
assert(detail(0)[8]=='下次 1.5 秒' and detail(0)[5]=='正在砍伐')
step(0);step(1.2);assert(swings==1 and balance==0)
assert(detail(1.25)[5]=='挥斧' and detail(1.25)[8]=='下次 0.3 秒')
assert(g.begin(n,1.3) and n.started==0 and n.swing==1.5 and swings==1)
step(1.5);step(1.5)
assert(balance==1 and n.hitAt==1.5 and n.gain==1)
assert(detail(1.5)[8]=='下次 1.5 秒')
g.draw(1.5,{},{})
assert(texts[5]=='+1 木')
assert(scale<.32)
step(1.64)
assert(scale==.32)
step(2.7);step(3)
assert(swings==2 and balance==2)
step(4.2);h.moving=true;step(4.5)
assert(not g.active and balance==2 and cancels==1)
h.moving=false
assert(g.begin(n,5));step(5);step(6.2)
cfg.wood.seconds=.5
step(6.3);assert(balance==2)
step(6.5);assert(balance==3)
cfg.wood.yield=20
step(6.9);step(7)
assert(balance==10 and n.gain==7 and not g.active)
step(19);assert(n.left==10 and g.begin(n,19))
step(19);step(19.4)
stations[1]={source=1,spec={interval=24}}
step(19.5);assert(not g.active and cancels==2 and balance==10)
step(43.5);assert(balance==11 and g.rate==2.5)
stations={}
g.reset({},h,noop)
n=g.nodes[1]
assert(g.begin(n,44));step(44);step(44.4)
g.stop();step(44.5)
assert(cancels==3 and balance==11)
assert(g.begin(n,45));step(45);step(45.4)
h.pos=point(0,0);step(45.5)
assert(not g.active and cancels==4 and balance==11)
h.pos=nil
local before=balance
h.pos=point(0,0)
assert(g.begin(n,45.51) and not n.started and detail(45.51)[5]=='前往活木' and detail(45.51)[8]=='')
step(45.7);h.pos=nil;step(45.75)
assert(n.started==45.75 and detail(45.75)[8]=='下次 0.5 秒' and balance==before)
g.stop()
cfg.wood.yield=1
for i,speed in ipairs({.5,1,2}) do
    cfg.world.speed=speed
    local t=46+i
    assert(g.begin(n,t))
    for frame=0,math.floor(.5/(speed*.01)) do step(t+frame*.01*speed) end
    assert(balance==11+i)
    g.stop()
end
print('PASS facing, one hit per swing, cancel, retime, depletion, regrowth, station takeover')
assert(n.capacity==10 and n.left==7)
stations[1]={source=1,spec={interval=2}}
cfg.wood.auto,cfg.wood.stock=4,6
step(50);step(52);step(52)
assert(n.left==3 and n.capacity==10 and balance==18)
step(54);step(55);step(65.9)
assert(n.left==0 and n.gain==3 and balance==21 and g.rate==0)
texts={}
g.draw(54,{},{})
assert(texts[1]=='再生 12 秒' and texts[2]=='+3 木')
step(66);step(67.99)
assert(n.left==6 and n.capacity==6 and balance==21 and not n.empty)
step(68);assert(balance==25 and n.left==2)
step(98);assert(balance==27 and n.left==0)
step(198);assert(balance==27 and n.left==6 and n.remaining==2)
print('PASS shared stock, station tail, popup, paused rate, new capacity, no backpay')
local buildings={}
for _,kind in ipairs({'tower','burst','trap'}) do
    buildings[kind]={{kind=kind,x=0,y=0,spec={interval=2,radius=50,damage=1,splash=20,slow=.4}}}
end
package.loaded.wall.list=function(k) return buildings[k] or {} end
local function enemy(x,id)
    return {is_exist=h.is_exist,is_alive=h.is_alive,get_point=function() return point(x,0) end,
        get_id=function() return id end,get_hp=function() return 100 end,set_hp=noop}
end
local a,b=enemy(12,1),enemy(8,2)
g.step(200,{a,b},{[a]={},[b]={}})
for _,list in pairs(buildings) do assert(list[1].target==b) end
step(202)
for _,list in pairs(buildings) do assert(list[1].target==nil) end
print('PASS tower, burst and trap track nearest target')

local B=require 'buildings'
y3.sync={isSingleMode=function() return true end}
y3.point.create=function(x,y,z)
    local p=point(x,y)
    p.z=z or 0
    return p
end
y3.game.world_pos_to_camera_pos=function(p) return p:get_x()+.15*p.z,p:get_y()+.75*p.z end
local dx,dy=B.topOffset(0,0,100)
assert(dx==15 and dy==75)
y3.sync.isSingleMode=function() return false end
dx,dy=B.topOffset(0,0,100)
assert(dx==0 and dy==67.5)
for kind,expected in pairs({wall={3,0},station={9,350},core={9,350},tower={9,650},burst={9,500},trap={4,150}}) do
    local w=B.pose(kind,25,25,90)
    assert(#w.cells==expected[1] and w.spec.radius==expected[2])
end
package.loaded.wall=nil
local wall=require 'wall'
local tower=B.pose('tower',25,25,0)
tower.unit=h
-- 用真实 inspect 和已知布局核对塔顶、空地和相邻建筑优先级。
local built
for i=1,20 do
    local key,val=debug.getupvalue(wall.list,i)
    if key=='built' then built=val;break end
end
built.tower={tower}
assert(wall.inspect(point(25,210))==tower and not wall.inspect(point(125,210)))
assert(wall.inspect(point(95,210))==tower)
local segment=B.pose('wall',525,25,90)
segment.unit=h
built.wall={segment}
assert(wall.inspect(point(525,170))==segment and not wall.inspect(point(580,170)))
segment=B.pose('wall',525,25,0)
segment.unit=h
built.wall={segment}
assert(wall.inspect(point(590,115))==segment and not wall.inspect(point(525,170)))
local core=B.pose('core',25,175,0)
core.unit=h
built.core={core}
assert(wall.inspect(point(25,210))==core)
print('PASS canopy, repeated command, impact, projection, roof, footprint priority and unchanged radii')
