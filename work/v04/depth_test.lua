package.path='src/?.lua;'..package.path
local C=require 'meme_catalog'
local function effect(keys)
    local slots={}
    for key in keys:gmatch('.') do slots[#slots+1]={open=true,item=key} end
    return C.resolve(slots,'base')
end
for pair,flag in pairs{ZO='spikes',XO='seed',EO='reserve',FO='split',XL='cutCast',ZL='riposte',FL='relay',GL='protect'} do
    assert(effect(pair)[flag] and effect(pair:reverse())[flag])
    assert(not effect(pair:sub(1,1))[flag])
end

local clock=0
local function pt(x,y)
    return {get_x=function()return x end,get_y=function()return y end,
        get_angle_with=function(_,p)return math.deg(math.atan(p:get_y()-y,p:get_x()-x)) end}
end
log={info=function()end}
y3={point={create=pt},game={current_game_run_time=function()return clock end}}
package.loaded.wall={enemySpace=function() return true end}
local D,tide,meme,skills=require 'depth',require 'tide',require 'meme',require 'boss_skills'
local events={}
D.onSignal=function(name,u,t,finish,state)
    assert(finish>t and u and state)
    events[name]=(events[name] or 0)+1
end
local function unit(id,x,y)
    local k=tide.create(id)
    local u={p=pt(x or 220,y or 0),hp=k.hp,states={},yaw=180}
    function u:is_alive()return self.hp>0 end
    function u:is_exist()return true end
    function u:get_point()return self.p end
    function u:set_point(p) self.p=p end
    function u:mover_line(d)
        local a=math.rad(d.angle)
        self.p=y3.point.create(self.p:get_x()+math.cos(a)*d.distance,self.p:get_y()+math.sin(a)*d.distance)
    end
    function u:get_hp()return self.hp end
    function u:get_attr()return k.hp end
    function u:set_hp(h) self.hp=h end
    function u:set_facing(yaw)self.yaw=yaw end
    function u:get_facing()return self.yaw end
    function u:add_state(s) assert(not self.states[s]);self.states[s]=true end
    function u:remove_state(s) assert(self.states[s]);self.states[s]=nil end
    function u:set_attr(key,v) self[key]=v end
    for _,f in ipairs{'stop','replace_model','set_scale','set_blood_bar_type','play_animation'} do u[f]=function()end end
    tide.attach(u,k,0)
    return u,k
end
local function base(keys)
    local w={x=0,y=0,hp=100,maxHp=100,unit=unit('fin',0)}
    for i=1,#keys do meme.slots(w)[i].item=keys:sub(i,i) end
    return w
end
local function tick(t,w,units)
    clock=t
    D.tick(t,{w},units,function(v,u,n) v.hp=v.hp-n end,function()return true end)
end
local z=base('Z')
local f,k=unit('fin')
D.direct(z,f,1,{f},false)
assert(k.stunned==2.5 and f.p:get_x()==400)
tick(2.5,z,{f});assert(not k.stunned)
local r,rk=unit('ram')
assert(D.factor(r,pt(0,0),0)==.5 and D.factor(r,pt(450,0),0)==1)
tick(0,z,{r});assert(rk.cast and rk.cast.due==1.5)
tick(1.5,z,{r});assert(z.hp==100 and rk.exposed==4.5 and D.factor(r,pt(0,0),2)==2)
local empty=base('')
r,rk=unit('ram')
tick(0,empty,{r});tick(1.5,empty,{r});assert(empty.hp==0)
r,rk=unit('ram')
tick(0,z,{r});D.hit(r,.3,12,effect('XL'),z.unit);assert(not rk.cast and rk.stunned)
for _,keys in ipairs{'XC','FL','XL','X'} do
    local w=base(keys)
    local b,bk=unit('bell',485)
    tick(0,w,{b});assert(w.slowUntil==3 and bk.cast)
    D.hit(b,.2,10,effect(keys),w.unit)
    for i=1,4 do tick(i*.5,w,{b}) end
    if keys=='X' then assert(b.hp==105 and w.hp==61)
    else assert(b.hp==67 and w.hp==100 and not bk.cast) end
end
assert(tide.pick(2,5).id=='sac' and tide.pick(3,7).id=='eel')
for _,key in ipairs{'O','L'} do
    local elite=tide.elite(key)
    meme.drop(elite);meme.drop(elite)
    assert(meme.bag[key]==1)
end
local ui,tips=require 'ui_v4',require 'tooltip'
local plate=base('')
meme.turnPage()
for i,key in ipairs{'O','L'} do
    local r=ui.inventory[i]
    local entry=tips.read(r[1]+50,941-r[2]-17,1672,plate)
    assert(entry[1]:find(meme.name(key)) and entry[5]:find('疾锋'))
    assert(ui.atlas[meme.badges[key]])
    meme.swap(plate,key,nil,i)
    assert(meme.bag[key]==0)
    for _,s in ipairs(ui.sockets) do
        if s.v4_index==i then
            local lines=tips.read(s.center[1]+1,941-s.center[2],1672,plate)
            assert(lines[1]:find(meme.name(key)) and lines[6]:find('生效中'))
        end
    end
end
assert(meme.pageKey(3)==nil and meme.pages()==2)
local w=base('G')
w.harvesting=true
local eel,ek=unit('eel')
eel.hp=70
tick(0,w,{eel});tick(1,w,{eel})
assert(ek.cast and eel.hp==80 and w.hp==94 and w.slowUntil>1)
w.harvesting=nil;tick(1.1,w,{eel});assert(not ek.cast)
local boss,bk=unit('boss',300)
local b=bk.encounter
local calls={}
local function summon(n,id,p) calls[id]=(calls[id] or 0)+n;assert(p.x==300) end
local function cast(t) skills.tick(b,t,z,summon,function(u,a)
    assert(a.shape=='line');D.parry(u,z,t)
end,tide) end
cast(4);assert(b.due==5.5)
cast(5.5);assert(bk.exposed==8.5)
tick(8.5,z,{boss});cast(8.5)
assert(b.energy==90 and b.due==12)
D.hit(boss,9,15,effect('XL'),z.unit);assert(b.energy==33)
D.hit(boss,10,33,effect('X'),z.unit);assert(not b.area and bk.stunned==12.5)
tick(12.5,z,{boss});boss.hp=390;cast(13);cast(13.1)
assert(calls.fin==4 and calls.sac==1 and b.area.shape=='fan')
local sac=unit('sac',100)
local other=unit('ram',350)
D.fuse(sac,14)
local warning
D.warnings(14.5,function(p,label) warning=label end)
assert(warning=='爆囊 0.7 秒')
tick(15.19,z,{other,boss});assert(other.hp==210 and z.hp==100)
tick(15.2,z,{other,boss});assert(other.hp==124 and z.hp==38 and bk.armor==2 and other.p:get_x()==550)
local spike=base('ZO')
local foe=unit('ram')
for i=1,3 do D.direct(spike,foe,i,{foe},false) end
assert(foe.hp==162)
local seed=base('XO')
for i=1,3 do D.shot(seed,{foe.p},i,effect('XO'));assert(D.pending()==(i==3)) end
tick(4.2,seed,{foe});assert(foe.hp==108 and seed.hp==100)
local life=base('EO')
for i=1,6 do D.store(life,effect('EO')) end
life.hp=5;D.save(life);assert(life.hp==50 and not life.rescue)
local old=events.fuse
D.shot(seed,{pt(0,0),pt(100,0),pt(200,0),pt(300,0)},1,effect('FO'))
assert(events.fuse==old+3)
local guard=base('ZL');guard.hp=60
D.direct(guard,foe,2,{foe},true);assert(guard.hp==80 and tide.get(foe).delayed)
assert(D.guard({base('GL')},foe.p,foe,1) and foe.hp==96)
assert(not D.guard({base('G')},foe.p,foe,1))
for _,name in ipairs{'charge','parry','expose','fuse'} do assert(events[name]) end
tide.reset();assert(not D.pending() and not tide.boss)
print('PASS B1-B10, eight reactions, thresholds, signal hooks, reset')
