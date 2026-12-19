-- Offline command/event test. Run from work/sboxC; optional path to unpacked script directory.
local src=(arg[1] or 'src')..'/'
package.path=src..'?.lua;'..package.path
local function noop() end
local function point(x,y,z)
    return {x=x,y=y,get_x=function() return x end,get_y=function() return y end,
        get_z=function() return z or 0 end,get_angle_with=function(_,q) return math.deg(math.atan(q.y-y,q.x-x)) end}
end
local t,mouse,x,y,keys=0,point(0,0),.57,.5,{}
local timers,actors,events,nodes,grid,users,logs={},{},{},{},{},{},{}
local function schedule(dt,n,f)
    local a={dt=dt,time=t+dt,idx=0,n=n,f=f,remove=function(self) self.dead=true end}
    timers[#timers+1]=a
    return a
end
local function advance(sec)
    for _=1,math.ceil(sec*100) do
        t=t+.01
        for _,u in ipairs(actors) do
            if u.alive and u.dest then
                local dx,dy=u.dest.x-u.p.x,u.dest.y-u.p.y
                local ratio=math.min(1,(u.attrs['移动速度'] or 4.5)/(dx*dx+dy*dy)^.5)
                u.p=point(u.p.x+dx*ratio,u.p.y+dy*ratio)
                if ratio==1 then u.dest=nil end
            end
        end
        for _,a in ipairs(timers) do
            if not a.dead and t+1e-6>=a.time then
                a.idx=a.idx+1
                a.f(a,a.idx)
                a.dead=a.dead or a.idx==a.n
                a.time=a.time+a.dt
            end
        end
    end
end
local function player(i)
    if not users[i] then
        users[i]={get_mouse_pos=function() return mouse end,get_id=function() return i end,
            is_key_pressed=function(_,k) return keys[k] end,handle={},
            set_mouse_click_selection=noop,set_mouse_drag_selection=noop,set_mouse_wheel=noop}
    end
    return users[i]
end
local function emit(k,key,d)
    d=d or {}
    d.player=d.player or player(1)
    local fns=assert(events[k..(key or '')],k..(key or ''))
    for _,fn in ipairs(fns) do fn(nil,d) end
end
local function key(k,up)
    keys[k]=not up
    emit(up and '键盘-抬起' or '键盘-按下',k)
end
local function click(button,p,u,swallow)
    mouse=p
    emit('鼠标-按下',button,{pointing_world_pos=p,is_click_swallowed_by_ui=swallow})
    if u then emit('鼠标-按下单位',button,{unit=u}) end
end
local function actor(owner,id,p,yaw)
    local u={owner=owner,id=id,p=p,yaw=yaw,alive=true,exists=true,uid=#actors+1,
        attrs={['移动速度']=2.1,['攻击范围']=1.1},handle={api_hide_head_bar=noop,api_set_unit_is_mini_map_show=noop,api_set_hp_bar_visible=noop}}
    actors[u.uid]=u
    function u:get_id() return self.uid end
    function u:get_point() return self.p end
    function u:set_point(p) self.p=p end
    function u:is_exist() return self.exists end
    function u:is_alive() return self.alive end
    function u:is_moving() return self.dest~=nil end
    function u:is_casting() return false end
    function u:is_enemy(v) return self.owner~=v.owner end
    function u:get_attr(k) return self.attrs[k] or 0 end
    function u:set_attr(k,v) self.attrs[k]=v end
    function u:get_hp() return self.hp end
    function u:set_hp(v) self.hp=v end
    function u:set_scale(s) self.scale=s end
    function u:get_scale() return self.scale end
    function u:set_facing(v) self.yaw=v end
    function u:get_facing() return self.yaw end
    function u:attack_target(v) self.target,self.dest=v,nil end
    function u:move_to_pos(p) self.target,self.dest=nil,p end
    function u:stop() self.target,self.dest=nil,nil end
    function u:remove() self.exists,self.alive=false,false end
    function u:kill_by(v) self.alive=false;emit('单位-死亡',nil,{unit=self,killer=v}) end
    function u:get_icon() return 231 end
    function u:get_name() return 'test' end
    for _,k in ipairs{'set_name_show_type','set_alert_range','add_state','remove_state','set_outlined_color','set_outline_visible',
        'replace_model','set_collision_radius','set_unit_scale','remove_ability_by_key','set_name'} do u[k]=noop end
    return u
end
local function node(parent,kind)
    local n={parent=parent,kind=kind,events={},visible=true}
    nodes[#nodes+1]=n
    function n:add_local_event(k,f) self.events[k]=f end
    n.add_fast_event=n.add_local_event
    function n:set_text(v) self.text=v end
    function n:set_visible(v) self.visible=v end
    function n:set_pos(a,b) self.x,self.y=a,b end
    function n:set_ui_size(a,b) self.w,self.h=a,b end
    function n:set_intercepts_operations(v) self.hot=v end
    function n:set_z_order(v) self.z=v end
    n.create_child=node
    for _,k in ipairs{'set_anchor','set_text_alignment','set_font_size','set_text_color','set_image','set_image_color','set_ui_9_enable','set_widget_relative_scale'} do n[k]=noop end
    return n
end
local function cell(p) return math.floor(p.x/50)..':'..math.floor(p.y/50) end
local function pos() return point(0,0) end
log={info=function(s) logs[#logs+1]=s; if s:find('ERROR') or arg[2] then print(s) end end}
GameAPI={get_local_role_ui_x_per=function() return x end,get_local_role_ui_y_per=function() return y end,
    set_global_visibility_of_billboard=noop,open_background_music=noop,open_battle_music=noop,get_local_player_camera_focus=pos}
y3={config={sync={},log={}},sync={isSingleMode=function() return true end},
    timer={wait=function(dt,f) return schedule(dt,1,f) end,loop=function(dt,f) return schedule(dt,-1,f) end,count_loop=schedule},
    game={event=function(_,k,key,fn)
        if not fn then fn,key=key,'' end
        local list=events[k..key] or {}
        list[#list+1]=fn;events[k..key]=list
    end,current_game_run_time=function() return t end,world_pos_to_camera_pos=function(p) return 960+p.x/3,540+p.y/3 end,
    set_globale_view=noop,toggle_day_night_time=noop,set_object_color=noop,set_game_speed=noop},
    point={create=point,get_by_handle=function(p) return p end},player=player,unit={create_unit=actor},
    ground={get_collision=function(p) return grid[cell(p)] and 1 or 0 end,set_collision=function(p,on) grid[cell(p)]=on or nil end},
    camera=setmetatable({get_by_res_id=function() return {apply=noop} end},{__index=function() return noop end}),
    area={create_rectangle_area=noop},
    ui={set_window_mode=noop,get_window_width=function() return 1920 end,get_window_height=function() return 1080 end,
        get_ui=function(_,path) return node(nil,path) end,set_prefab_ui_visible=noop}}
package.loaded.y3=y3
script_path='independent/?.lua'
io.open=function() return nil,'no files in offline test',2 end
dofile(src..'main.lua')
emit('游戏-初始化')
advance(1.8)
local wall=require 'wall'
local grove=require 'grove'
local lab=require 'lab'
local cfg=require 'sandbox'
local function hero()
    for _,u in ipairs(actors) do if u.id==520010 and u.exists then return u end end
end
local function enemies()
    local list={}
    for _,u in ipairs(actors) do if u.owner==player(31) and u.alive then list[#list+1]=u end end
    return table.unpack(list)
end
for _,msg in ipairs(logs) do assert(not msg:find('ERROR'),msg) end
assert(hero() and #grove.nodes==3 and wall.wood()==5,'boot')
assert(not lab.open)
local function countLabels()
    local count=0
    for _,v in ipairs(nodes) do
        if v.visible and v.z==38 and v.text and v.text:find('巨蝎') then count=count+1 end
    end
    return count
end
local initialProjection=y3.game.world_pos_to_camera_pos
y3.game.world_pos_to_camera_pos=function(p)
    if p.y~=-120 or p.x~=1050 then return -1,500 end
    return 960,500
end
key('SPACE');advance(.5)
assert(countLabels()==1)
key('R');advance(.4)
assert(countLabels()==0,'stale label from isolated third enemy after R')
y3.game.world_pos_to_camera_pos=function(p)
    if (p.y~=-120 and p.y~=105) or p.x~=1050 then return -1,500 end
    return 960,500
end
key('SPACE');advance(.5)
assert(countLabels()==2)
key('R');advance(.4)
assert(countLabels()==0,'sparse enemy label between first and third after R')
print('PASS no stale labels or missing-node crash with offscreen enemies')
y3.game.world_pos_to_camera_pos=initialProjection
click('RIGHT',grove.nodes[1].p)
advance(2.7)
assert(grove.active and wall.wood()>=6,'hand gathering')
key('B'); key('Q');advance(.12)
assert(not grove.active and wall.kind()=='wall')
local before=wall.wood()
keys.LSHIFT=true
click('LEFT',point(25,25));advance(.1)
click('LEFT',point(25,175));advance(.1)
keys.LSHIFT=false
assert(wall.queueCount()==2 and wall.wood()==before-2,'Shift+queue')
advance(9)
assert(wall.count()==2 and wall.queueCount()==0)
print('PASS main.boot -> right gather -> B Q + Shift -> two walls')
key('R');advance(.3)
assert(not next(grid) and wall.wood()==5 and #grove.nodes==3)
key('F8');advance(.15)
assert(lab.open)
local function labClick(a,b)
    local root
    for _,n in ipairs(nodes) do if n.z==110 and n.visible and n.w and math.abs(n.w/564-n.h/566)<.001 then root=n end end
    assert(root,'lab root')
    local k=root.w/564
    x,y=(root.x+k*a)/1920,(root.y+(566-b)*k)/1080
    for _,n in ipairs(nodes) do
        if n.parent==root and n.hot and n.visible and math.abs(n.x-k*a)<n.w/2 and math.abs(n.y-k*(566-b))<n.h/2 then
            local ev=n.events
            ev['鼠标-移入']()
            click('LEFT',point(-765,105),nil,false)
            ev['左键-按下']();advance(.04)
            ev['左键-抬起']()
            ev['左键-点击']()
            ev['鼠标-移出']()
            advance(.15)
            return
        end
    end
    error('lab miss '..a..' '..b)
end
labClick(126,73)
labClick(475,268)
assert(cfg.hero.attack==49 and hero():get_attr('物理攻击')==49,'hero attack')
labClick(148,447)
local a,b=enemies()
assert(a and b and not hero().dest and not grove.active)
key('F8');x,y=.57,.5;advance(.15)
assert(not lab.open)
print('PASS R, F8 edit, spawn, control panel blocks scene click')
local function damage(src,dst)
    local amount=10
    emit('单位-受到伤害时',nil,{source_unit=src,target_unit=dst,damage=amount,damage_instance={set_damage=function(_,n) amount=n end}})
    return amount
end
click('RIGHT',a.p,a);advance(.04)
assert(hero().target==a)
click('RIGHT',b.p,b)
assert(damage(hero(),a)==0,'old swing during switch')
advance(.05)
assert(hero().target==b and damage(hero(),a)==0,'switch')
hero().p=point(b.p.x-80,b.p.y)
assert(damage(hero(),b)>0,'new swing')
click('RIGHT',a.p,a,true);advance(.05)
assert(hero().target==b,'swallowed click')
key('R');advance(.5)
assert(not enemies() and #grove.nodes==3 and wall.wood()==5 and not hero().target)
for _,msg in ipairs(logs) do assert(not msg:find('ERROR'),msg) end
print('PASS two live targets, stale hit, swallowed native event, R clears state')
local function activeCount() return select('#',enemies()) end
key('F7');advance(.2);key('F7');advance(.3)
for _,msg in ipairs(logs) do assert(not msg:find('ERROR'),msg) end
print('PASS F7 render')
key('F8');advance(.2)
labClick(438,73)
labClick(525,116)
labClick(475,190)
labClick(475,190)
assert(cfg.wave.delay==2)
key('SPACE')
labClick(472,447)
advance(2.25)
assert(activeCount()==0,'first wave must pause')
labClick(472,447)
advance(2.25)
local stale=enemies()
assert(stale)
labClick(250,447)
assert(activeCount()==0)
assert(damage(stale,hero())==0,'delayed damage after clear')
cfg.wave.auto,cfg.wave.period,cfg.wave.count=1,3,12
key('R');advance(.3)
labClick(148,447)
advance(6.5)
assert(activeCount()==24)
local old=enemies()
old:kill_by(hero())
advance(3.4)
assert(activeCount()==24,'auto retries on full')
labClick(250,447)
advance(4)
assert(activeCount()==0)
print('PASS first-wave pause, stale event after clear, full cap retry, auto wave clear')
cfg.wave.auto,cfg.wave.period,cfg.wave.count,cfg.wave.delay,cfg.wave.dir=0,35,3,0,1
key('R');advance(.3)
key('B');key('Q');advance(.15)
local function checkSpawn(a,b)
    local dx,dy=wall.spawnOffset(hero())
    assert(dx+hero().p.x==a and dy+hero().p.y==b,'spawn offset')
    local found
    for _,n in ipairs(nodes) do
        if n.visible and n.text=='▼ 来敌' then
            assert(n.x==960+a/3 and n.y==540+b/3,'preview direction')
            found=true
        end
    end
    assert(found)
end
checkSpawn(1050,105)
labClick(438,73);labClick(475,346)
assert(cfg.wave.dir==2)
checkSpawn(-260,1380)
key('F8');x,y=.57,.5;advance(.25)
key('SPACE');advance(.15)
local north=enemies()
assert(north.p.x==-260 and north.p.y==1380)
print('PASS preview direction changed live from east to north, first spawn matches arrow')
key('B');key('R');advance(.3)
cfg.world.instant=1
key('B');key('Q');advance(.15)
click('LEFT',point(-275,725));advance(.25)
assert(wall.count()==1)
key('B');key('SPACE');advance(.4)
local blocked=enemies()
click('RIGHT',blocked.p,blocked);advance(.1)
assert(not wall.lineClear(hero().p,blocked.p))
assert(damage(hero(),blocked)==0 and damage(blocked,hero())==0,'through wall damage')
key('R');advance(.3);assert(not next(grid))
print('PASS wall blocks damage both ways, R restores ground')
cfg.world.instant=0;cfg.wave.dir=3;key('R');advance(.25)
key('B');key('Q');advance(.15)
checkSpawn(1050,105)
key('SPACE');advance(.25)
local east=enemies()
assert(east.p.x==1050 and east.p.y==105)
checkSpawn(-260,1380)
key('F8');advance(.25);labClick(250,447)
key('F8');advance(.2)
checkSpawn(-260,1380)
key('SPACE');advance(.1)
local nextEnemy=enemies()
assert(nextEnemy.p.x==-260 and nextEnemy.p.y==1380)
print('PASS alternating preview after F8 clear, actual spawn agrees')
click('LEFT',point(25,25));advance(.11)
assert(wall.queueCount()==1)
hero():kill_by(nextEnemy)
advance(.35)
assert(wall.queueCount()==0 and wall.wood()==5 and not next(grid))
key('R');advance(.35)
assert(activeCount()==0 and wall.wood()==5 and not next(grid) and hero().alive)
print('PASS hero death mid-build releases reservations and R resets')
local project=y3.game.world_pos_to_camera_pos
y3.game.world_pos_to_camera_pos=function(p)
    if p.x<0 then return -1,500 end
    return 960,500
end
key('SPACE');advance(.5)
assert(countLabels()>0)
key('F8');advance(.25);labClick(250,447);advance(.4)
assert(countLabels()==0)
print('PASS enemy labels hidden after clearing with west grove offscreen')
y3.game.world_pos_to_camera_pos=project
for _,msg in ipairs(logs) do assert(not msg:find('ERROR'),msg) end
