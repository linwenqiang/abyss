-- Appended only inside isolated diagnostic copy
if frame==1 then goal={x=0,y=0} end
if frame==36 then
    local q=h.u:get_point()
    trace('CONTACT %.2f %.2f %.1f',q:get_x(),q:get_y(),h.u:get_collision_radius())
end
if frame==42 then goal={x=-820,y=-640} end
if t==92 then
    local a,w=b.u:get_point(),solids[dir+3].u:get_point()
    trace('WALL %.3f %.3f %.2f %.2f %.2f %.2f %.1f',a:get_angle_with(w),b.u:get_facing(),a:get_x(),a:get_y(),w:get_x(),w:get_y(),b.u:get_collision_radius())
end
if frame==55 then goal=nil h.x,h.y=-632,-530 relocate(h) end
if frame==121 or frame==165 then attack() end
if frame==1080 then trace("CROWD_START") end
if t==30 or t==66 or t==105 or t==141 then trace("PHASE %d %.4f",t,y3.game.current_game_run_time()) end
if frame==1060 then
    for i=1,30 do
        local a=2*math.pi*i/30
        local u=create(e,520020,y3.point.create(1400*math.cos(a),820*math.sin(a)),180, .445,40)
        u:replace_model(134255819)
        u:play_animation('walk',1,0,-1,true,false,.08)
        trace('CROWD %d %s',u:get_id(),tostring(u:get_model()))
    end
end
if frame==1080 or frame==1230 then trace('TIME %d %.4f',frame,y3.game.current_game_run_time()) end
local shot=({[36]=1,[84]=2,[134]=3,[188]=4,[306]=5,[370]=6,[630]=7,[898]=8,[1085]=9,[1225]=10})[frame]
if shot then
    local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
    trace('P0SHOT %d %d %d %d %d',shot,frame,width,height,y3.camera.get_attr_integer('focus_distance'))
    GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',shot),width,height)
end
if frame==1310 then trace('ISOLATED_COMPLETE') end
