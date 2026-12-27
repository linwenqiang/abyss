-- C05 diagnostic copy only. A visible marker identifies the sampled state, not the render frame.
local function at(t,fn)
    y3.timer.wait(t,function()
        local ok,e=xpcall(fn,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',e) end
    end)
end
local function hit(button,x,y)
    click(button,{player=player,pointing_world_pos=y3.point.create(x,y)})
end
local function build(key,x,y) command(key); command('Q'); hit('LEFT',x,y) end
local cells={}
local function marker(id)
    local bytes={RUN_BYTES,id}
    local check=0
    for i,b in ipairs(bytes) do check=(check*31+b)%251 end
    bytes[6]=check
    for j,n in ipairs(cells) do
        local b=bytes[math.ceil(j/8)]
        if math.floor(b/2^((j-1)%8))%2==1 then n:set_image_color(255,16,192,255)
        else n:set_image_color(0,245,205,255) end
    end
end
local sequence,events,request,finished=0,0,0,false
local function describe(u)
    local p=u:get_point()
    local x,y=y3.game.world_pos_to_camera_pos(p)
    return ('%d %d %d %.2f %.2f %.2f %.2f %.2f'):format(u:get_id(),u:get_key(),u:get_model(),p:get_x(),p:get_y(),x,y,u:get_hp())
end
local function snap()
    local w=tower.diagTower
    if finished or not w or not live(enemies[1]) or stage~='fight' then return end
    sequence=sequence+1
    assert(sequence<256)
    local p=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
    trace('P1STATE %d %.4f %d %d %s %d %d %.1f %.1f %d %s %s %s %s',
        sequence,now(),events,waveIndex,stage,y3.ui.get_window_width(),y3.ui.get_window_height(),
        p:get_x(),p:get_y(),y3.camera.get_attr_integer('focus_distance'),
        describe(w.mast),describe(w.bow),describe(enemies[1]),describe(hero))
    marker(sequence)
end
local function shot()
    if sequence==0 then return end
    request=request+1
    trace('P1REQ %d %.4f %d',request,now(),sequence)
    GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',request),2560,1440)
end
trace('P1ARM RUN_ID')
at(1.5,function() hit('RIGHT',-765,105) end)
at(5.6,function() build('KEY_3',-175,125) end)
at(10,function() build('KEY_1',225,125) end)
at(12.8,function()
    y3.camera.set_moving_with_mouse(player,false)
    y3.camera.cancel_camera_follow_unit(player)
    y3.camera.set_distance(player,4200,0)
    y3.camera.linear_move_by_time(player,y3.point.create(65,105),0,0)
    local root=y3.ui.get_ui(player,'CommandHUD')
    for j=1,48 do
        local n=root:create_child('图片')
        n:set_image(require('ui_images').white)
        n:set_anchor(.5,.5)
        n:set_intercepts_operations(false)
        n:set_z_order(20)
        n:set_pos(234+(j-1)*9,1047)
        n:set_ui_size(8,10)
        n:set_visible(true)
        cells[j]=n
    end
    trace('P1BEGIN RUN_ID')
    snap()
    y3.timer.loop(.1,snap,'P1 state')
end)
at(14,function() hit('LEFT',-175,125) end)
at(15,function() hit('RIGHT',-465,125) end)
at(14.7,shot)
tower.diagHit=function(w,u,hp,base,t)
    if finished then return end
    events=events+1
    trace('P1HIT %d %.4f %d %d %d %d %.2f %.2f %d',events,t,w.mast:get_id(),w.bow:get_id(),u:get_id(),base,hp,u:get_hp(),sequence)
    snap()
    at(.067,shot)
    if events==4 then
        at(.75,function()
            finished=true
            trace('P1END RUN_ID')
            for _,n in ipairs(cells) do n:set_visible(false) end
        end)
        at(2.7,function() trace('ISOLATED_COMPLETE') end)
    end
end
at(25,function() trace('FRAME_ERROR no timely completion') end)
