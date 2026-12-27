-- Private-only matrix. Same paths, no AI, no Lua separation.
do
    local function run()
        assert(require('debug_registry').apply('game.pause',true))
        local trials={}
        local function point(x,y) return y3.point.create(x,y) end
        for row,key in ipairs({520020,520022,520023,520024,520022,520024}) do
            local y=-2800+row*800+25
            for col,name in ipairs({'cross','corner','gate'}) do
                local x=(col-2)*1800+25
                local function block(dx,dy)
                    y3.ground.set_collision(point(x+dx*50,y+dy*50),true,true,false)
                end
                if col==2 then
                    for i=-3,3 do block(i,1);block(0,i+2) end
                elseif col==3 then
                    for i=2,7 do block(0,i);block(0,-i) end
                end
                local function actor(dir)
                    local u=y3.unit.create_unit(enemy,key,point(x+dir*500,y),0)
                    u:set_alert_range(0)
                    u:add_state('禁止普攻')
                    u:set_attr('移动速度',210)
                    if row==5 then u:set_collision_radius(1) end
                    return u
                end
                local a,b=actor(-1),actor(1)
                trials[#trials+1]={a=a,b=b,x=x,y=y,mode=row,name=name,min=1e6,side=0,peak=0}
            end
        end
        y3.timer.wait(.5,function()
            local start=now()
            for _,v in ipairs(trials) do
                if v.mode==6 then
                    v.a:command(GameAPI.create_unit_command_customized_move_to_pos(point(v.x+500,v.y).handle,true,true))
                    v.b:command(GameAPI.create_unit_command_customized_move_to_pos(point(v.x-500,v.y).handle,true,true))
                else
                    v.a:move_to_pos(point(v.x+500,v.y),0)
                    v.b:move_to_pos(point(v.x-500,v.y),0)
                end
            end
            local timer
            timer=y3.timer.loop_frame(1,function()
                local t=now()-start
                for _,v in ipairs(trials) do
                    local a,b=v.a:get_point(),v.b:get_point()
                    v.min=math.min(v.min,dist(a,b))
                    v.side=math.max(v.side,math.abs(a:get_y()-v.y),math.abs(b:get_y()-v.y))
                    if v.last then v.peak=math.max(v.peak,dist(a,v.last),dist(b,v.other)) end
                    v.last,v.other=a,b
                    if t>=8 then
                        trace('NATIVE mode=%d scene=%s read=%.2f min=%.3f lateral=%.2f peak=%.3f end=%.1f,%.1f',
                            v.mode,v.name,v.a:get_collision_radius(),v.min,v.side,v.peak,a:get_x()-v.x,b:get_x()-v.x)
                    end
                end
                if t>=8 then timer:remove();trace('NATIVE_DONE ISOLATED_COMPLETE F8') end
            end)
        end)
    end
    y3.timer.wait(3,function()
        local ok,err=xpcall(run,debug.traceback)
        if not ok then trace('FRAME_ERROR %s',tostring(err)) end
    end)
end
