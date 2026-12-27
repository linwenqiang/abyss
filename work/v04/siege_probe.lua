do
    local p,r=require 'camera_panel',require 'debug_registry'
    local function at(t,f)
        y3.timer.wait(t,function()
            local ok,err=xpcall(f,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function capture(i)
        at(.18,function()
            local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
            local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
            local u=hero:get_point()
            trace('P0SIZE %d %d %d',i,w,h)
            trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),hero:get_id(),u:get_x(),u:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
            GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
        end)
    end
    local function apply(id,v) assert(r.apply(id,v)) end

    local transfers=0
    local function run(case)
        apply('game.restart')
        apply('game.pause',true)
        apply('build.remote',true)
        apply('build.instant',true)
        apply('build.wallHp',3000)
        apply('game.first',case==3 and 9 or 5)
        apply('game.plus')
        p.show(false)
        local function place(x,y)
            assert(wall.begin(player,hero,'wall') and wall.place(y3.point.create(x,y)))
        end
        at(.5,function() place(225,125) end)
        if case==2 then
            at(1,function() place(225,275) end)
            at(1.5,function() place(375,275) end)
        end
        at(2,function()
            local site=y3.point.create(225,125)
            local w=assert(wall.at(site))
            wall.select(w)
            apply('game.now')
            for _,u in ipairs(enemies) do
                local original=u.set_point
                u.set_point=function(self,...)
                    transfers=transfers+1
                    return original(self,...)
                end
            end
            local start,frame,hits=now(),0,0
            local shot=case==2 and 5 or 0
            local timer
            timer=y3.timer.loop_frame(1,function()
                frame=frame+1
                local t=now()-start
                local list=wall.hits()
                local rows={}
                for _,u in ipairs(enemies) do
                    if live(u) then
                        local a,d=u:get_point(),wall.decision(u) or {}
                        local q=d.slot
                        rows[#rows+1]=string.format('%d,%.6f,%.6f,%.2f,%d,%s,%.3f,%.3f,%.2f',
                            u:get_id(),a:get_x(),a:get_y(),u:get_attr('移动速度'),d.target or -1,
                            q and (d.waiting and 'W' or 'F') or '-',q and q:get_x() or 0,q and q:get_y() or 0,u:get_facing())
                    end
                end
                trace('TRACK %d %d %.7f %d %s',case,frame,t,transfers,table.concat(rows,' '))
                for i=hits+1,#list do
                    trace('CONTACT %d %.4f %d %d',case,t,list[i].source,list[i].target)
                end
                hits=#list
                if case==3 and frame==600 then
                    local waiting=false
                    for _,u in ipairs(enemies) do
                        local d=wall.decision(u)
                        if d and d.waiting and d.target==w.id then waiting=true end
                    end
                    for i,u in ipairs(enemies) do
                        local d=wall.decision(u)
                        if waiting and d and d.slot and d.target==w.id and d.slot:get_x()>420
                            and math.abs(d.slot:get_y()-125)<10 and dist(d.slot,u:get_point())<11 then
                            trace('VACATE %.7f %d',t,u:get_id())
                            table.remove(enemies,i)
                            wall.stop(u)
                            wall.depart(u)
                            u:remove()
                            break
                        end
                    end
                end
                if case==3 and shot<9 and t>=6+shot*2.4 or case==1 and shot<5 and t>=6+shot*2.1 or case==2 and shot<9 and t>=7+(shot-5)*2.1 then
                    shot=shot+1
                    capture(shot)
                end
                if t>=(case==3 and 27 or 19) then
                    timer:remove()
                    if case==1 then at(.4,function() run(2) end)
                    else at(.6,function() trace('ISOLATED_COMPLETE F8') end) end
                end
            end)
        end)
    end
    at(3,function() run(1) end)
end
