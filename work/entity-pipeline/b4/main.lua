require 'y3'
local geo=require 'whale_motion'
local fx=require 'whale_fx'
local assets=require 'whale_assets'
local ui=require 'ui_images'
y3.config.log.toGame=false
y3.config.log.level='info'
y3.config.sync.key=true
y3.config.sync.mouse=true
local function trace(s,...) log.info('B4 '..string.format(s,...)) end
local function pt(a) return y3.point.create(a.x,a.y) end
local function create(p,id,point,yaw,size,r)
    local u=assert(y3.unit.create_unit(p,id,point,yaw))
    u:set_alert_range(0)
    u:add_state('禁止普攻')
    u:set_name_show_type('无')
    u:set_blood_bar_type('无')
    u:set_scale(size)
    u:set_collision_radius(r)
    u:set_point(point,false)
    return u
end
local function hud(p)
    y3.ui.set_prefab_ui_visible(p,true)
    y3.ui.get_ui(p,'GameHUD'):set_visible(false)
    local root=y3.ui.get_ui(p,'CommandHUD')
    root:set_visible(true)
    for _,name in ipairs({'compact','stock','block'}) do
        y3.ui.get_ui(p,'CommandHUD.'..name):set_visible(false)
    end
    local function element(kind,x,y,w,h,z)
        local n=root:create_child(kind)
        n:set_intercepts_operations(false)
        n:set_anchor(0,0)
        n:set_z_order(z)
        n:set_pos(x,y)
        n:set_ui_size(w,h)
        n:set_visible(true)
        return n
    end
    local center=y3.ui.get_window_width()*540/y3.ui.get_window_height()
    local function image(key,y,w,h,z)
        local n=element('图片',center-w/2,y,w,h,z)
        n:set_image(key)
        return n
    end
    local function label(y,size)
        local n=element('文本',center-400,y,800,38,80)
        n:set_font_size(size)
        n:set_text_alignment('中','中')
        n:set_text_color(222,247,250,255)
        return n
    end
    image(ui.header,990,660,76,60)
    local name=label(1022,22)
    local hp=image(ui.white,1007,580,9,70)
    hp:set_image_color(81,205,232,255)
    image(ui.header,20,800,80,61)
    local status=label(57,19)
    label(24,17):set_text('右键移动    空格挥锤    R 重试    |    直浪侧移 · 环潮退避 · 破绽双倍')
    return function(b,h,phase)
        name:set_text(('寒 渊 骨 鲸     %d / 2400'):format(b))
        hp:set_ui_size(math.max(1,580*b/2400),9)
        status:set_text(('开拓者   %d / 600      ·      %s'):format(h,phase))
    end
end
local started=false
local function start()
    if started then return end
    started=true
    local p,e=y3.player(1),y3.player(31)
    y3.ui.set_window_mode(p,'window_mode_full_screen')
    y3.game.set_globale_view(true)
    y3.game.toggle_day_night_time(false)
    p:set_mouse_click_selection(false)
    p:set_mouse_drag_selection(false)
    y3.camera.get_by_res_id(9999):apply(p,0)
    y3.camera.set_max_distance(p,4200)
    y3.camera.set_distance(p,4200,0)
    y3.camera.set_moving_with_mouse(p,false)
    y3.camera.linear_move_by_time(p,y3.point.create(0,0),0,0)
    GameAPI.open_background_music(p.handle,false)
    GameAPI.open_battle_music(p.handle,false)
    local update=hud(p)
    local b={x=0,y=0,r=geo.radius,hp=2400}
    local h={x=-550,y=-280,r=geo.hero,hp=600}
    local solids={b,h}
    b.u=create(e,520022,pt(b),180,1,b.r)
    b.u:replace_model(assets.B4)
    b.u:set_scale(.94)
    b.u:set_collision_radius(b.r)
    h.u=create(p,520010,pt(h),0,1.28,h.r)
    local builder=require 'builder_visual'
    builder.attach(h.u)
    h.u:set_collision_radius(h.r)
    h.u:set_point(pt(h),false)
    for i=0,3 do
        local x,y,yaw=geo.cardinal(i)
        local w={x=910*x,y=910*y,r=geo.block}
        w.u=create(p,520002,pt(w),yaw,2,w.r)
        solids[#solids+1]=w
    end
    fx.init(p,b,create,assets.wave)
    local frame,cycle,dir,dx,dy,yaw,goal,cool,weak,label=0,0,2,-1,0,180,nil,0,false,'深渊苏醒'
    local function animate(clip,loop)
        b.u:play_animation(clip,1,0,-1,loop,not loop,.06,true)
    end
    animate('idle1',true)
    local function relocate(a) a.u:set_point(pt(a),false) end
    local function hurt(a,n,heavy)
        local previous=a.hp
        a.hp=math.max(0,a.hp-n)
        trace('DAMAGE %d %d %d %d',a==b and 1 or 0,previous,a.hp,weak and 1 or 0)
        fx.hit(a,heavy)
        y3.ui.create_floating_text2(pt(a),heavy and '魔法伤害' or '物理伤害',tostring(n),
            heavy and '伤害_右上' or '伤害_左上')
        if a.hp==0 then
            fx.clear()
            label=a==b and '鲸落 · R 再战' or '失守 · R 再战'
            if a==b then animate('die',false) end
        end
    end
    local function attack()
        if frame<cool or b.hp*h.hp==0 then return end
        cool=frame+16
        h.u:set_facing(pt(h):get_angle_with(pt(b)),0)
        if geo.distance(h,b)<=610 then hurt(b,weak and 160 or 80,weak) end
    end
    local function move()
        local q=p:get_mouse_pos()
        if q then goal={x=q:get_x(),y=q:get_y()} end
    end
    y3.game:event('鼠标-按下','RIGHT',move)
    y3.game:event('鼠标-按下单位','RIGHT',move)
    y3.game:event('键盘-按下','SPACE',attack)
    y3.game:event('键盘-按下','R',function()
        fx.clear()
        frame,cycle,goal,cool,weak,label=0,0,nil,0,false,'深渊苏醒'
        b.x,b.y,b.hp,h.x,h.y,h.hp=0,0,2400,-550,-280,600
        relocate(b) relocate(h) animate('idle1',true)
    end)
    local function step()
        if h.hp*b.hp==0 then update(b.hp,h.hp,label) return end
        frame=frame+1
        local t=(frame-1)%270
        if t==0 then
            cycle=cycle+1
            dir=(cycle+1)%4
            dx,dy,yaw=geo.aim(b,solids[dir+3])
            b.u:set_facing(pt(b):get_angle_with(pt(solids[dir+3])),0)
            label='凝霜'
            weak=false
        end
        if goal then
            local d=geo.distance(h,goal)
            if d<12 then goal=nil else
                h.u:set_facing(pt(h):get_angle_with(pt(goal)),0)
                local hit=geo.move(h,12*(goal.x-h.x)/d,12*(goal.y-h.y)/d,solids)
                relocate(h)
                if hit then goal=nil trace('BLOCK %.2f',geo.distance(h,hit)) end
            end
        end
        builder.update(h.u,false,frame<cool-6)
        if goal and frame>=cool and frame%15==0 then h.u:play_animation('walk',1,0,-1,true,false,.05) end
        if not goal and frame>=cool and frame%15==0 then h.u:play_animation('idle1',1,0,-1,true,false,.05) end
        if t==30 or t==105 then
            label=t==30 and '破冰冲撞 · 侧移' or '骨尾寒潮 · 撤离'
            animate('attack1',false)
            fx.warn(t==105)
        end
        if t>=30 and t<66 or t>=105 and t<141 then
            fx.ridge(t>=105,b.x,b.y,yaw,(t>=105 and t-105 or t-30)/36)
        end
        if t==66 or t==141 then
            fx.clear()
            local hit=t==66 and geo.inCone(b,h,dx,dy) or t==141 and geo.distance(b,h)<=680
            if hit then hurt(h,75,true) else fx.hit(b,true) end
            if h.hp==0 then return end
        end
        if t>=66 and t<91 then
            local wall=geo.move(b,dx*40,dy*40,solids)
            relocate(b)
            if wall and t==90 then fx.hit(wall,true) end
        elseif t==154 then
            weak=true
            label='破绽 · 双倍伤害'
            fx.weak()
            animate('idle1',true)
        elseif t==225 then
            weak=false
            label='回游'
            animate('walk',true)
        elseif t>225 then
            local d=math.sqrt(b.x*b.x+b.y*b.y)
            if d>0 then
                local s=math.min(1,20/d)
                geo.move(b,-b.x*s,-b.y*s,solids)
                relocate(b)
            end
        end
        update(b.hp,h.hp,label)
        -- PRIVATE_READBACK
    end
    trace('BOOT B4 Native-9501 READY round=1 B4 START %s %.1f',tostring(b.u:get_model()),b.u:get_collision_radius())
    y3.timer.loop(1/30,function()
        local ok,err=xpcall(step,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',err) end
    end)
end
y3.game:event('游戏-初始化',function() y3.timer.wait(.55,start) end)
y3.timer.wait(1.2,start)
