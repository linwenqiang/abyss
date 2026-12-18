-- Independent single-player art test. All distances here in metres except camera.
y3.config.log.toGame=false
y3.config.log.level='info'
local function note(s) log.info('[Art02B] '..s) end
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

    local function sky(day)
        p:enable_vignetting(false)
        y3.game.set_day_night_time(day and 11.2 or .25)
    end
    sky(true)
    local a,b,c=201739,201708,103501
    -- Steep rear lip, pigmented inner facings, a low leading edge. No projected decals.
    local wall={
        {a,5.77,-1.8,83,.55,2},{b,6.41,-2.74,12,.77,3},
        {a,7.56,-3.16,149,.85,2},{b,8.61,-3.84,33,1.12,1},
        {b,9.48,-4.47,174,.87,2},{a,10.53,-4.7,52,1.26,3},
        {a,11.34,-5.49,79,1.48,1},{b,12.73,-5.76,151,1.08,3},
        {a,13.85,-5.92,13,1.24,2},{b,15.01,-5.11,78,.85,3},
        {a,14.54,-3.42,57,1.16,1},{b,13.70,-2.22,159,.93,2},
        {b,13.42,-.88,8,.83,3},{a,13.48,.69,94,1.14,1},
        {a,12.83,1.89,138,.87,2},{b,12.34,2.95,15,.65,3},
        {c,11.59,3.24,172,.4,2},{a,10.86,3.92,142,.29,1}
    }
    local lip={
        {a,5.84,.78,144,.32,1},{c,6.52,.53,80,.40,2},
        {a,7.26,-.23,29,.44,3},{b,8.06,-.78,31,.31,2},
        {a,8.53,-.75,171,.25,1},{a,9.13,-1.19,29,.24,2},
        {c,9.73,-1.53,117,.38,3},{a,10.52,-1.44,4,.27,1},
        {b,10.96,-1.21,159,.33,2},{c,11.26,-.6,21,.33,1},
        {b,11.15,.14,151,.22,2},{a,11.52,.89,115,.38,2},
        {c,11.68,1.6,47,.30,3},{a,11.34,2.53,38,.28,1},
        {c,10.68,2.91,130,.17,3},{c,10.37,2.78,107,.10,1},
        {b,7.34,.86,65,.18,1},{c,7.63,.56,142,.10,2},
        {c,9.64,-.93,74,.13,1},{c,10.05,-.84,180,.085,2}
    }
    local rift={}
    for i,q in ipairs({
        {5.58,-.07,.39},{6.14,-.54,.53},{6.79,-1.06,.6},{7.41,-1.52,.56},
        {8.14,-1.86,.5},{8.85,-2.39,.57},{9.62,-2.72,.62},{10.21,-2.74,.72},
        {10.99,-2.81,.82},{11.7,-3.48,.84},{12.52,-3.86,.75},{13.39,-4.37,.63},
        {11.82,-2.34,.66},{12.06,-1.57,.65},{12.01,-.76,.6},{12.28,-.03,.54},
        {12.25,.82,.47},{12.13,1.46,.42},{11.9,2.25,.32}
    }) do
        rift[#rift+1]={c,q[1],q[2],i*41%360,q[3],4}
        if i>=3 and i<13 then rift[#rift+1]={c,q[1]-.24,q[2]-.62,i*77%360,q[3]*.92,5} end
    end
    local deck={
        {c,8.56,.51,27,1.04,2},{c,9.62,.32,6,.95,1},{c,10.65,.12,143,.81,3},
        {c,10.23,1.55,99,1.16,1},{c,9.05,1.75,14,.88,2},
        {c,7.68,1.75,41,.72,1},{c,8.04,2.91,167,.91,3},
        {c,9.78,3.15,47,1.11,2},{c,9.08,4.38,126,.76,1},
        {c,7.05,3.51,24,.72,3},{c,8.26,-.42,70,.79,1},
        {c,11.04,2.34,120,.66,3}
    }
    local tones={{46,64,76,62},{65,82,88,50},{30,41,53,64},{2,4,9,99},{9,16,26,91}}
    local bank={}
    local function clear(id)
        for _,v in ipairs(bank[id] or {}) do v.u:remove() end
        bank[id]={}
    end
    local function clean() for _,k in ipairs({'wall','seam','lip','tile','test'}) do clear(k) end end
    local function read(k,i)
        local v=bank[k] and bank[k][i]
        if not v then return end
        local pt=v.u:get_point()
        note(('%s%d want %.0f,%.0f got %.0f,%.0f model %s'):format(k,i,v.d[2]*100,v.d[3]*100,
            pt:get_x(),pt:get_y(),tostring(v.u:get_model())))
    end
    local function draw(id,rows,axis,tint)
        clear(id)
        for i,d in ipairs(rows) do
            guard(id..i,function()
                local pt=at(d[2],d[3])
                local u=y3.unit.create_unit(neutral,520020,pt,d[4])
                local entry={u=u,d=d}
                bank[id][i]=entry
                u:replace_model(d[1])
                u:set_select_effect_visible(false)
                u:set_collision_radius(0)
                u:set_shadow_radius(0)
                for _,s in ipairs({'禁止移动','禁止普攻','AI无视','无敌','无法被选中'}) do u:add_state(s) end
                local function apply()
                    if bank[id][i]~=entry then return end
                    local size=d[5]
                    if axis=='flat' then
                        u:set_unit_scale(size,(id=='tile' and .035 or .13)+(i%3)*.013,size*.92)
                    elseif axis=='slim' then
                        u:set_unit_scale(size,size*.92,.048+(i%3)*.017)
                    else u:set_scale(size) end
                    if tint then
                        local t=tones[d[6]]
                        if tint=='mineral' then
                            local deep=d[6]>=4
                            y3.game.set_object_color(u,deep and 3 or 25,deep and 8 or 38,deep and 15 or 51,deep and 88 or 19)
                        else
                            y3.game.set_object_color(u,t[1],t[2],t[3],t[4])
                        end
                    end
                end
                if id=='test' then read(id,i) end
                apply()
                later(.38,'settle',function()
                    if bank[id][i]~=entry then return end
                    if id=='test' then read(id,i) end
                    u:set_point(pt,false)
                    apply()
                end)
            end)
        end
    end
    local function arrange(variant)
        clean()
        if variant=='clear' then return end
        local tint=variant=='mineral' and 'mineral' or variant~='raw'
        draw('wall',wall,nil,tint)
        if variant~='wall' then
            draw('seam',rift,(variant=='flat' or variant=='mineral') and 'flat' or nil,tint)
            draw('lip',lip,nil,tint)
        end
        if variant=='floor' or variant=='other' then draw('tile',deck,variant=='floor' and 'flat' or 'slim',true) end
    end

    local function mark(tag)
        local pt=hero:get_point()
        note(('%s hero=%.0f,%.0f distance=%s pitch=%s hour=%s'):format(tag,pt:get_x(),pt:get_y(),
            tostring(y3.camera.get_attr_integer('focus_distance')),tostring(y3.camera.get_attr_real('pitch')),
            tostring(GameAPI.get_cur_day_and_night_time())))
    end
    if not archive then
        arrange('cut')
        sky(false)
        for i,v in ipairs({'clear','wall','cut','flat','floor','other','raw'}) do
            y3.game:event('键盘-按下','F'..i,function() arrange(v) end)
        end
        y3.game:event('键盘-按下','F10',function() arrange('mineral') end)
        y3.game:event('键盘-按下','F8',function() sky(true) end)
        y3.game:event('键盘-按下','F9',function() sky(false) end)
        y3.game:event('键盘-按下','SPACE',function() view(3000);p:select_unit(hero) end)
        return
    end
    -- CAPTURE ONLY
    local function shot(t,tag)
        later(t,tag,function()
            GameAPI.screenshot_func_for_lua('mcp_screenshots','aby_art02_cut9_'..tag,1920,1080)
            note('SHOT '..tag)
            mark(tag)
        end)
    end
    shot(3.55,'base_day')
    later(4.1,'test',function()
        draw('test',{{a,7.3,-1.52,54,.76},{b,9.53,-2.2,72,.75},{c,11.36,-1.13,150,.68},{202033,9.4,2.95,107,1.85}},nil,false)
    end)
    later(5.3,'test_pos',function() for i=1,4 do read('test',i) end end)
    shot(6.1,'test')
    later(6.6,'wall',function() arrange('wall') end)
    shot(8.5,'wall_day')
    later(9,'dusk',function() sky(false) end)
    shot(10.56,'wall_night')
    later(11.1,'cut',function() arrange('cut') end)
    later(12.32,'pos',function()
        for _,k in ipairs({'wall','lip','seam'}) do
            for _,i in ipairs({1,6,9,13,17}) do read(k,i) end
        end
        note('walk '..tostring(hero:can_walk_to(at(9.65,.28),at(7.5,1.57))))
    end)
    shot(13.17,'cut_night')
    later(13.8,'day',function() sky(true) end)
    shot(15.4,'cut_day')
    later(16,'flat',function() draw('seam',rift,'flat',true) end)
    shot(17.66,'flat_day')
    later(18.13,'night',function() sky(false) end)
    shot(19.7,'flat_night')
    later(20.2,'deck',function() draw('seam',rift,nil,true);draw('tile',deck,'flat',true) end)
    shot(22,'floor_night')
    later(22.55,'day',function() sky(true) end)
    shot(24.18,'floor_day')
    later(24.7,'swap',function() draw('tile',deck,'slim',true) end)
    shot(26.35,'other_day')
    later(26.87,'dusk',function() sky(false) end)
    shot(28.45,'other_night')
    later(29,'raw',function() arrange('raw') end)
    shot(30.93,'raw_night')
    later(31.5,'raw_day',function() sky(true) end)
    shot(33.14,'raw_day')
    later(33.7,'mineral',function() arrange('mineral') end)
    shot(35.9,'mineral_day')
    later(36.4,'mineral_night',function() sky(false) end)
    shot(38.03,'mineral_night')
    later(38.70,'empty',clean)
    shot(39.98,'base_night')
    later(40.60,'normal',function() arrange('cut');view(2200,10.05,-1.38) end)
    shot(42.73,'cut_close')
    later(43.25,'shelf',function() draw('tile',deck,'flat',true) end)
    shot(44.98,'floor_close')
    later(45.60,'flat',function() clear('tile');draw('seam',rift,'flat',true) end)
    shot(47.20,'flat_close')
    later(47.74,'pan',function() view(3000,7.6,-2.13);draw('seam',rift,nil,true) end)
    shot(49.60,'cut_pan')
    later(50.20,'wide',function() view(4200) end)
    shot(51.63,'cut_wide')
    later(52.36,'done',function() note('ARCHIVE_COMPLETE') end)
end
y3.game:event('游戏-初始化',start)
