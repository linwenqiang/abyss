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
local camera = require 'camera02'
local wall = require 'wall'
local catalog = require 'buildings'
local lab=require 'lab'
local marks=require 'debug_marks'
local quit=require 'quit'
local cfg=require 'sandbox'
local grove=require 'grove'
local ai=require 'pack_ai'
local wave=cfg.wave
local maxLife,power=cfg.hero.hp,cfg.hero.attack
local hovered,hoverPoint,stats,seq,waves=nil,nil,{},0,0
local paused,deadline,nextWave,pauseLeft,clicked=false
local firstLeft
local function syncOptions()
    maxLife,power=cfg.hero.hp,cfg.hero.attack
    catalog.initialWood=cfg.world.wood
    catalog.free,catalog.instant=cfg.world.free==1,cfg.world.instant==1
end
local nextHeal=0
local exclusive=false
local building,notice=false,nil
local exitUntil=0
local hudBlocked
local function onHud() return lab.blocked() or hudBlocked and hudBlocked() or false end
local function blocked() return camera.blocked() or onHud() end
local lastF1 = -1
local function trace(fmt,...)
    log.info('[AbyssC] '..string.format(fmt,...))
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
local enemies,entries,pending={},{},{}
local total,info=1,{}
local beginAt,arrival,noticeUntil,nextSample,nextOrder,received,between
local focus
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
local function say(s)
    notice,noticeUntil=s,now()+1.65
end
local function aliveCount()
    local n=0
    for _,u in ipairs(enemies) do if live(u) then n=n+1 end end
    return n
end
local function find(u)
    if u then
        for _,v in ipairs(enemies) do if v:get_id()==u:get_id() then return v end end
    end
end
local function nearest()
    local best,r=nil,math.huge
    for _,u in ipairs(enemies) do
        if live(u) then
            local d=dist(hero:get_point(),u:get_point())
            if d<r then best,r=u,d end
        end
    end
    return best,r
end
-- 施工后给两局提供同一个可见参照。标记不吞输入，不传送，也不改变右键落点。
local homeMark
local function markStart()
    if (stage~='prep' and stage~='ready') or building or not live(hero) or dist(hero:get_point(),y3.point.create(-260,105))<110 then
        if homeMark then homeMark:set_visible(false) end
        return
    end
    local x,y=y3.game.world_pos_to_camera_pos(y3.point.create(-260,105))
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    if not x or not y or h<=0 or x<0 or x>w or y<h*.17 or y>h*.92 then
        if homeMark then homeMark:set_visible(false) end
        return
    end
    if not homeMark then
        homeMark=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
        homeMark:set_intercepts_operations(false)
        homeMark:set_anchor(.5,.5)
        homeMark:set_ui_size(120,58)
        homeMark:set_z_order(36)
        homeMark:set_font_size(19)
        homeMark:set_text_alignment('中','中')
        homeMark:set_text_color(255,224,144,235)
        homeMark:set_text('◇ 起点')
    end
    homeMark:set_pos(x*1080/h+21,y*1080/h)
    homeMark:set_visible(true)
end

local card=require 'inspect_card'
local object
local function selectObject(kind,item)
    if selected=='wood' and object then outline(object.u,false,0,0,0) end
    if selected=='building' and object then outline(object.unit,false,0,0,0) end
    selected,object=kind,item
    if kind=='wood' then outline(item.u,true,91,228,255) end
    if kind=='building' then outline(item.unit,true,91,228,255) end
    focus=kind=='enemy' and item or nil
    wall.highlight(kind=='building' and item or nil)
    cfg.selected=nil
    if kind=='enemy' and stats[item] then
        local d=stats[item]
        cfg.link(d.id,d.values,function() return stats[item]==d and live(item) end)
        cfg.selected.label=cfg.names[d.id]..' '..d.index
    elseif kind=='wood' then
        cfg.link('wood',cfg.wood,function() return true end)
    elseif kind=='building' then
        local d=wall.details(item)
        if d.valid and not d.working then
            cfg.link(d.kind,d.spec,function() return wall.details(item).valid end)
        end
    elseif kind=='hero' and item then cfg.link('hero',cfg.hero,function() return true end) end
end
local function harvest(n)
    if n and grove.begin(n,now()) then
        order,beast,aim,dest='harvest',nil,false,nil
        selectObject('wood',n)
        pointer.clear()
    end
end
local function paint()
    syncOptions()
    markStart()
    info.delay=wave.delay
    info.seconds=catalog.wall.seconds
    if not hud then return end
    if notice and now()>=noticeUntil then notice=nil end
    info.confirmExit=now()<exitUntil
    if selected=='building' then
        local d=wall.details(object)
        if not d.valid then selectObject('hero')
        elseif not d.working and not cfg.selected then selectObject('building',object) end
    elseif selected=='enemy' and not live(object) then selectObject('hero') end
    info.card=card(hero,selected,object,stats,order,building,now(),live)
    info.heroCard=selected=='hero' and info.card or card(hero,'hero',hero,stats,order,building,now(),live)
    info.canHarvest=selected=='wood' and object and not object.station and object.left>0
    info.panel=camera.expanded() or lab.open
    info.wave=stage=='ready' and waves+1 or math.max(1,waves)
    info.pause,info.total,info.queue=paused,total,wall.queueCount()
    info.enemy=stage=='fight' and info.activeName or cfg.names[cfg.types[wave.kind]]
    info.alive=aliveCount()
    lab.phase(stage=='fight' and ('战斗中 '..info.alive..'只') or stage=='lose' and '已倒下' or deadline and '等待来敌' or '准备中')
    info.woodRate=grove.rate
    info.remaining=deadline and math.max(0,deadline-now()) or (stage=='ready' and nextWave and math.max(0,nextWave-now()) or nil)
    info.next=nextWave and math.max(0,nextWave-now()) or nil
    local target=order=='attack' and live(beast) and stats[beast]
    info.attackingFocus=target and focus==beast or false
    info.lock=target and ((info.hit==beast and now()<info.hitUntil and '命中 ' or '锁定 ')..cfg.names[target.id]..' '..target.index..' · '..hp(beast)..' 血') or nil
    local current=live(focus) and focus or live(beast) and beast or (live(hero) and nearest() or nil)
    local ok,e=pcall(hud,stage,order,selected,hp(hero),hp(current),aim,hunting,building,wall.count(),
        notice or (building and wall.status() or nil),wall.wood(),wall.count('core'),wall.kind(),
        stage=='fight' and wall.nearCore(hero),hero,current,info)
    if not ok then trace('HUD_ERROR %s',tostring(e)); hud=nil end
end
local function outlines()
    for _,u in ipairs(enemies) do
        local locked=order=='attack' and u==beast
        if locked then outline(u,true,255,185,36)
        elseif hovered==u then outline(u,true,255,50,27)
        else outline(u,selected=='enemy' and u==focus,91,228,255) end
    end
end
local function refresh()
    outlines()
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

local function entryPoints()
    local function point(x,y) return y3.point.create(x,y) end
    local east,north={},{}
    for i,delta in ipairs({0,225,-225,450,-450,675}) do
        east[i]=point(1050,105+delta)
        north[i]=point(-260+delta,1380)
    end
    local front,back=east,north
    if wave.dir==2 or (wave.dir==3 and waves%2==1) then front,back=north,east end
    entries={}
    for _,set in ipairs({front,back}) do for _,p in ipairs(set) do entries[#entries+1]=p end end
    wall.configure(enemies,entries,math.min(total,6))
end
local function held()
    return player:is_key_pressed('LSHIFT') or player:is_key_pressed('RSHIFT')
end
local function reset()
    marks.clear()
    lab.resume()
    exitUntil=0
    selectObject('hero')
    stage='reset'
    syncOptions()
    y3.game.set_game_speed(cfg.world.speed)
    hovered,hoverPoint,focus,cfg.selected=nil,nil,nil,nil
    paused,deadline,nextWave,pauseLeft,firstLeft=false,nil,nil,nil,nil
    lab.paused(false)
    pointer.hover(player,nil)
    round=round+1
    building,notice,beginAt,arrival,received=false,nil,nil,nil,nil
    pending={}
    wall.reset()
    pointer.clear()
    if hero and hero:is_exist() then hero:remove() end
    for _,u in ipairs(enemies) do if u:is_exist() then u:remove() end end
    enemies,stats,total,waves,seq={}, {},wave.count,0,0
    entryPoints()
    beast,hunting,hits,counters,dest,allow_auto,aim=nil,false,0,0,nil,0,false
    nextOrder,nextSample,between=0,0,0
    info={total=total,alive=0,elapsed=0,heal=0}
    hero=spawn(player,520010,-260,105,112,1.28,maxLife,power)
    hero:remove_ability_by_key('命令',520101)
    stats[hero]={values=cfg.hero}
    ai.apply(hero,stats[hero])
    grove.reset(player,hero,say)
    stage,order,selected='ready','idle','hero'
    lastF1=-1
    camera.reset()
    refresh()
    trace('READY round=%d hero=%d hp=%d wood=%d',round,hero:get_id(),hp(hero),wall.wood())
end
local function release(t,kind,amount)
    if not live(hero) or stage=='reset' then return end
    local function retry(message)
        say(message)
        deadline,firstLeft=nil,nil
        if wave.auto==1 and not paused then nextWave=t+wave.period end
    end
    if not cfg.names[kind] then kind=cfg.types[wave.kind] end
    amount=math.min(amount or total,24-aliveCount())
    if amount<=0 then retry('场上已有 24 只 · 可清怪'); return end
    entryPoints()
    local created=0
    for i=1,amount do
        local p
        for trial=0,29 do
            local a=entries[(i+trial-1)%6+1]
            local off=math.floor((i+trial-1)/6)*230
            local q=y3.point.create(a:get_x()+(a:get_x()==1050 and off or 0),a:get_y()+(a:get_y()==1380 and off or 0))
            local ok=dist(hero:get_point(),q)>160 and wall.lineClear(a,q)
            for _,other in ipairs(enemies) do if live(other) and dist(other:get_point(),q)<205 then ok=false; break end end
            if ok then p=q;break end
        end
        if not p then break end
        local id=kind=='mixed' and cfg.types[(i-1)%3+1] or kind
        local v=cfg.copy(cfg[id])
        local u=spawn(enemy,520020,p:get_x(),p:get_y(),p:get_angle_with(hero:get_point()),v.scale,v.hp,v.attack)
        seq=seq+1
        stats[u]={index=seq,id=id,values=v}
        enemies[#enemies+1]=u
        ai.apply(u,stats[u])
        if id=='spit' then y3.game.set_object_color(u,119,244,78,64,1)
        elseif id=='bug' then y3.game.set_object_color(u,246,157,56,62,1) end
        created=created+1
        trace('RELEASE round=%d type=%s slot=%d id=%d x=%.1f y=%.1f',round,id,seq,u:get_id(),xy(u))
    end
    deadline,firstLeft=nil,nil
    if created==0 then retry('入口拥挤 · 稍后再试');return end
    if stage~='fight' then arrival,nextHeal,received=t,t+1,nil; info.first=nil end
    beginAt=beginAt or t
    stage,waves='fight',waves+1
    entryPoints()
    info.activeName=cfg.names[kind]
    if wave.auto==1 then
        if paused then pauseLeft=wave.period else nextWave=t+wave.period end
    else nextWave=nil end
    if created<amount then say('入口拥挤 · 已入场 '..created..' 只') end
    refresh()
end
local function finish()
    if stage~='fight' then return end
    if live(hero) then
        if focus and not live(focus) then selectObject('hero') end
        if beast and not live(beast) then
            beast=nil
            if order=='attack' then wall.stop(hero);hero:stop();order='idle' end
        end
        if aliveCount()==0 then
            stage,hunting='ready',false
            say('已守住本波')
            entryPoints()
        end
        return
    end
    selectObject('hero')
    stage,order,dest,aim='lose','idle',nil,false
    selected,building,notice,hunting,pending='hero',false,nil,false,{}
    deadline,nextWave=nil,nil
    grove.stop()
    marks.clear()
    grove.hide()
    wall.cancel()
    wall.stop(hero)
    for _,u in ipairs(enemies) do wall.stop(u); if live(u) then u:stop() end end
    pointer.clear()
    trace('END round=%d waves=%d hero=0 alive=%d',round,waves,aliveCount())
    refresh()
end
local function attack(u,reason)
    if stage~='fight' or building=='work' or not live(hero) or not live(u) then return end
    grove.stop()
    if reason~='auto' then selectObject('enemy',u) end
    pointer.clear()
    local previous=order=='attack' and beast
    if previous~=u then info.hit=nil end
    beast,order,aim,dest=u,'attack',false,nil
    if previous and previous~=u then
        -- 先换锁定，再取消旧指令。已经发出的上一刀由 guardHit 核对受击者。
        wall.stop(hero)
        hero:stop()
        trace('SWITCH round=%d old=%d target=%d',round,previous:get_id(),u:get_id())
    end
    wall.attack(hero,u)
    trace('ATTACK round=%d target=%d reason=%s',round,u:get_id(),reason)
    refresh()
end
local last_moving=0
local function move(p)
    grove.stop()
    selectObject('hero')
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

local function cancelBuild(keepMenu)
    local cost=wall.wood()
    building,notice,aim=keepMenu and 'menu' or false,nil,false
    wall.cancel()
    if wall.wood()>cost then say(('已取消 · 退回 %d 木'):format(wall.wood()-cost)) end
    refresh()
end
local function selecting() return stage=='ready' or stage=='prep' end
local function choose(n)
    if not selecting() or not n or n<1 or n>12 then return end
    lab.quantity(n)
    total=wave.count
    entryPoints()
    paint()
end
local function launch()
    if not selecting() or not live(hero) then return end
    if paused then say('请在沙盒规则中恢复出怪');return end
    if deadline or nextWave or wave.delay<=0 then release(now())
    else deadline=now()+wave.delay end
end
local function change(id,key,v,old,mode,target)
    info.revision=(info.revision or 0)+1
    syncOptions()
    if id=='world' then
        if key=='wood' then wall.addWood(v-old)
        elseif key=='speed' then y3.game.set_game_speed(v) end
    elseif id=='hero' then
        if live(hero) then ai.apply(hero,stats[hero],0,key) end
    elseif id=='wave' then
        if key=='count' then total=v; entryPoints() end
        if key=='dir' then entryPoints() end
        if key=='delay' and deadline then deadline=now()+v end
        if key=='delay' and firstLeft then firstLeft=v end
        if key=='auto' or key=='period' then
            nextWave,pauseLeft=nil,nil
            if wave.auto==1 and waves>0 then
                if paused then pauseLeft=wave.period else nextWave=now()+wave.period end
            end
        end
    elseif mode~='future' then
        local function update(t)
            if mode=='single' and t~=(target or cfg.selected and cfg.selected.values) then return false end
            t[key]=v
            return true
        end
        if cfg.names[id] then
            for _,u in ipairs(enemies) do
                local d=stats[u]
                if live(u) and d.id==id and update(d.values) then ai.apply(u,d,d.appliedSlow,key) end
            end
        elseif catalog[id] then
            for _,w in ipairs(wall.list(id)) do update(w.spec) end
        end
    end
    trace('EDIT id=%s key=%s value=%g scope=%s',id,key,v,mode or 'all')
end
local function action(k,id)
    if k=='scope' then return end
    if k=='instances' then
        local result={}
        if cfg.names[id] then
            for _,u in ipairs(enemies) do
                if live(u) and stats[u] and stats[u].id==id then result[#result+1]=stats[u].values end
            end
        elseif catalog[id] then
            for _,w in ipairs(wall.list(id)) do result[#result+1]=w.spec end
        end
        return result
    end
    if k=='window' then fitWindow(true);return end
    if k=='readout' then
        local u=live(focus) and focus or selected=='hero' and live(hero) and hero
        if u and stats[u] and (stats[u].id or 'hero')==id then
            return ('生命 %d/%d   攻击 %g   移速 %.0f'):format(math.ceil(u:get_hp()),math.ceil(u:get_attr('最大生命')),u:get_attr('物理攻击'),u:get_attr('移动速度')*(stats[u].unitSpeed or 1))
        end
        return ''
    end
    if k=='reset' then reset();return end
    if not live(hero) then say('请按 R 重开');return end
    if k=='heal' then hero:set_hp(hero:get_attr('最大生命'));say('生命已恢复')
    elseif k=='immediate' then release(now())
    elseif k=='one' or k=='spawn' then release(now(),id,k=='one' and 1 or total)
    elseif k=='clear' then
        local previous=enemies
        enemies={}
        wall.configure(enemies,entries,math.min(6,total))
        for _,u in ipairs(previous) do wall.stop(u);stats[u]=nil; if u:is_exist() then u:remove() end end
        if order=='attack' then wall.stop(hero);hero:stop();order='idle' end
        beast,received,hovered,focus=nil,nil,nil,nil
        if selected=='enemy' then selectObject('hero') end
        stage,hunting,deadline,nextWave,pauseLeft,firstLeft='ready',false,nil,nil,nil,nil
        say('已清怪')
    elseif k=='wood' then wall.addWood(10);say('木材 +10')
    elseif k=='pause' then
        paused=not paused
        if paused then
            pauseLeft=nextWave and math.max(.1,nextWave-now())
            firstLeft=deadline and math.max(.1,deadline-now())
            nextWave,deadline=nil,nil
        else
            if pauseLeft then nextWave=now()+pauseLeft end
            if firstLeft then deadline=now()+firstLeft end
            firstLeft,pauseLeft=nil,nil
        end
        return paused
    end
    refresh()
end
local hot={Q='wall',W='core',E='station',D='tower',G='trap',V='burst'}
local function preview(kind,yaw)
    local can,why=wall.canBuild(kind)
    if not can then say(why); return end
    aim=false
    if building=='preview' and wall.kind()==kind then return end
    if building=='preview' then wall.cancel() end
    syncOptions()
    local ok,reason=wall.begin(player,hero,kind,yaw)
    if ok then building,notice='preview',nil
    else building='menu'; say(reason or '不可建造') end
    trace('PREVIEW round=%d kind=%s ok=%s',round,kind,tostring(ok))
end
local function command(k)
    pending={}
    if k=='EXIT' and not y3.sync.isSingleMode() then
        say('多人模式请用 Alt+F4 退出');paint();return
    end
    if k=='EXIT' then
        lab.resume()
        if now()<exitUntil then
            exitUntil=0
            trace('EXIT_REQUEST')
            local ok,err=pcall(quit.request)
            if ok then trace('EXIT_SENT');say('正在退出，若无响应请按 Alt+F4') end
            if not ok then trace('EXIT_ERROR %s',tostring(err)); say('请用 Play.cmd 启动，或按 Alt+F4') end
        else
            exitUntil=now()+4
        end
        paint();return
    end
    if exitUntil>now() then
        exitUntil=0
        paint()
        if k=='ESCAPE' then return end
    end
    if (k=='F7' or k=='F8' or k=='RULES' or k=='OBJECT' or k=='WAVE') and not y3.sync.isSingleMode() then
        say('调试面板仅限单人沙盒');paint();return
    end
    if k=='OBJECT' and cfg.selected and cfg.selected.valid() then
        camera.close()
        if lab.open then lab.close() end
        lab.toggle(cfg.selected.id)
        paint();return
    end
    if k=='WAVE' then
        camera.close()
        if lab.open then lab.close() end
        lab.toggle('wave')
        paint();return
    end
    if k=='RULES' or k=='F7' or k=='F8' then
        camera.close()
        if lab.open then lab.close()
        else lab.toggle(k~='RULES' and cfg.selected and cfg.selected.valid() and cfg.selected.id or 'home') end
        paint();return
    end
    if k=='ESCAPE' and lab.escape() then return end
    if lab.typing() or lab.captured() or lab.frozen then return end
    if k=='ESCAPE' and camera.escape() then paint(); return end
    if camera.typing() then return end
    if k=='R' then reset(); return end
    if k=='HERO' then selectObject('hero',hero); aim=false; refresh(); return end
    if k=='F1' and live(hero) then
        aim=false
        local t=now()
        selectObject('hero',hero)
        if t-lastF1<=.36 then camera.center();lastF1=-1;trace('CENTER round=%d',round)
        else lastF1=t end
        refresh()
        return
    end
    if (not selecting() and stage~='fight') or not live(hero) then return end
    if y3.sync.isSingleMode() and (k:match('^KEY_[1-5]$') or k:match('^NUM_[1-5]$')) then choose(tonumber(k:sub(-1))); return end
    if k=='SPACE' and selecting() then launch(); return end
    if k=='ESCAPE' and aim then aim=false; refresh(); return end
    if k=='ESCAPE' and not building then selectObject('hero');refresh();return end
    if k=='S' and building=='work' then say('施工中，按 B 取消');paint();return end
    if k=='S' and building=='preview' then cancelBuild(true) end
    if building and k~='S' then
        if k=='ESCAPE' and building=='work' then say('按 B 取消施工');paint();return end
        if k=='B' or k=='ESCAPE' then cancelBuild(k=='ESCAPE' and building=='preview');return end
        if k=='SPACE' and stage=='fight' then
            if building=='work' then say('施工中，按 B 取消');paint();return end
            cancelBuild(true)
            attack(live(focus) and focus or live(beast) and beast or nearest(),'command')
            return
        end
        if k=='M' and building~='work' then
            aim=not aim
        elseif hot[k] and building~='work' then
            preview(hot[k])
        elseif k=='T' and (building=='preview' or held()) and wall.kind()=='wall' then
            local ok,reason=wall.rotate()
            if ok then notice=nil else say(reason or '墙体无法旋转') end
        end
        refresh()
        return
    end
    if k=='GATHER' then
        if selected=='wood' then harvest(object)
        else aim=aim~='gather' and 'gather' or false end
    elseif k=='STRIKE' then
        if live(focus) then attack(focus,'command')
        else aim=aim~='strike' and 'strike' or false end
    elseif k=='B' then
        aim,notice,building=false,nil,'menu'
    elseif k=='SPACE' then
        attack(live(focus) and focus or live(beast) and beast or nearest(),'command')
    elseif k=='M' then aim=aim~=true
    elseif k=='S' then
        selectObject('hero')
        grove.stop()
        pointer.clear()
        wall.stop(hero)
        order,aim,dest,selected='stop',false,nil,'hero'
        hero:stop()
    end
    refresh()
end
local function mine(d) return d.player and d.player:get_id()==1 end
local function pick(d,p)
    local native=find(d.unit)
    if d.hot and live(d.hot) and p and d.hotPoint and dist(p,d.hotPoint)<22
       and pointer.hit(d.hot,p,player,stats[d.hot].values.scale) then return d.hot,'shown' end
    local best,part,r=nil,'ground',math.huge
    if p then
        for _,u in ipairs(enemies) do
            if live(u) then
                local hit,zone=pointer.hit(u,p,player,stats[u].values.scale)
                if hit then
                    local v=dist(u:get_point(),p)
                    if v<r then best,part,r=u,zone,v end
                end
            end
        end
    end
    if best then return best,part end
    if live(native) then return native,'native' end
    return nil,'ground'
end
local function hoverTick()
    local u,p
    if stage=='fight' and live(hero) and building~='work' and not aim and not camera.typing() and not lab.typing() and not blocked() then
        local ok,point=pcall(player.get_mouse_pos,player)
        if ok and point then u=pick({},point);if u then p=point end end
    end
    hoverPoint=p
    if hovered~=u then hovered=u;outlines() end
    pointer.hover(player,p,u and stats[u].index)
end
local function inspect(p,u)
    if u then selectObject('enemy',u);return end
    local w=wall.inspect(p)
    if w then selectObject('building',w);return end
    local n=grove.pick(p)
    if n then selectObject('wood',n);return end
    selectObject('hero',p and dist(p,hero:get_point())<=100 and hero or nil)
end
local function click(button,d)
    if not mine(d) or not live(hero) then return end
    local p=d.pointing_world_pos or d.fallback
    local winner,why=pick(d,p)
    local function uid(u) return u and u:get_id() or -1 end
    trace('CLICK seq=%d button=%s t=%.3f ui=%s p=%.1f,%.1f hover=%s native=%s resolved=%s reason=%s state=%s',
        d.seq,button,now(),tostring(d.blocked),p and p:get_x() or 0,p and p:get_y() or 0,uid(d.hot),uid(d.unit),uid(winner),why,tostring(building or order))
    if d.blocked or lab.frozen then return end
    exitUntil=0
    if lab.typing() or lab.captured() then lab.escape();return end
    if camera.typing() then camera.escape();return end
    if not selecting() and stage~='fight' then return end
    if button=='RIGHT' and building=='work' then
        say('施工中，按 B 取消并退回未完工费用');paint();return
    end
    if button=='RIGHT' and building then
        -- 菜单与英雄命令独立。先识别同一次按下的目标，再决定是否撤预览。
        local mode=building
        local tree=not winner and p and grove.pick(p)
        if mode~='menu' then cancelBuild(mode=='preview') end
        aim=false
        if winner then attack(winner,why)
        elseif tree and mode~='work' then harvest(tree)
        elseif mode=='menu' and p then move(p) end
        refresh();return
    end
    if aim and button=='RIGHT' then aim=false;refresh();return end
    if aim=='gather' or aim=='strike' then
        if aim=='gather' then
            local n=grove.pick(p)
            if n then harvest(n) else say('请选择活木') end
        elseif winner then attack(winner,why) else say('请选择敌人') end
        refresh();return
    end
    if building then
        if aim and p and building~='work' then move(p); return end
        if building=='work' and p and d.shift then
            local ok,why=wall.enqueue(p,wall.yaw())
            say(ok and ('队列 · '..wall.queueCount()..' 处') or why)
            refresh();return
        end
        if building~='preview' or (p and grove.pickBase(p)) then
            if p then inspect(p,winner);refresh() end
            return
        end
        if not p then say('未取得落点，请再点地面'); paint(); return end
        local generation,kind,yaw=round,wall.kind(),wall.yaw()
        building,notice='work',nil
        syncOptions()
        local before=wall.wood()
        local ok,reason=wall.place(p,function(done,why)
            if generation~=round or building~='work' then return end
            building='menu'
            if live(hero) and wall.canBuild(kind) and (kind=='wall' or held()) then preview(kind,yaw) end
            local msg=why or (done and '已完工' or '未完工')
            if not done and wall.wood()==before then msg=msg..' · 已退木' end
            say(msg)
            trace('BUILD round=%d success=%s count=%d wood=%d reason=%s',round,tostring(done),wall.count(),wall.wood(),tostring(why))
            refresh()
        end)
        trace('PLACE round=%d x=%.1f y=%.1f ok=%s why=%s',round,p:get_x(),p:get_y(),tostring(ok),tostring(reason))
        if not ok then building='preview';say(reason or '换个位置再试')
        else
            grove.stop()
            pointer.clear()
            order,dest,beast='idle',nil,nil
            if before>wall.wood() then say(('木材 −%d'):format(before-wall.wood())) end
            wall.shift(d.shift);trace('RESERVE round=%d cost=%d wood=%d',round,before-wall.wood(),wall.wood()) end
        refresh()
        return
    end
    local u,part=winner,why
    if button=='LEFT' and not aim then
        inspect(p,u)
        refresh()
    elseif u and not aim then attack(u,part)
    elseif p and not aim and grove.pick(p) then
        harvest(grove.pick(p))
        refresh()
    elseif p then move(p) end
end
-- 一个按下可能派发单位和地面两个事件。保存按下时的落点，不用下一帧的光标。
local function queue(button,d,is_unit)
    if not mine(d) then return end
    local item=pending[button]
    if not item then
        clicked=(clicked or 0)+1
        item={round=round,seq=clicked,hot=hovered,hotPoint=hoverPoint,shift=held()}
        pending[button]=item
        y3.timer.wait(.01,function()
            if pending[button]~=item then return end
            pending[button]=nil
            if item.round==round then click(button,item) end
        end)
    end
    item.player=d.player
    item.blocked=item.blocked or d.is_click_swallowed_by_ui or blocked()
    if is_unit then item.unit=d.unit else item.pointing_world_pos=d.pointing_world_pos end
    if not item.pointing_world_pos and not item.blocked then
        local valid,position=pcall(player.get_mouse_pos,player)
        if valid then item.fallback=position end
    end
    trace('RAW seq=%d t=%.3f unitEvent=%s ui=%s',item.seq or -1,now(),tostring(is_unit),tostring(item.blocked))
    if item.blocked and building=='preview' then trace('PREVIEW_UI round=%d',round) end
end
local function pair(d)
    local src,dst=d.source_unit,d.target_unit or d.unit
    if not hero or not src or not dst or stage=='reset' then return end
    if src:get_id()==hero:get_id() then return find(dst),true end
    if dst:get_id()==hero:get_id() then return find(src),false end
end
local function guardHit(_,d)
    local u,ours=pair(d)
    if not u then
        local src,dst=d.source_unit,d.target_unit or d.unit
        if hero and src and dst and (src:get_id()==hero:get_id() or dst:get_id()==hero:get_id()) then
            d.damage_instance:set_damage(0)
        end
        return
    end
    if ours and order=='attack' then
        -- 按下与地面、单位两种事件合并之间也可能结算上一刀。
        local item=pending.RIGHT
        local switching=item and item.round==round and not item.blocked and not aim
            and pick(item,item.pointing_world_pos or item.fallback)
        if u~=beast or (switching and switching~=u) then
            d.damage_instance:set_damage(0)
            trace('STALE round=%d ignored=%d target=%d',round,u:get_id(),(switching or beast):get_id())
            return
        end
    end
    if stage~='fight' or not live(hero) or not live(u)
        or (ours and (building=='work' or order=='stop' or order=='move' or order=='harvest'))
        or (not ours and (cfg.world.god==1 or now()-arrival<.25))
        or not wall.lineClear(hero:get_point(),u:get_point()) then
        d.damage_instance:set_damage(0)
    end
end
local function on_hit(_,d)
    if stage~='fight' or not d.damage or d.damage<=0 then return end
    local u,ours=pair(d)
    if not u then return end
    if ours then hits=hits+1;info.hit,info.hitUntil=u,now()+.55
    else
        if stats[u].id=='spit' then grove.bolt(u:get_point(),hero:get_point(),now(),math.ceil(d.damage),'spit') end
        counters=counters+1
        info.first=info.first or now()-arrival
        received=u
        trace('INCOMING round=%d id=%d elapsed=%.2f since_entry=%.2f heal_between=%.1f',
            round,u:get_id(),now()-beginAt,now()-arrival,between)
        between=0
    end
    trace('HIT round=%d by=%s id=%d hero=%d monster=%d',round,ours and 'hero' or 'enemy',u:get_id(),hp(hero),hp(u))
    paint()
end
local function sample(t)
    if t<nextSample then return end
    nextSample=t+.36
    local function pos(u)
        if not live(u) then return '-' end
        return ('%.0f,%.0f'):format(xy(u))
    end
    local points={}
    for i,u in ipairs(enemies) do points[i]=pos(u) end
    trace('PATH round=%d elapsed=%.2f hero=%s enemies=%s order=%s build=%s walls=%d',round,t-beginAt,
        pos(hero),table.concat(points,'/'),order,tostring(building),wall.count())
end
local function tick()
    syncOptions()
    finish()
    if (stage~='fight' and not selecting()) or not live(hero) then paint(); return end
    local t=now()
    info.elapsed=beginAt and t-beginAt or 0
    if deadline and t>=deadline or nextWave and t>=nextWave then release(t) end
    if building=='work' then wall.shift(held()) end
    grove.step(t,enemies,stats)
    if order=='harvest' and not grove.active then order='idle' end
    finish()
    if stage=='fight' and cfg.route then sample(t) end
    if stage=='fight' then
        if t>=nextHeal then
            nextHeal=nextHeal+1
            if wall.nearCore(hero) and hero:get_hp()<maxLife and aliveCount()>0 then
                local before=hero:get_hp()
                hero:set_hp(math.min(maxLife,before+wall.list('core')[1].spec.heal))
                local healed=math.max(0,hero:get_hp()-before)
                if healed>0 then say(('治疗 +%g'):format(healed)) end
                info.heal,between=info.heal+healed,between+healed
                trace('HEAL round=%d actual=%.1f total=%.1f',round,healed,info.heal)
            end
        end
        if t>=nextOrder then
            nextOrder=t+.15
            if t-arrival>=.25 then
                if not hunting then trace('HUNT round=%d count=%d',round,aliveCount()) end
                hunting=true
                ai.think(t,hero,enemies,stats)
            end
            if order=='attack' and live(beast) then wall.attack(hero,beast) end
        end
    end
    if order=='move' and (hero:is_moving() or wall.busy(hero)) then last_moving=t end
    if order=='move' and dest and t-last_moving>.65 and dist(hero:get_point(),dest)>=42 then say('通路受阻') end
    if order=='move' and dest and (dist(hero:get_point(),dest)<42 or t-last_moving>.65) then
        order,dest,allow_auto='idle',nil,t+.8
    end
    if stage=='fight' and building~='work' and order=='idle' and counters>0 and t>=allow_auto then
        local u,r=nearest()
        if live(received) and dist(hero:get_point(),received:get_point())<320 then u,r=received,0 end
        if u and r<320 then attack(u,'auto') end
    end
    grove.draw(t,enemies,stats,order=='attack' and beast,hovered,focus)
    marks.draw(player,hero,focus,stats,selected=='building' and object,order=='move' and dest)
    if #enemies>0 then
        for i=#enemies,1,-1 do
            local u=enemies[i]
            if not live(u) then
                wall.stop(u)
                stats[u]=nil
                table.remove(enemies,i)
                if u:is_exist() then u:remove() end
            end
        end
    end
    paint()
end
local function start()
    if started then return end
    started=true
    player,enemy=y3.player(1),y3.player(31)
    lab.init(player,cfg.spec,change,action)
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
        if lab.typing() then lab.escape() end
        command(k)
        -- 命令卡回调可能插在地面和单位事件之间。屏蔽同帧后到的单位事件。
        local barrier={blocked=true}
        pending.LEFT=barrier
        y3.timer.wait(.01,function()
            if pending.LEFT==barrier then pending.LEFT=nil end
        end)
    end) end,debug.traceback)
    if ok then hud,hudBlocked=result,guard else trace('HUD_ERROR %s',tostring(result)) end
    for _,b in ipairs({'LEFT','RIGHT'}) do
        y3.game:event('鼠标-按下',b,function(_,d) queue(b,d,false) end)
        y3.game:event('鼠标-按下单位',b,function(_,d) queue(b,d,true) end)
    end
    for _,k in ipairs({'SPACE','M','S','R','B','Q','W','E','D','G','V','T','F7','F8','ESCAPE','KEY_1','KEY_2','KEY_3','KEY_4','KEY_5',
        'NUM_1','NUM_2','NUM_3','NUM_4','NUM_5'}) do
        y3.game:event('键盘-按下',k,function(_,d) if mine(d) then command(k) end end)
    end
    y3.game:event('键盘-按下','F1',function(_,d)
        if mine(d) and not camera.typing() and not lab.typing() and not lab.captured() and not lab.frozen and camera.down() then command('F1') end
    end)
    y3.game:event('键盘-抬起','F1',function(_,d)
        if mine(d) then camera.up() end
    end)
    y3.game:event('单位-受到伤害时',guardHit)
    y3.game:event('单位-受到伤害后',on_hit)
    y3.game:event('单位-死亡',function() finish() end)
    reset()
    y3.timer.loop(.05,function()
        if stage=='fight' then ai.spread(hero,enemies,stats) end
    end,'Abyss spacing')
    y3.timer.loop(.09,tick,'Abyss training')
    y3.timer.loop(.033,hoverTick,'Abyss target')
end
trace('BOOT')
y3.game:event('游戏-初始化',function() y3.timer.wait(.55,start) end)
y3.timer.wait(1.2,start)
