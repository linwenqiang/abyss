require 'y3'
local pointer = require 'pointer'
local panel = require 'field_hud'
y3.config.log.toGame = false
y3.config.log.level = 'info'
y3.config.sync.key = true
y3.config.sync.mouse = true

local hero,beast,player,enemy,hud
local round,stage,order,selected = 0,'boot','idle','hero'
local hunting,hits,counters,dest,allow_auto,aim,started
local cx,cy,scale = 0,0,1.20
local function trace(fmt,...)
    log.info('[Abyss01] '..string.format(fmt,...))
end
local function now() return y3.game.current_game_run_time() end
local function live(u) return u and u:is_exist() and u:is_alive() end
local function hp(u) return live(u) and math.max(0, math.ceil(u:get_hp())) or 0 end
local function xy(u)
    local p=u:get_point()
    return p:get_x(),p:get_y()
end
local function dist(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function camera()
    cx,cy=0,0
    y3.camera.set_moving_with_mouse(player,false)
    y3.camera.cancel_area_limit(player)
    y3.camera.set_max_distance(player,4200)
    y3.camera.set_distance(player,2050,0)
    y3.camera.look_at_point(player,y3.point.create(cx,cy),0)
end
local function follow()
    local x,y=xy(hero)
    local dx,dy=x-cx,y-cy
    local len=(dx*dx+dy*dy)^.5
    if len>335 then
        cx,cy=x-dx*315/len,y-dy*315/len
        y3.camera.look_at_point(player,y3.point.create(cx,cy),.14)
    end
end
local function outline(u,on,r,g,b)
    if not live(u) then return end
    if on then u:set_outlined_color(r,g,b) end
    u:set_outline_visible(on)
end
local function paint()
    if not hud then return end
    local ok,e=pcall(hud,stage,order,selected,hp(hero),hp(beast),aim,hunting)
    if not ok then trace('HUD_ERROR %s',tostring(e)); hud=nil end
end
local function refresh()
    local locked=order=='attack'
    outline(beast,locked or selected=='enemy',255,locked and 58 or 166,42)
    paint()
end
local function spawn(owner,key,x,y,yaw,size,health,power)
    local u=assert(y3.unit.create_unit(owner,key,y3.point.create(x,y),yaw))
    u:set_name_show_type('无')
    u:set_alert_range(0)
    u:set_scale(size)
    u:set_attr('生命恢复',0)
    u:set_attr('最大生命',health)
    u:set_attr('物理攻击',power)
    u:set_hp(health)
    return u
end
local function reset()
    stage='reset'
    round=round+1
    pointer.clear()
    if hero and hero:is_exist() then hero:remove() end
    if beast and beast:is_exist() then beast:remove() end
    beast,hunting,hits,counters,dest,allow_auto,aim=nil,false,0,0,nil,0,false
    hero=spawn(player,520010,-260,105,112,1.28,160,36)
    hero:remove_ability_by_key('命令',520101)
    stage,order,selected='field','idle','hero'
    camera()
    refresh()
    trace('READY round=%d hero=%d hp=%d solo=true',round,hero:get_id(),hp(hero))
end
local function hunt(reason)
    if stage~='fight' or hunting or not live(hero) or not live(beast) then return end
    hunting=true
    beast:attack_target(hero,0)
    trace('HUNT round=%d reason=%s',round,reason)
    paint()
end
local function release()
    if stage~='field' or not live(hero) then return end
    local x,y=xy(hero)
    local dx,dy=520,-210
    if (x-cx)*dx+(y-cy)*dy>0 then dx,dy=-dx,-dy end
    local p=y3.point.create(x+dx,y+dy)
    beast=spawn(enemy,520020,x+dx,y+dy,p:get_angle_with(hero:get_point()),scale,162,18)
    local generation=round
    stage,aim='fight',false
    trace('RELEASE round=%d monster=%d hp=%d hostile=%s',round,beast:get_id(),hp(beast),tostring(hero:is_enemy(beast)))
    y3.timer.wait(1,function() if generation==round then hunt('opening') end end)
    refresh()
end
local function finish()
    if stage~='fight' or (live(hero) and live(beast)) then return end
    stage,order,dest,aim=live(hero) and 'win' or 'loss','idle',nil,false
    selected='hero'
    local winner=live(hero) and hero or beast
    if live(winner) then winner:stop() end
    pointer.clear()
    trace('END round=%d result=%s hero=%d monster=%d hits=%d counters=%d',round,stage,hp(hero),hp(beast),hits,counters)
    refresh()
end
local function attack(reason)
    if stage~='fight' or not live(hero) or not live(beast) then return end
    pointer.clear()
    if order~='attack' then hero:attack_target(beast,0) end
    order,aim,dest='attack',false,nil
    trace('ATTACK round=%d reason=%s',round,reason)
    refresh()
end
local last_moving=0
local function move(p)
    last_moving=now()
    local function limit(n) return math.min(3500,math.max(-3500,n)) end
    dest=y3.point.create(limit(p:get_x()),limit(p:get_y()))
    order,aim,selected='move',false,'hero'
    hero:move_to_pos(dest,0)
    local fx,detail=pointer.mark(dest,player,cx,cy)
    trace('MOVE round=%d x=%.1f y=%.1f marker=%s fx=%s',round,dest:get_x(),dest:get_y(),tostring(fx~=nil),tostring(detail))
    refresh()
end
local pending={}
local function command(k)
    pending={}
    if k=='R' then reset(); return end
    if (stage~='fight' and stage~='field') or not live(hero) then return end
    if k=='SPACE' then
        if stage=='field' then release() else attack('command') end
    elseif k=='M' then
        aim=not aim
    elseif k=='S' then
        pointer.clear()
        order,aim,dest,selected='stop',false,nil,'hero'
        hero:stop()
    end
    refresh()
end
local function mine(d) return d.player and d.player:get_id()==1 end
local function click(button,d)
    if not mine(d) or d.is_click_swallowed_by_ui or not live(hero) then return end
    if stage~='field' and stage~='fight' then return end
    local p=d.pointing_world_pos
    local hit,part=pointer.hit(beast,p,player,scale,d.unit)
    if button=='LEFT' and not aim then
        if hit then selected='enemy' else selected='hero' end
        trace('SELECT round=%d unit=%s part=%s',round,selected,part)
        refresh()
    elseif hit and not aim then attack(part)
    elseif p then move(p) end
end
-- 同一次鼠标按下可以同时产生单位和地面事件。只分发一次，优先原生拾取。

local function queue(button,d,is_unit)
    if not mine(d) or d.is_click_swallowed_by_ui then return end
    local item=pending[button]
    if not item then
        item={round=round}
        pending[button]=item
        y3.timer.wait(.01,function()
            if pending[button]~=item then return end
            pending[button]=nil
            if item.round==round then click(button,item) end
        end)
    end
    item.player=d.player
    if is_unit then item.unit=d.unit else item.pointing_world_pos=d.pointing_world_pos end
end
local function on_hit(_,d)
    if stage~='fight' or not d.source_unit then return end
    local dst=d.target_unit or d.unit
    if not dst then return end
    local src=d.source_unit:get_id()
    if src==hero:get_id() and dst:get_id()==beast:get_id() then
        hits=hits+1
        hunt('retaliate')
    elseif src==beast:get_id() and dst:get_id()==hero:get_id() then
        counters=counters+1
    else return end
    trace('HIT round=%d by=%s hero=%d monster=%d',round,src==hero:get_id() and 'hero' or 'enemy',hp(hero),hp(beast))
    paint()
end
local function tick()
    finish()
    if (stage~='fight' and stage~='field') or not live(hero) then return end
    follow()
    if order=='move' and hero:is_moving() then last_moving=now() end
    if order=='move' and dest and (dist(hero:get_point(),dest)<42 or now()-last_moving>.65) then
        order,dest,allow_auto='idle',nil,now()+.8
    end
    if stage=='fight' and order=='idle' and counters>0 and now()>=allow_auto and
        live(beast) and dist(hero:get_point(),beast:get_point())<320 then attack('auto') end
    paint()
end
local function start()
    if started then return end
    started=true
    player,enemy=y3.player(1),y3.player(31)
    y3.game.set_globale_view(true)
    y3.game.toggle_day_night_time(false)
    player:set_mouse_click_selection(false)
    player:set_mouse_drag_selection(false)
    player:set_mouse_wheel(false)
    y3.camera.get_by_res_id(9999):apply(player,0)
    GameAPI.set_global_visibility_of_billboard(true)
    GameAPI.open_background_music(player.handle,false)
    GameAPI.open_battle_music(player.handle,false)
    local ok,result=xpcall(function() return panel(player,command) end,debug.traceback)
    if ok then hud=result else trace('HUD_ERROR %s',tostring(result)) end
    for _,b in ipairs({'LEFT','RIGHT'}) do
        y3.game:event('鼠标-按下',b,function(_,d) queue(b,d,false) end)
        y3.game:event('鼠标-按下单位',b,function(_,d) queue(b,d,true) end)
    end
    for _,k in ipairs({'SPACE','M','S','R'}) do
        y3.game:event('键盘-按下',k,function(_,d) if mine(d) then command(k) end end)
    end
    y3.game:event('单位-受到伤害后',on_hit)
    y3.game:event('单位-死亡',function() finish() end)
    reset()
    y3.timer.wait(.35,camera)
    y3.timer.loop(.09,tick,'Abyss training')
end
trace('BOOT')
y3.game:event('游戏-初始化',function() y3.timer.wait(.55,start) end)
y3.timer.wait(1.2,start)
