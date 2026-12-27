local function at(t,f)
 y3.timer.wait(t,function()
  local ok,e=xpcall(f,debug.traceback)
  if not ok then trace('FRAME_ERROR %s',e) end
 end)
end
local function hit(button,x,y)
 click(button,{player=player,pointing_world_pos=y3.point.create(x,y)})
end
local function find(role)
 if role=='hero' then return hero end
 if role=='enemy' then
  for _,u in ipairs(enemies) do if live(u) then return u end end
 elseif tower.diagTower then return tower.diagTower[role] end
end
local function focus(role,d)
 local u=assert(find(role),'target unavailable')
 y3.camera.set_moving_with_mouse(player,false)
 y3.camera.cancel_camera_follow_unit(player)
 y3.camera.set_distance(player,d,0)
 y3.camera.linear_move_by_time(player,u:get_point(),0,0)
end
local function shot(i)
 local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
 for _,role in ipairs({'hero','mast','bow','enemy'}) do
  local u=find(role)
  if u and u:is_exist() then
   local p=u:get_point()
   local x,y=y3.game.world_pos_to_camera_pos(p)
   trace('ACTOR %d %s %d %d %.1f %.1f %.1f %.1f',i,role,u:get_id(),u:get_model(),p:get_x(),p:get_y(),x,1440-y)
  end
 end
 trace('P0SHOT %d RUN_ID %.3f %s %d %d %d %.1f %.1f %d %d %d',i,y3.game.current_game_run_time(),stage,waveIndex,aliveCount(),wall.count('wall'),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'),y3.ui.get_window_width(),y3.ui.get_window_height())
 GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('RUN_ID_%04d',i),2560,1440)
end
STEPS
