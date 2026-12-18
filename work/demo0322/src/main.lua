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
local scale = 1.20
local camera = require 'camera02'
local wall = require 'wall'
local catalog = require 'buildings'
local nextHeal=0
local exclusive=false
local building, placed, notice = false, false, nil
local checklist=require 'checklist'
local hudBlocked
local function onHud() return hudBlocked and hudBlocked() or false end
local function blocked() return camera.blocked() or onHud() end
local lastF1 = -1
local function trace(fmt,...)
    log.info('[Abyss0322] '..string.format(fmt,...))
end
local function now() return y3.game.current_game_run_time() end
-- 窗口模式只在本图单人启动或 F8 时切换。请求成功并不代表引擎已执行。
local windowRequest,windowSerial='none',0
local function dimensions()
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local function screen(fn)
        if not fn then return 0 end
        local ok,n=pcall(fn)
        return ok and type(n)=='number' and n>0 and n or 0
    end
    return w or 0,h or 0,screen(y3.ui.get_screen_width),screen(y3.ui.get_screen_height)
end
local function fitWindow(toggle)
    if not y3.sync.isSingleMode() then return end
    windowSerial=windowSerial+1
    local id=windowSerial
    local mode=toggle and not exclusive and 'full_screen' or 'window_mode_full_screen'
    local ok=pcall(y3.ui.set_window_mode,player,mode)
    windowRequest=ok and mode or 'failed'
    if ok then exclusive=mode=='full_screen' end
    trace('WINDOW request=%s accepted=%s',mode,tostring(ok))
    y3.timer.wait(.85,function()
        if id~=windowSerial then return end
        local w,h,sw,sh=dimensions()
        trace('VIEW width=%d height=%d screen=%dx%d requested=%s',w,h,sw,sh,windowRequest)
        -- 仅当窗口已经和屏幕等宽、上下仍有窄边时，尝试一次全屏。
        -- 如果用户主动切换过、读不到屏高或多屏规格不同，不继续切换。
        if not toggle and not exclusive and sw>0 and sh>0 and math.abs(sw-w)<=2
            and sh-h>2 and sh-h<=sh*.12 then
            fitWindow(true)
        end
    end)
end
local function feedbackContext(index)
    local w,h,sw,sh=dimensions()
    local ctx=('round=%d stage=%s t=%.2f view=%dx%d screen=%dx%d request=%s action=%s build=%s walls=%d cores=%d wood=%d')
        :format(round,stage,now(),w,h,sw,sh,windowRequest,order,tostring(building),wall.count(),wall.count('core'),wall.wood())
    if index<=4 and camera.edgeReport then
        local ok,s=pcall(camera.edgeReport)
        if ok and type(s)=='string' and #s<=480 and s:match('^[ -~]+$') then ctx=ctx..' '..s end
    end
    return ctx
end

local function live(u) return u and u:is_exist() and u:is_alive() end
local function hp(u) return live(u) and math.max(0, math.ceil(u:get_hp())) or 0 end
local function xy(u)
    local p=u:get_point()
    return p:get_x(),p:get_y()
end
local function dist(a,b)
    return ((a:get_x()-b:get_x())^2+(a:get_y()-b:get_y())^2)^.5
end
local function outline(u,on,r,g,b)
    if not live(u) then return end
    if on then u:set_outlined_color(r,g,b) end
    u:set_outline_visible(on)
end
local function paint()
    if not hud then return end
    local ok,e=pcall(hud,stage,order,selected,hp(hero),hp(beast),aim,hunting,building,wall.count(),(building and wall.status()) or notice,wall.wood(),wall.count('core'),wall.kind(),stage=='fight' and wall.nearCore(hero),hero,beast)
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
    building,placed,notice=false,false,nil
    wall.reset()
    round=round+1
    pointer.clear()
    if hero and hero:is_exist() then hero:remove() end
    if beast and beast:is_exist() then beast:remove() end
    beast,hunting,hits,counters,dest,allow_auto,aim=nil,false,0,0,nil,0,false
    hero=spawn(player,520010,-260,105,112,1.28,160,36)
    hero:remove_ability_by_key('命令',520101)
    stage,order,selected='field','idle','hero'
    lastF1=-1
    camera.reset()
    refresh()
    trace('READY round=%d hero=%d hp=%d solo=true',round,hero:get_id(),hp(hero))
end
local function hunt(reason)
    if stage~='fight' or hunting or not live(hero) or not live(beast) then return end
    hunting=true
    if not wall.hunt(beast,hero) then beast:attack_target(hero,0) end
    trace('HUNT round=%d reason=%s',round,reason)
    paint()
end
local function release()
    if stage~='field' or not live(hero) then return end
    local x,y=xy(hero)
    -- 只看角色与可玩边界，移镜不影响刷怪。
    local dx,dy=520,-210
    if placed then dx,dy=wall.spawnOffset(hero) end
    if x+dx>3500 then dx=-dx end
    if y+dy< -3500 then dy=-dy end
    local p=y3.point.create(x+dx,y+dy)
    beast=spawn(enemy,520020,x+dx,y+dy,p:get_angle_with(hero:get_point()),scale,162,18)
    local generation=round
    stage,aim='fight',false
    nextHeal=now()+1
    trace('RELEASE round=%d monster=%d hp=%d hostile=%s',round,beast:get_id(),hp(beast),tostring(hero:is_enemy(beast)))
    y3.timer.wait(1,function() if generation==round then hunt('opening') end end)
    refresh()
end
local function finish()
    if stage~='fight' or (live(hero) and live(beast)) then return end
    stage,order,dest,aim=live(hero) and 'win' or 'loss','idle',nil,false
    selected='hero'
    local winner=live(hero) and hero or beast
    wall.stop(hero)
    wall.stop(beast)
    if live(winner) then winner:stop() end
    pointer.clear()
    trace('END round=%d result=%s hero=%d monster=%d hits=%d counters=%d',round,stage,hp(hero),hp(beast),hits,counters)
    refresh()
end
local function attack(reason)
    if stage~='fight' or not live(hero) or not live(beast) then return end
    pointer.clear()
    if order~='attack' and not wall.attack(hero,beast) then hero:attack_target(beast,0) end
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
    local routed,actual=wall.move(hero,dest)
    if not routed then hero:move_to_pos(dest,0)
    elseif actual then dest=actual end
    local fx,detail=pointer.mark(dest,player)
    trace('MOVE round=%d x=%.1f y=%.1f marker=%s fx=%s',round,dest:get_x(),dest:get_y(),tostring(fx~=nil),tostring(detail))
    refresh()
end
local pending={}
local function cancelBuild()
    if building then
        building,notice=false,nil
        wall.cancel()
        refresh()
    end
end
local function command(k)
    pending={}
    if k=='F8' then camera.toggle('camera'); return end
    if k=='F7' then camera.toggle('list'); return end
    if k=='ESCAPE' and camera.escape() then return end
    if camera.typing() then return end
    if k=='R' then reset(); return end
    if k=='HERO' then selected='hero'; aim=false; refresh(); return end
    if (stage~='fight' and stage~='field') or not live(hero) then return end
    if (k=='Q' or k=='E') and building=='menu' then
        local kind=k=='E' and 'core' or 'wall'
        local ok,reason=wall.begin(player,hero,kind)
        if ok then building,notice='preview',nil else notice=reason or '不可建造' end
        refresh()
        return
    end
    if k=='T' and building=='preview' then
        if wall.kind()=='wall' and wall.count()==0 then wall.rotate();notice=nil end
        refresh()
        return
    end
    if k=='B' and stage=='field' then
        if wall.wood()<=0 then return end
        if building then cancelBuild(); return end
        aim,order,selected,dest=false,'idle','hero',nil
        pointer.clear()
        hero:stop()
        wall.stop(hero)
        building='menu'
        refresh()
        return
    end
    if k=='Q' or k=='E' or k=='T' then return end
    if building and k=='SPACE' then return end
    if k~='F1' then cancelBuild() end
    if k=='F1' then
        local t=now()
        selected='hero'
        if t-lastF1<=.36 then
            camera.center()
            lastF1=-1
            trace('CENTER round=%d',round)
        else lastF1=t end
    elseif k=='SPACE' then
        if stage=='field' then release() else attack('command') end
    elseif k=='M' then
        aim=not aim
    elseif k=='S' then
        pointer.clear()
        wall.stop(hero)
        order,aim,dest,selected='stop',false,nil,'hero'
        hero:stop()
    end
    refresh()
end
local function mine(d) return d.player and d.player:get_id()==1 end
local function click(button,d)
    if not mine(d) or d.blocked or blocked() or not live(hero) then return end
    if camera.typing() then camera.escape() end
    if stage~='field' and stage~='fight' then return end
    local p=d.pointing_world_pos
    if building then
        if button=='RIGHT' then cancelBuild(); return end
        if building~='preview' or not p then return end
        local generation=round
        building,notice='work',nil
        local ok,reason=wall.place(p,function(done,why)
            if generation~=round or building~='work' then return end
            building,placed,notice=false,wall.count()>0,nil
            trace('BUILD round=%d success=%s count=%d',round,tostring(done),wall.count())
            if not done then trace('CANCEL %s',tostring(why)) end
            refresh()
        end)
        if not ok then building,notice='preview',reason or '换个位置再试' end
        refresh()
        return
    end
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
    if not mine(d) then return end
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
    -- 单位事件没有吞点字段，需等同次地面事件后统一判定。
    item.blocked=item.blocked or d.is_click_swallowed_by_ui or blocked()
    if is_unit then item.unit=d.unit else item.pointing_world_pos=d.pointing_world_pos end
end
local function on_hit(_,d)
    if stage~='fight' or not d.source_unit or d.damage==0 then return end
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
    if (stage~='fight' and stage~='field') or not live(hero) then paint(); return end
    if stage=='fight' and now()>=nextHeal then
        nextHeal=nextHeal+1
        if wall.nearCore(hero) and hero:get_hp()<160 then
            local before=hero:get_hp()
            hero:set_hp(math.min(160,before+catalog.core.heal))
            trace('HEAL round=%d before=%.1f after=%.1f',round,before,hero:get_hp())
        end
    end
    if order=='move' and (hero:is_moving() or wall.busy(hero)) then last_moving=now() end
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
    fitWindow(false)
    y3.game.set_globale_view(true)
    y3.game.toggle_day_night_time(false)
    player:set_mouse_click_selection(false)
    player:set_mouse_drag_selection(false)
    player:set_mouse_wheel(false)
    y3.camera.get_by_res_id(9999):apply(player,0)
    camera.init(player,function() return hero end,onHud,function() command('R') end,function() fitWindow(true) end)
    GameAPI.set_global_visibility_of_billboard(true)
    GameAPI.open_background_music(player.handle,false)
    GameAPI.open_battle_music(player.handle,false)
    local ok,result,guard=xpcall(function() return panel(player,function(k)
        if camera.typing() then camera.escape() end
        command(k)
        -- 命令卡回调可能插在地面和单位事件之间。屏蔽同帧后到的单位事件。
        local barrier={blocked=true}
        pending.LEFT=barrier
        y3.timer.wait(.01,function()
            if pending.LEFT==barrier then pending.LEFT=nil end
        end)
    end) end,debug.traceback)
    if ok then hud,hudBlocked=result,guard else trace('HUD_ERROR %s',tostring(result)) end
    local ready,err=pcall(checklist.init,player,feedbackContext)
    if not ready then trace('LIST_ERROR %s',tostring(err)) end
    for _,b in ipairs({'LEFT','RIGHT'}) do
        y3.game:event('鼠标-按下',b,function(_,d) queue(b,d,false) end)
        y3.game:event('鼠标-按下单位',b,function(_,d) queue(b,d,true) end)
    end
    for _,k in ipairs({'SPACE','M','S','R','B','Q','E','T','F7','F8','ESCAPE'}) do
        y3.game:event('键盘-按下',k,function(_,d) if mine(d) then command(k) end end)
    end
    y3.game:event('键盘-按下','F1',function(_,d)
        if mine(d) and not camera.typing() and camera.down() then command('F1') end
    end)
    y3.game:event('键盘-抬起','F1',function(_,d)
        if mine(d) then camera.up() end
    end)
    y3.game:event('单位-受到伤害后',on_hit)
    y3.game:event('单位-死亡',function() finish() end)
    reset()
    if ready then
        local shown,msg=pcall(camera.toggle,'list')
        if not shown then trace('CONSOLE_ERROR %s',tostring(msg)) end
    end
    y3.timer.loop(.09,tick,'Abyss training')
end
trace('BOOT')
y3.game:event('游戏-初始化',function() y3.timer.wait(.55,start) end)
y3.timer.wait(1.2,start)
