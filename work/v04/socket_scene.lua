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
            local u=explorer.hero:get_point()
            trace('P0SIZE %d %d %d',i,w,h)
            trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',i,now(),explorer.hero:get_id(),u:get_x(),u:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
            GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',i),w,h)
        end)
    end
    local function apply(id,v) assert(r.apply(id,v)) end

    local function gallery()
        local root=y3.ui.get_ui(explorer.player,'CommandHUD')
        local count=0
        for _,a in pairs(require('ui_v4').atlas) do
            local i=a.id-134291000
            local n=root:create_child('图片')
            local scale=math.min(216/a.w,156/a.h,3)
            local x,y=120+i%8*240,945-math.floor(i/8)*198
            n:set_anchor(.5,.5)
            n:set_ui_size(a.w*scale,a.h*scale)
            n:set_pos(x,y)
            n:set_z_order(99)
            n:set_intercepts_operations(false)
            n:set_ui_9_enable(false)
            n:set_image(a.id)
            n:set_visible(true)
            count=count+1
        end
        assert(count==40)
        capture(10)
        at(2,function() trace('ISOLATED_COMPLETE F8') end)
    end
    local function equip()
        local data=require 'ui_v4'
        local raw=hudBlocked
        local width=2560*941/1440
        for _,r in ipairs({data.actions,data.inventory}) do
            for _,b in ipairs(r) do
                assert(raw(.5+(b[1]+b[3]/2-835.5)/width,1-(b[2]+b[4]/2)/941))
            end
        end
        assert(not raw(.5,.5))
        for _,s in ipairs(data.sockets) do
            local x,y=1+(s.center[1]-1671)/width,1-s.center[2]/941
            local block,slot=raw(x,y)
            assert(block and slot==s.v4_index)
            if slot==1 then
                hudBlocked=function() return raw(x,y) end
                queue('LEFT',{player=explorer.player},false)
                input.pending.LEFT=nil
                hudBlocked=raw
            end
        end
        trace('HOTZONES actions=4 inventory=6 petals=6 world=pass')
    end
    local function run(count)
        apply('game.restart')
        apply('game.pause',true)
        apply('build.remote',true)
        apply('build.instant',true)
        apply('game.first',count)
        apply('game.plus')
        p.show(false)
        if count==1 then capture(1) end
        at(1,function()
            local site=y3.point.create(225,125)
            assert(wall.begin(explorer.player,explorer.hero,'wall') and wall.place(site))
            at(.6,function()
                local w=assert(wall.at(site))
                click('LEFT',{player=explorer.player,pointing_world_pos=site})
                assert(wall.selection()==w)
                command('PICK_Z')
                if count==1 then capture(2) end
                at(1,function()
                    equip()
                    assert(w.socket=='Z')
                    local function launchScene()
                    apply('game.now')
                    local nextFrame,shot,start=nil,count==1 and 3 or 5,now()
                    local function observe()
                        local list=wall.hits()
                        assert(now()-start<28,'timeout')
                        local n,minimum=0,1e6
                        for i,u in ipairs(enemies) do
                            if live(u) then
                                n=n+1
                                for j=1,i-1 do
                                    if live(enemies[j]) then minimum=math.min(minimum,dist(u:get_point(),enemies[j]:get_point())) end
                                end
                            end
                        end
                        if count==1 and #list>0 then
                            local u=enemies[1]
                            local origin=u:get_point()
                            trace('FACING t=%.3f actual=%.1f expected=%.1f',now(),u:get_facing(),origin:get_angle_with(site))
                        end
                        trace('SPACING t=%.3f live=%d min=%.2f hits=%d hp=%g',now(),n,minimum,#list,w.hp)
                        if #list>0 and shot<9 and (not nextFrame or now()>=nextFrame) then
                            shot=shot+1
                            capture(shot)
                            nextFrame=now()+1.13
                        end
                        if count==1 and shot==5 then at(1.6,function() run(5) end)
                        elseif shot==9 and now()-start>11 then at(1.4,gallery)
                        else at(.1,observe) end
                    end
                    observe()
                    end
                    if count==5 then launchScene();return end
                    command('D')
                    assert(wall.quote())
                    command('CONFIRM')
                    local function progress()
                        assert(w.job,'demolition missing')
                        if (w.job.work or 0)<.5 then at(.1,progress);return end
                        capture(3)
                        at(.9,function()
                            command('CANCEL_ACTION')
                            assert(not w.job and wall.valid(w))
                            launchScene()
                        end)
                    end
                    progress()
                end)
            end)
        end)
    end
    at(3,function() run(1) end)
end
