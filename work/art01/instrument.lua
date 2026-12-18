-- Independent single-player art test. All distances here in metres except camera.
y3.config.log.toGame=false
y3.config.log.level='info'
local function note(s) log.info('[Art01] '..s) end
local function guard(label,fn)
    local ok,err=xpcall(fn,debug.traceback)
    if not ok then note('ERROR '..label..' '..tostring(err)) end
end
local function later(t,label,fn)
    y3.timer.wait(t,function() guard(label,fn) end)
end
local function at(x,z) return y3.point.create(100*x,100*z) end
local function start()
    note('BOOT')
    local p,neutral=y3.player(1),y3.player(32)
    guard('sound',function()
        GameAPI.open_background_music(p.handle,false)
        GameAPI.open_battle_music(p.handle,false)
        GameAPI.set_background_music_volume(p.handle,0)
        GameAPI.set_battle_music_volume(p.handle,0)
    end)
    y3.game.set_globale_view(true)
    y3.game.toggle_day_night_time(false)
    y3.game.set_global_weather('无')
    y3.ui.set_prefab_ui_visible(p,false)
    y3.camera.set_moving_with_mouse(p,false)
    p:set_mouse_wheel(true)
    local hero=y3.unit.create_unit(p,520010,at(9.65,.28),112)
    hero:replace_model(206612)
    hero:set_scale(1.28)
    hero:set_select_effect_visible(false)
    for _,s in ipairs({'禁止普攻','AI无视','无敌'}) do hero:add_state(s) end
    p:select_unit(hero)
    local function view(distance,x,z)
        y3.camera.set_max_distance(p,4200)
        y3.camera.set_distance(p,distance,0)
        y3.camera.look_at_point(p,at(x or 9.35,z or .20),0)
    end
    guard('camera',function() y3.camera.get_by_res_id(9999):apply(p,.25) end)
    later(.55,'camera',function() view(3000) end)
    later(.65,'HUD',function()
        GameAPI.set_global_visibility_of_billboard(false)
        y3.ui.get_ui(p,'GameHUD'):set_visible(false)
    end)
    -- Asymmetric broken shelves, not a ring. Leave the centre and the two exits clear.
    local rocks={
        {103501,14.18,-2.54, 20,.46,-17},{201739,13.21,-1.35, -52,.32,-16},
        {201708,13.53,.21,140,.34,-13},{103501,12.72,1.51,60,.26,-16},
        {201739,14.22,1.12,112,.45,-22},{201708,14.84,-.84,17,.52,-12},
        {201708,12.08,2.48,18,.20,-15},{103501,11.39,2.97,33,.18,-12},
        {201739,6.03,4.1,116,.40,-22},{201708,7.44,4.22,34,.26,-21},
        {103501,7.72,4.95,179,.35,-17},{103501,6.96,-3.01,123,.31,-19}
    }
    local outcrop={}
    local function rock(d)
        local u=y3.unit.create_unit(neutral,520020,at(d[2],d[3]),d[4])
        outcrop[#outcrop+1]=u
        u:replace_model(d[1])
        u:set_scale(d[5])
        u:set_height(d[6],0)
        u:set_select_effect_visible(false)
        for _,s in ipairs({'禁止移动','禁止普攻','AI无视','无敌','无法被选中'}) do u:add_state(s) end
        u:set_collision_radius(0)
        u:set_shadow_radius(0)
    end
    for i,d in ipairs(rocks) do guard('rock'..i,function() rock(d) end) end
    local lights,fx={},{}
    local state,phase,mode=0,0,'live'
    local function lamp(k,x,z,h,r,i,red,green,blue)
        local l=y3.light.create_point_light_at_point(at(x,z),h)
        lights[k]=l
        l:set_point_light_attribute('光源范围',r*100)
        l:set_point_light_attribute('光源强度',i)
        l:set_point_light_attribute('颜色的R值',red)
        l:set_point_light_attribute('颜色的G值',green)
        l:set_point_light_attribute('颜色的B值',blue)
        l:set_shadow_casting_status(false)
    end
    local function emit(id,x,z,scale)
        fx[#fx+1]=y3.particle.create{type=id,target=at(x,z),scale=scale,immediate=true}
    end
    local function intensity(k,v)
        if lights[k] then lights[k]:set_point_light_attribute('光源强度',math.floor(v+.5)) end
    end
    local function pulse()
        local w=(.5-.5*math.cos(phase*math.pi*.5))^2
        if mode=='low' then w=0 elseif mode=='high' then w=1 end
        intensity('vein',58+536*w)
        intensity('rim',68+395*w)
        intensity('pool',104+385*w)
        intensity('home',476+29*math.sin(phase*4.5)+18*math.sin(phase*10.7))
    end
    local function set(n,m)
        mode=m or 'live'
        if state==n then pulse();return end
        if n~=state+1 or n==1 then
            for _,e in ipairs(fx) do e:remove() end
            for _,l in pairs(lights) do l:remove_light() end
            fx,lights={},{}
            state=0
        end
        note('STATE '..n)
        y3.game.set_day_night_time(n==1 and 11.2 or .25)
        p:set_vignetting_change_range(0)
        p:set_vignetting_color(2,7,18,0)
        p:set_vignetting_size(.39)
        p:enable_vignetting(n>=2)
        if n>=2 and state<2 then
            lamp('moss',5.15,-1.8,2.75,6.3,222,35,157,177)
            lamp('shade',13.55,4.84,3.15,6.9,195,29,110,174)
        end
        if n>=3 and state<3 then
            lamp('vein',13.49,-.59,1.20,3.1,58,158,64,255)
            lamp('rim',12.49,1.93,1.05,2.75,68,100,75,255)
            lamp('pool',10.83,-.45,2.03,4.30,104,34,191,246)
            emit(101506,12.66,.38,1.37)
            emit(101506,6.23,-2.23,1.08)
            emit(101510,14.75,-3.55,.31)
        end
        if n>=4 and state<4 then
            lamp('home',7.5,1.57,1.74,4.35,476,255,139,48)
            emit(102408,7.5,1.57,.69)
            emit(104907,7.5,1.57,.43)
            emit(103125,7.5,1.57,.33)
        end
        state=n
        pulse()
    end
    guard('initial',function() set(archive and 1 or 4) end)
    y3.timer.loop(.05,function()
        phase=phase+.05
        if state>=3 then pulse() end
    end)
    local function readback(tag)
        local pos=hero:get_point()
        note(('%s actor %.0f %.0f rocks %d distance %s pitch %s hour %s'):format(tag,pos:get_x(),pos:get_y(),#outcrop,
            tostring(y3.camera.get_attr_integer('focus_distance')),tostring(y3.camera.get_attr_real('pitch')),
            tostring(GameAPI.get_cur_day_and_night_time())))
    end
    later(1.6,'route',function()
        note('route '..tostring(hero:can_walk_to(at(9.65,.28),at(7.5,1.57)))..' '..tostring(hero:can_walk_to(at(9.65,.28),at(10,-3))))
    end)
    if not archive then
        for i,key in ipairs({'F1','F2','F3','F4'}) do
            y3.game:event('键盘-按下',key,function() set(i) end)
        end
        y3.game:event('键盘-按下','SPACE',function() view(3000);p:select_unit(hero) end)
        y3.game:event('键盘-按下','F5',function() view(4200) end)
        y3.game:event('键盘-按下','F6',function() view(2200) end)
        y3.game:event('键盘-按下','F7',function() mode=mode=='low' and 'high' or mode=='high' and 'live' or 'low';pulse() end)
        return
    end
    -- CAPTURE ONLY
    local prefix='aby_art01_286077_'
    local function shot(t,tag)
        later(t,tag,function()
            GameAPI.screenshot_func_for_lua('mcp_screenshots',prefix..tag,1920,1080)
            note('SHOT '..tag..' state='..state..' '..mode)
            guard('readback',function() readback(tag) end)
        end)
    end
    shot(4,'A')
    later(4.55,'dark',function() set(2) end)
    shot(7,'B')
    later(7.6,'cold',function() set(3,'low') end)
    shot(9.1,'C_low')
    later(9.65,'crest',function() set(3,'high') end)
    shot(10.75,'C_high')
    later(11.25,'warm',function() set(4,'high') end)
    shot(12.65,'D_high')
    later(13.15,'trough',function() set(4,'low') end)
    shot(14.25,'D_low')
    later(14.85,'movie',function()
        phase=0;mode='live'
        local i=0
        y3.timer.count_loop(1/12,96,function()
            i=i+1
            GameAPI.screenshot_func_for_lua('mcp_screenshots',prefix..('live%03d'):format(i),1280,720)
            if i%12==0 then note(('frame=%d phase=%.2f'):format(i,phase)) end
        end)
    end)
    later(23.65,'wide',function() view(4200) end)
    shot(24.65,'wide')
    later(25.1,'pan',function() view(3000,5,-1) end)
    shot(26.1,'pan')
    later(26.65,'close',function() view(2200) end)
    shot(27.75,'near')
    later(28.35,'walk',function() hero:move_to_pos(at(7.53,1.57),0) end)
    shot(30.4,'return')
    later(31,'finish',function() note('ARCHIVE_COMPLETE') end)
end
y3.game:event('游戏-初始化',start)
