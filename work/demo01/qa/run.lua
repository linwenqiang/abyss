
-- 仅在观测副本注入。窗口输入另由未注入的 ColdTest 验证。
local t0,t1,phase,first,old,watch=nil,nil,0
local function shot(name)
    local ok,err=pcall(GameAPI.screenshot_func_for_lua,'mcp_screenshots','abyss01_171215b_'..name,
        GameAPI.get_game_x_resolution(),GameAPI.get_game_y_resolution())
    trace('SHOT %s ok=%s reason=%s',name,tostring(ok),tostring(err))
end
local function right(p) queue('RIGHT',{player=player,pointing_world_pos=p},false) end
local function inspect()
    if not hero then return end
    t0=t0 or now()
    local t=now()-t0
    if phase==0 and t>1 then
        first=hero
        trace('QA_START hud=%s stage=%s',tostring(hud~=nil),stage)
        shot('01_field');phase=1
    elseif phase==1 and t>1.65 then
        right(y3.point.create(-460,220));phase=2
    elseif phase==2 and t>1.81 then
        right(y3.point.create(-130,-150));phase=3
    elseif phase==3 and t>2.01 then
        right(y3.point.create(180,-140));phase=4
    elseif phase==4 and t>2.25 then
        trace('HUD_X block=%.1f key=%.1f',y3.ui.get_ui(player,'CommandHUD.block'):get_absolute_x(),y3.ui.get_ui(player,'CommandHUD.block.commands.slot03.click'):get_absolute_x());shot('02_marker');phase=5
    elseif phase==5 and t>4.1 then
        trace('WALK x=%.1f y=%.1f',xy(hero))
        command('R')
        command('SPACE')
        old=beast
        phase=6
    elseif phase==6 and t>4.36 then
        queue('LEFT',{player=player,unit=beast},true)
        phase=7
    elseif phase==7 and t>4.62 then
        shot('03_enemy')
        local x,y=xy(beast)
        local a=math.rad(beast:get_facing())
        trace('FACING a=%.1f pos=%.1f,%.1f',math.deg(a),x,y)
        local function sample(f,s)
            local p=y3.point.create(x+scale*(f*math.sin(a)+s*math.cos(a)),y+scale*(f*math.cos(a)-s*math.sin(a)))
            local ok,part=pointer.hit(beast,p,player,scale)
            trace('PICK f=%d s=%d ok=%s part=%s',f,s,tostring(ok),part)
            return p
        end
        sample(0,0)
        sample(132,-115)
        sample(132,115)
        sample(150,225)
        for i,v in ipairs({{-44,-243},{48,73},{-54,-215},{31,59},{19,-195},{80,-5},{160,-325},{246,-19},{-115,-235},{0,132},{26,-96},{-1,72},{-40,-311},{119,-301},{239,-29},{42,-40},{82,160}}) do
            local p=y3.point.create(v[1],v[2])
            local ok,part=pointer.hit(beast,p,player,scale)
            local px,py=y3.game.world_pos_to_camera_pos(p)
            trace('SCREEN n=%d x=%d y=%d screen=%.1f,%.1f ok=%s part=%s',i,v[1],v[2],px,py,tostring(ok),part)
        end
        right(y3.point.create(-44,-243))
        y3.timer.wait(.08,function() right(y3.point.create(48,73)) end)
        phase=8
    elseif phase==8 and t>5.18 then
        shot('04_order')
        phase=9
    elseif phase==9 and t>5.52 then
        right(y3.point.create(-535,225))
        phase=10
    elseif phase==10 and t>6.03 then
        trace('WITHDRAW order=%s x=%.1f y=%.1f',order,xy(hero))
        shot('05_withdraw');phase=11
    elseif phase==11 and t>6.55 then
        right(beast:get_point());phase=12
    elseif phase==12 and (hits>=1 or t>11) then
        shot('06_hit');phase=13
    elseif phase==13 and (stage=='win' or stage=='loss' or t>21) then
        t1=now();phase=14
    elseif phase==14 and now()-t1>.65 then
        shot('07_end');phase=15
    elseif phase==15 and now()-t1>1.3 then
        command('R');command('SPACE');command('R');phase=16
    elseif phase==16 and now()-t1>2.65 then
        trace('RESET oldHero=%s oldMonster=%s stage=%s hp=%d beast=%s hunting=%s',tostring(first:is_exist()),tostring(old:is_exist()),stage,hp(hero),tostring(beast~=nil),tostring(hunting))
        shot('08_reset')
        trace('QA_DONE')
        watch:remove()
    end
end
watch=y3.timer.loop(.04,function()
    local ok,e=xpcall(inspect,debug.traceback)
    if not ok then trace('QA_ERROR %s',e);watch:remove() end
end,'Abyss probe')
