-- Independent single-player art test. All distances here in metres except camera.
y3.config.log.toGame=false
y3.config.log.level='info'
local function note(s) log.info('[Art02] '..s) end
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

    -- Natural daylight and the native night sky only, no fill, glow, fog emitters or vignette.
    local function sky(day)
        p:enable_vignetting(false)
        y3.game.set_day_night_time(day and 11.2 or .25)
    end
    sky(true)
    local ash,slate,shale,black,horn,spike=201669,201671,201670,202033,202956,202941
    local palette={
        -- cool sky reflection, weathered facet, shadow, depth and edge
        {82,106,119,44},{120,134,132,34},{40,57,69,61},{7,13,23,91},{97,118,122,50},
        {26,40,53,78},{62,81,90,55},{60,78,98,63}
    }
    local buckets={}
    local seen={}
    local function reset(name)
        for _,u in ipairs(buckets[name] or {}) do u:remove() end
        buckets[name]={}
    end
    local function stone(group,m,x,z,angle,size,h,c,sy,sz)
        local u=y3.unit.create_unit(neutral,520020,at(x,z),angle)
        buckets[group][#buckets[group]+1]=u
        u:replace_model(m)
        if sy then u:set_unit_scale(size,sy,sz) else u:set_scale(size) end
        if h~=0 then u:set_height(h,0) end
        u:set_select_effect_visible(false)
        for _,s in ipairs({'禁止移动','禁止普攻','AI无视','无敌','无法被选中'}) do u:add_state(s) end
        u:set_collision_radius(0)
        u:set_shadow_radius(0)
        if c then
            local t=palette[c]
            y3.game.set_object_color(u,t[1],t[2],t[3],t[4])
        end
        if not seen[m] then
            seen[m]=true
            guard('model_read',function() note('model '..m..' reported '..tostring(u:get_model())) end)
        end
    end
    local function place(name,rows)
        reset(name)
        for i,d in ipairs(rows) do
            guard(name..i,function() stone(name,table.unpack(d)) end)
        end
    end
    -- The broken edge runs SW to NE in screen space. Lower the foreground lip
    -- to keep the bottom visible from the orthographic-like play camera.
    local back={
        {slate,10.92,2.42,137,.36,-18,2},
        {ash,11.54,1.32,47,.55,-26,1},
        {shale,11.78,.18,135,.58,-23,7},
        {slate,12.37,-.65,22,.68,-12,1},
        {ash,12.35,-2.15,132,.94,-13,1},
        {shale,11.55,-3.12,183,.79,-34,2},
        {slate,10.65,-3.79,105,.51,-22,1},
        {shale,9.34,-4.52,68,.54,-36,7},
        {ash,13.74,-2.30,13,.84,-12,7},
        {slate,14.98,-2.99,65,1.12,-8,3},
        {ash,14.1,-4.23,165,1.29,-19,1},
        {shale,15.49,-4.82,44,1.06,-10,7},
        {slate,16.74,-5.88,113,1.25,-32,7},
        {ash,11.6,-5.45,19,.80,-9,7},
        {shale,9.17,-5.4,112,.61,-16,3},
        {slate,8.31,-5.13,103,.47,-32,2}
    }
    local toe={
        {black,10.76,4.57,30,1.04,-7,1},
        {shale,11.68,4.06,56,.39,-11,7},
        {slate,12.64,3.26,116,.52,-33,1},
        {black,13.72,2.95,96,1.55,-7,1},
        {ash,14.21,2.44,63,.50,-20,2},
        {shale,14.61,1.15,33,.51,-22,7},
        {slate,15.58,.84,143,.69,-20,1},
        {ash,16.62,.36,36,.75,-32,7},
        {shale,17.49,-.69,121,.93,-18,1},
        {ash,18.23,-1.98,72,1.03,-28,3},
        {slate,18.98,-3.29,152,1.04,-10,7},
        {slate,16.91,2.23,20,.9,-25,3},
        {ash,15.21,3.18,117,.66,-20,7},
        {shale,14.21,4.43,84,.44,-28,7},
        {black,12.43,4.72,47,1.43,-18,1}
    }
    local seam={
        {10.36,3.89,.54},{10.93,3.42,.78},{11.48,2.83,.96},{12.12,2.10,1.07},
        {12.82,1.83,1.15},{13.42,1.49,1.29},{13.58,.75,1.16},{13.42,.01,1.13},
        {13.91,-.72,1.51},{14.85,-1.06,1.67},{15.76,-1.52,1.35},{16.32,-2.17,1.41},
        {16.75,-3.01,1.45},{17.22,-3.90,1.05},{17.78,-4.47,.82},{18.10,-5.12,.68}
    }
    local function build()
        place('back',back)
        place('toe',toe)
        local deep={}
        for i,d in ipairs(seam) do
            deep[#deep+1]={black,d[1],d[2],(89+i*37)%360,d[3],-6,4}
            if i>=4 and i<=13 then
                deep[#deep+1]={black,d[1]-.44,d[2]-.41,(49+i*59)%360,d[3]*.82,-3,6}
            end
        end
        place('seam',deep)
        place('chips',{
            {black,10.36,2.38,45,.61,-7,5},{black,10.74,1.62,112,.63,-5,1},
            {black,11.05,.78,32,.54,-7,5},{black,11.0,-1.18,8,.83,-12,1},
            {black,11.02,-2.3,123,.88,-5,7},{black,10.26,-2.81,61,.76,-13,1},
            {black,9.27,-3.56,95,.51,-4,1},{black,10.15,3.83,85,.33,-4,1},
            {black,9.96,3.23,149,.48,-5,2},{black,9.78,2.78,79,.19,0,2},
            {black,9.01,-3.08,108,.38,-7,2},{black,9.35,-2.89,48,.21,-2,1},
            {black,10.34,1.63,165,.19,0,7},{black,10.47,1.83,19,.34,-3,2},
            {black,10.84,4.97,25,.55,-10,2},{black,10.23,5.43,13,.23,0,7}
        })
    end
    local function cut()
        -- Different rock family, stronger break in silhouette, no emissive material.
        place('facets',{
            {horn,13.79,-3.65,38,1.14,-29,7},
            {horn,15.83,-4.65,127,.89,-35,1},
            {horn,11.7,-2.45,171,.59,-8,1},
            {horn,13.37,-1.49,36,.57,-22,3},
            {spike,12.71,-1.06,21,1.1,-27,8},
            {spike,11.55,.05,39,.72,-22,8},
            {spike,14.65,-2.13,146,1.24,-33,7},
            {spike,15.22,-2.28,117,.74,-28,8},
            {spike,16.34,-4,45,1.43,-15,3},
            {horn,16.95,1.76,53,.91,-28,7},
            {horn,14.76,2.36,175,.5,-25,1},
            {horn,12.46,3.66,129,.42,-32,7}
        })
    end
    local function shelf(axis)
        local plates={}
        for i,d in ipairs({
            {10.6,-2.54,57,2.34,1.38,7},{8.81,-3.57,116,2.47,1.47,1},
            {11.37,-.46,64,2.22,1.88,5},{10.68,1.73,135,1.98,1.47,1},
            {9.52,3.12,34,2.04,1.16,7},{11.15,4.36,94,2.54,1.6,1},
            {13.15,4.36,150,2.87,1.75,7},{10.05,5.95,151,2.25,1.48,7},
            {8.37,4.81,122,1.43,1.02,1},{9.45,.47,22,2.45,2.18,2},
            {8.42,-1.65,17,2.10,2.03,5},{8.38,1.28,13,1.36,1.48,1},
            {7.52,2.69,68,1.79,1.22,2},{8.31,-4.65,17,1.87,1.26,1},
            {14.26,1.87,23,2.14,1.56,1},{11.29,-3.11,121,2.46,1.63,2}
        }) do
            local t=i==10 and .085 or .14+(i%3)*.055
            plates[#plates+1]={black,d[1],d[2],d[3],d[4],0,d[6],axis=='y' and t or d[5],axis=='y' and d[5] or t}
        end
        place('deck',plates)
    end

    local function baseOnly()
        for _,k in ipairs({'back','toe','chips','seam','facets','deck','backup'}) do reset(k) end
    end
    local function backup()
        local rows={}
        for _,group in ipairs({back,toe}) do
            for i,d in ipairs(group) do
                rows[#rows+1]={i%2==0 and 201708 or 201739,d[2],d[3],d[4],d[5]*1.17,d[6],d[7]}
            end
        end
        for i,d in ipairs(seam) do rows[#rows+1]={103501,d[1],d[2],i*19,d[3]*.48,-34,4} end
        place('backup',rows)
    end
    local function sample()
        local a=GameAPI.get_texture_type(at(9.65,.28).handle)
        local b=GameAPI.get_texture_type(at(11.1,1.22).handle)
        note('ground sample hero='..tostring(a)..' edge='..tostring(b))
    end
    local function testFloor()
        -- If runtime terrain editing is disabled this will be a no-op. No height edits.
        sample()
        GameAPI.modify_point_texture(at(11.1,1.22).handle,230,1,0)
        local value=GameAPI.get_texture_type(at(11.1,1.22).handle)
        if value==230 then
            for _,d in ipairs({{11.4,-2},{11.57,.48},{10.71,2.26},{10.78,3.44},{12.4,3.7}}) do
                GameAPI.modify_point_texture(at(d[1],d[2]).handle,230,1,0)
            end
        end
        sample()
    end
    local function mark(tag)
        local pt=hero:get_point()
        note(('%s hero=%.0f,%.0f distance=%s pitch=%s hour=%s'):format(tag,pt:get_x(),pt:get_y(),
            tostring(y3.camera.get_attr_integer('focus_distance')),tostring(y3.camera.get_attr_real('pitch')),
            tostring(GameAPI.get_cur_day_and_night_time())))
    end
    local function trail()
        note('walk '..tostring(hero:can_walk_to(at(9.65,.28),at(7.5,1.57)))..' '..tostring(hero:can_walk_to(at(9.65,.28),at(10,-2))))
    end
    if not archive then
        local function arrange(k)
            baseOnly()
            if k=='local' then backup();return end
            if k=='bare' then return end
            build()
            if k=='mass' then return end
            cut()
            if k=='y' or k=='z' then shelf(k) end
        end
        -- VIEWER DEFAULT
        arrange('ridge')
        sky(false)
        for i,v in ipairs({'bare','mass','ridge','y','z','local'}) do
            y3.game:event('键盘-按下','F'..i,function() arrange(v) end)
        end
        y3.game:event('键盘-按下','F7',function() sky(true) end)
        y3.game:event('键盘-按下','F8',function() sky(false) end)
        y3.game:event('键盘-按下','SPACE',function() view(3000);p:select_unit(hero) end)
        return
    end
    -- CAPTURE ONLY
    local prefix='aby_art02_shelf7_'
    local function shot(t,tag)
        later(t,tag,function()
            GameAPI.screenshot_func_for_lua('mcp_screenshots',prefix..tag,1920,1080)
            note('SHOT '..tag)
            guard('readback',function() mark(tag) end)
        end)
    end
    shot(3.5,'base_day')
    later(4,'dusk',function() sky(false) end)
    shot(5.55,'base_night')
    later(6,'wall',build)
    shot(8.75,'mass_night')
    later(9.32,'day',function() sky(true) end)
    shot(10.86,'mass_day')
    later(11.42,'facets',cut)
    shot(13.35,'ridge_day')
    later(13.93,'night',function() sky(false) end)
    shot(15.55,'ridge_night')
    later(16.05,'floorY',function() shelf('y') end)
    shot(17.5,'y_night')
    later(18,'day',function() sky(true) end)
    shot(19.57,'y_day')
    later(20,'near',function() view(2200,11.55,.33) end)
    shot(21.1,'y_close')
    later(21.6,'return',function() view(3000) end)
    later(22.22,'floorZ',function() shelf('z') end)
    shot(23.65,'z_day')
    later(24.1,'night',function() sky(false) end)
    shot(25.76,'z_night')
    later(26.24,'near',function() view(2200,11.55,.33) end)
    shot(27.45,'z_close')
    later(27.9,'clear',function() reset('deck') end)
    shot(29,'ridge_close')
    later(29.55,'pan',function() view(3000,12.85,-.85) end)
    shot(30.77,'ridge_pan')
    later(31.25,'wide',function() view(4200) end)
    shot(32.35,'ridge_wide')
    later(32.9,'return',function() view(3000) end)
    later(33.5,'nav',trail)
    later(33.7,'tex',testFloor)
    shot(35.22,'ground')
    later(35.72,'day',function() sky(true) end)
    shot(37.26,'ground_day')
    later(37.73,'forest',function() baseOnly();backup() end)
    shot(39.8,'local_day')
    later(40.25,'dusk',function() sky(false) end)
    shot(41.75,'local_night')
    later(42.45,'finish',function() note('ARCHIVE_COMPLETE') end)
end
y3.game:event('游戏-初始化',start)
