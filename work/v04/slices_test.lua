local data=require 'ui_v4'
local art=data.atlas
local meme=require 'meme'
local health=require 'structure_health'
local keys={}
GameAPI.set_layout_clipping_enable=function(_,_,enabled) assert(enabled) end
local paint,blocked=fieldHud(playerObj,function(k) keys[#keys+1]=k end)
local function show(kind)
    local asset=kind and {kind=kind,hp=22,maxHp=100,spec=B[kind],state='完工',socket='Z'}
    paint('prep','idle',kind or 'hero',121,0,false,false,false,0,nil,2,0,nil,false,nil,nil,
        {heroMax=320,asset=asset,woodStock=4})
end
local function visible(n)
    return n._vis and (not n._parent or visible(n._parent))
end
local function find(name)
    for _,n in pairs(uiPool) do
        if visible(n) and n._img==art[name].id then return n end
    end
    error('missing '..name)
end
local function emit(state)
    for _,n in pairs(uiPool) do
        if visible(n) and n._img and n._img>=134291000 and n._img<=134291039 then
            local x,y=n._x,n._y
            local parent=n._parent
            while parent and parent._parent do
                x,y=x+parent._x,y+parent._y
                parent=parent._parent
            end
            print('DRAW',state,n._img,x,y,n._w,n._h,n._intercept)
        end
    end
end
show()
emit('hero')
for _,a in ipairs(B.actions) do
    if a.kind then
        local n=find(a.art)
        assert(n._intercept)
        n._events['fast:左键-按下']()
        assert(keys[#keys]==a.key)
        n._events['鼠标-移入']()
        assert(not find('slot_hover_highlight')._intercept)
        n._events['左键-按下']()
        assert(not find('slot_selected_cyan')._intercept)
    end
end
assert(table.concat(keys)=='Q')
show('base')
emit('wall')
for _,name in ipairs({'action_repair','action_dismantle'}) do
    find(name)._events['fast:左键-按下']()
end
assert(table.concat(keys)=='QRD')
assert(find('portrait_wall'))
for _,n in pairs(uiPool) do assert(not visible(n) or n._img~=art.action_build_tower.id) end
step(.1)
for line in io.lines(arg[7]) do
    local x,y,expected=line:match('(%S+) (%S+) (%S+)')
    mouseUi.x,mouseUi.y=tonumber(x),tonumber(y)
    local hit,socket=blocked()
    assert((socket or (hit and -1 or 0))==tonumber(expected),line..' got '..tostring(socket or hit))
end
local w={x=0,y=0,hp=70,maxHp=100,socket='Z'}
health.draw(playerObj,{w},nil,1,.05)
assert(find('hp_fill_green'))
w.hp=22
w.job={action='维修',work=.8,duration=40,ticks=16}
health.draw(playerObj,{w},nil,1.05,.05)
for _,name in ipairs({'hp_fill_red','hp_damage_tail','hp_danger_corner','icon_wrench_green','meme_thorn_amber'}) do
    assert(not find(name)._intercept)
end
local fill=find('progress_repair_fill')
assert(math.abs(fill._parent._w/fill._w-.4)<1e-6)
w.job.action='拆除'
health.draw(playerObj,{w},nil,1.1,.05)
assert(find('progress_dismantle_stripe') and find('icon_hammer_red'))
health.hide()
assert(not visible(fill))
local badges={}
for i,k in ipairs({'Z','X','C','G','O','L'}) do
    meme.slots(w)[i]={open=true,item=k}
    badges[art[meme.badges[k]].id]=true
end
w.job=nil
health.draw(playerObj,{w},nil,1.2,.05)
local positions={}
for _,n in pairs(uiPool) do
    if visible(n) and n.v4image and badges[n.v4image._img] then
        for _,v in ipairs(positions) do
            assert(math.abs(n._x-v._x)>=n._w or math.abs(n._y-v._y)>=n._h)
        end
        positions[#positions+1]=n
    end
end
assert(#positions==6)

-- 推镜和移动实体重叠时，相对于世界锚点的位置保持不变。
w.job=nil
local mover={is_exist=function()return true end,is_alive=function()return true end,get_point=function()return makePt(10,10)end}
local dx,dy=0,0
y3.game.world_pos_to_camera_pos=function(p)
    return 450+dx,350+dy+(p:get_x()==10 and 40 or 0)
end
health.draw(playerObj,{w},nil,2,.05)
local bar=find('hp_track')._parent
local x,y=bar._x,bar._y
health.draw(playerObj,{w},nil,2.1,.05,{mover})
assert(bar._x==x and bar._y==y)
dx,dy=90,60
health.draw(playerObj,{w},nil,2.2,.05,{mover})
assert(math.abs(bar._x-x-90*1080/y3.ui.get_window_height())<.001)
assert(math.abs(bar._y-y-60*1080/y3.ui.get_window_height())<.001)

do
    local tips=require 'tooltip'
    local geometry=require 'battle_layout'
    local width=1672
    for i,r in ipairs(data.inventory) do
        local k=meme.keys[i]
        local x,y=r[1]+50,941-r[2]-17
        local lines=assert(tips.read(x,y,width))
        assert(#lines==6 and lines[1]:find(meme.name(k)) and lines[1]:find(k))
        for _,j in ipairs({2,3,4,5}) do assert(lines[j]:find('【')) end
    end
    for _,s in ipairs(data.sockets) do
        local function read(w) return tips.read(s.center[1]+1,941-s.center[2],width,w) end
        local w={}
        if s.v4_index<=2 then
            assert(read(w)[1]=='空模因槽')
            meme.slots(w)[s.v4_index].item='F'
            assert(read(w)[6]:find('点击拔出'))
            assert(tips.read(s.center[1]+1,941-s.center[2],width,w,nil,nil,'生机')[6]:find('换入生机'))
            w.enemy=true
            assert(tips.read(1033,30,width,w)[6]:find('只读'))
            assert(read(w)[6]:find('精准掠夺'))
        else
            assert(read(w)[2]:find('消耗 '..meme.price[s.v4_index]..' 建材'))
            w.enemy=true
            assert(read(w)[2]=='敌方只读')
        end
    end
    for _,i in ipairs({1,3,4}) do
        local r=data.actions[i]
        local action=tips.read(r[1]+20,941-r[2]-20,width)
        assert(action[1]:find(({[1]='Q',[3]='R',[4]='D'})[i]))
        if i==1 then assert(action[4]:find('转攻') and action[5]:find('空载可阻挡')) end
    end
    for _,x in ipairs({0,835,1672}) do
        local l,b=tips.anchor(x,width,941,206)
        assert(l>=0 and l+tips.width<=width and b>294 and b+206<941)
    end
    assert(not tips.read(500,500,width))
    local ww,hh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local scale=geometry.scale(ww,hh)
    mouseUi.x=.5+(1033-835.5)*scale/(ww*1080/hh)
    mouseUi.y=30*scale/1080
    show()
    local title
    for _,n in pairs(uiPool) do
        if visible(n) and n._text and n._text:find('生机') and n._text:find('背包') then title=n end
    end
    assert(title and not title._intercept and not title._parent._intercept)
    mouseUi.x,mouseUi.y=.5,.5
    show()
    assert(not visible(title))
end

-- 完全重合的 24 个投影。量复用节点的真实矩形，不从排版算法反推。
do
    local tide=require 'tide'
    local fake={}
    local function noop() end
    local function yes() return true end
    local function position()
        local p=makePt(40,52)
        function p:get_z() return 0 end
        return p
    end
    for i=1,24 do
        local u={replace_model=noop,set_scale=noop,set_attr=noop,set_blood_bar_type=noop,
            get_point=position,is_alive=yes,is_exist=yes,get_hp=function()return 45 end,get_attr=function()return 120 end}
        tide.attach(u,tide.create('fin',i%2==0 and 'F' or ''),0)
        fake[i]=u
    end
    local ww,hh=y3.ui.get_window_width(),y3.ui.get_window_height()
    for _,p in ipairs({{.5,.5},{.01,.02},{.99,.95}}) do
        y3.game.world_pos_to_camera_pos=function() return p[1]*ww,p[2]*hh end
        health.draw(playerObj,{},nil,4,.05,fake)
        local rects={}
        for _,n in pairs(uiPool) do
            if visible(n) and n.v4image and (n.v4image._img==art.hp_track.id or n.v4image._img==art[meme.badges.F].id) then
                local scale=require('battle_layout').scale(ww,hh)
                local badge=n.v4image._img~=art.hp_track.id
                local x=p[1]*ww*1080/hh-(badge and 54 or 30)*scale
                local y=p[2]*1080+46-(badge and 5 or 0)*scale
                assert(math.abs(n._x-x)<.01 and math.abs(n._y-y)<.01,'crowded plate moved off its anchor')
                rects[#rects+1]=n
            end
        end
        assert(#rects==36,'lost a bar or badge during packing')
    end
    health.hide()
    tide.reset()
end

-- 相同地图坐标在五档窗口下点击只移镜，不释放地面指令，也不切换选中态。
do
    local geometry,radar,cam=require 'battle_layout',require 'battle_map',require 'camera02'
    local ww,hh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local scale=geometry.scale(ww,hh)
    local width,height=ww*1080/hh/scale,1080/scale
    local pad
    for _,n in pairs(uiPool) do
        if visible(n) and n._intercept and math.abs(n._x-24*scale)<.01 and math.abs(n._y-24*scale)<.01
            and math.abs(n._w-176*scale)<.01 and n._events['fast:左键-按下'] then pad=n end
    end
    assert(pad)
    local x,y=radar.project(940,105)
    mouseUi.x,mouseUi.y=x/width,y/height
    local target,pan= nil,cam.panTo
    cam.panTo=function(p) target=p end
    local before=#keys
    pad._events['fast:左键-按下']()
    assert(blocked() and #keys==before and target and math.abs(target:get_x()-940)<.01 and math.abs(target:get_y()-105)<.01)
    cam.panTo=pan
end

do
    local tips,geometry=require 'tooltip',require 'battle_layout'
    local ww,hh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local scale=geometry.scale(ww,hh)
    local width,height=ww*1080/hh/scale,1080/scale
    for _,x in ipairs({0,1,228,width/2,width-1,width}) do
        for _,y in ipairs({0,305,height/2,height-175,height}) do
            local left,bottom=tips.anchor(x,width,height,206,y)
            assert(left>=10 and left+tips.width<=width-10)
            assert(bottom>=312 and bottom+206<=height-175)
            assert(left>=x+45 or left+tips.width<=x-45)
        end
    end
    local health=require 'structure_health'
    local old=y3.game.world_pos_to_camera_pos
    y3.game.world_pos_to_camera_pos=function() return ww/2,hh/2 end
    health.draw(playerObj,{},nil,5,.05,{})
    local p=y3.point.create(0,0)
    local floats={}
    for i=1,8 do
        local x,y=health.float(p,130,0,172,27)
        assert(x and y)
        for _,q in ipairs(floats) do assert(math.abs(x-q[1])>=172 or math.abs(y-q[2])>=27) end
        floats[i]={x,y}
    end
    y3.game.world_pos_to_camera_pos=old
    health.hide()
end

-- 同一点的两座构筑不能互相推离，附属提示仍需避让。
do
    local ww,hh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local geometry=require 'battle_layout'
    local scale=geometry.scale(ww,hh)
    local old=y3.game.world_pos_to_camera_pos
    y3.game.world_pos_to_camera_pos=function(p)
        return ww/2,hh/2-(p:get_x()==10 and 80*hh/1080 or 0)
    end
    local hero={get_point=function()return makePt(10,0)end,get_hp=function()return 315 end,get_attr=function()return 320 end}
    local tower={x=0,y=0,hp=48,maxHp=288,socket='Z',job={action='维修',work=.8,duration=40,ticks=16}}
    local farm={x=20,y=10,hp=77,maxHp=144,socket='G'}
    health.draw(playerObj,{tower,farm},hero,6,.05)
    local bars={}
    for _,n in pairs(uiPool) do
        if visible(n) and n.v4image and n.v4image._img==art.hp_track.id and n._w>70*scale then
            assert(math.abs(n._x+43*scale-ww*540/hh)<.01,'bar shifted horizontally')
            assert(math.abs(n._y-586)<.01 or math.abs(n._y-538)<.01,'bar shifted vertically')
            bars[#bars+1]=n
        end
    end
    assert(#bars==3)
    local tips=require 'tooltip'
    local width,height=ww*1080/hh/scale,1080/scale
    local nearX=width/2-500
    local left,bottom=tips.anchor(nearX,width,height,144,height/2,health.layout)
    for _,b in ipairs(bars) do
        assert(left+tips.width<=b._x/scale or left>=(b._x+b._w)/scale or bottom+144<=b._y/scale or bottom>=(b._y+b._h)/scale,('world tooltip covers allied bar l=%.2f b=%.2f x=%.2f y=%.2f top=%.2f'):format(left,bottom,b._x/scale,b._y/scale,(b._y+b._h)/scale))
    end
    y3.game.world_pos_to_camera_pos=old
    health.hide()
    -- Native pivot coordinates must survive HUD overlap, clipping and re-entry.
    local oldScene,oldGet=y3.scene_ui,require('tide').get
    local foe={get_point=hero.get_point,get_hp=hero.get_hp,get_attr=hero.get_attr,
        is_exist=function()return true end,is_alive=function()return true end}
    local kind={enemy=true,healthOffset=60}
    require('tide').get=function()return kind end
    local created,removed,attempts,roots=0,0,0,{}
    local function make(key)
        created=created+1
        local root=y3.ui.get_ui(playerObj,'CommandHUD'):create_child('空节点')
        roots[key]=root
        return {handle=true,get_ui_comp_in_scene_ui=function() return root end,
            remove_scene_ui=function(self)
                assert(self.handle);self.handle=nil;removed=removed+1;root:set_visible(false)
            end}
    end
    y3.scene_ui={
        create_scene_ui_at_player_unit_socket=function(_,_,u,socket,_,follow)
            assert(socket=='origin' and follow==false)
            if u==foe then
                attempts=attempts+1
                if attempts==1 then return {} end
            end
            return make(u)
        end,
        create_scene_ui_at_point=function(_,p) assert(p:get_x()==0);return make(tower) end,
    }
    local function verify(key,dy)
        local found=0
        for _,n in pairs(uiPool) do
            if n._parent==roots[key] and n.v4image and n.v4image._img==art.hp_track.id and n._w>70*scale then
                assert(visible(n) and math.abs(n._x+43*scale)<.01 and math.abs(n._y-dy)<.01)
                found=found+1
            end
        end
        assert(found==1)
    end
    local originalPrint,warnings=print,0
    print=function(msg,who,err)
        assert(who==foe and tostring(err):find('invalid SceneUI handle'))
        warnings=warnings+1
    end
    for i,x in ipairs{0,ww/2,ww*2,false,ww-1,ww/2} do
        y3.game.world_pos_to_camera_pos=function() if x then return x,hh-5 end end
        health.draw(playerObj,{tower},hero,7+i*.5,.05,{foe})
        verify(hero,78);verify(tower,46)
        if i>=3 then verify(foe,60) else assert(attempts==1 and not roots[foe]) end
    end
    health.draw(playerObj,{},nil,12,.05,{})
    health.hide()
    print=originalPrint
    assert(created==3 and removed==3 and attempts==2 and warnings==1)
    y3.game.world_pos_to_camera_pos=old
    y3.scene_ui,require('tide').get=oldScene,oldGet
end
