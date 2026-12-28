-- Native input feasibility. No event dispatches, cursor overrides or game commands.
do
    local n=0
    local function schedule(t,f)
        y3.timer.wait(t,function()
            local ok,err=xpcall(f,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local function send(t,op,x,y)
        schedule(t,function()
            n=n+1
            trace('LAB_INPUT %d %s %d %d',n,op,x,y or 0)
        end)
    end
    local function capture(t,i)
        schedule(t,function()
            local w,h=dimensions()
            trace('P0SHOT %d %.3f %d %d',i,now(),w,h)
            GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('@@PREFIX@@%04d',i),w,h)
        end)
    end
    schedule(1.6,function()
        for _,prefix in ipairs({'','本地-'}) do
            for _,key in ipairs({'Q','X','V','ESCAPE'}) do
                for _,action in ipairs({'按下','抬起'}) do
                    local evt=prefix..'键盘-'..action
                    y3.game:event(evt,key,function(_,d) trace('LAB_KEY %.3f %s %s %s',now(),evt,key,tostring(mine(d))) end)
                end
            end
            for _,key in ipairs({'LEFT','RIGHT'}) do
                for _,action in ipairs({'按下','抬起'}) do
                    local evt=prefix..'鼠标-'..action
                    y3.game:event(evt,key,function(_,d)
                        local p=d.pointing_world_pos
                        trace('LAB_MOUSE %.3f %s %s %.1f %.1f %s',now(),evt,key,p and p:get_x() or -9,p and p:get_y() or -9,tostring(d.is_click_swallowed_by_ui))
                    end)
                end
            end
        end
    end)
    for i=1,47 do schedule(1.5+i*.15,function()
        local x,y=y3.helper.tonumber(GameAPI.get_local_role_ui_x_per()),y3.helper.tonumber(GameAPI.get_local_role_ui_y_per())
        local p=player:get_mouse_pos()
        local cx,cy=y3.game.world_pos_to_camera_pos(y3.point.create(225,125))
        local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
        local _,s=hudBlocked()
        trace('LAB_POS %.3f xy=%.1f,%.1f world=%.1f,%.1f site=%.1f,%.1f cam=%.1f,%.1f build=%s wood=%d slots=%d pick=%s hover=%s bag=%s',now(),x*2560,(1-y)*1440,p and p:get_x() or -9,p and p:get_y() or -9,cx,1440-cy,c:get_x(),c:get_y(),tostring(building),wall.wood(),meme.capacityOf(meme.hero),tostring(arming),tostring(s),meme.status())
    end) end
    send(2.3,'move',1280,720)
    send(2.7,'key',81)
    send(3.2,'move',1512,712)
    capture(3.5,1)
    send(4.1,'key',27)
    send(4.6,'move',1744,1276)
    send(5.1,'left',1744,1276)
    send(5.6,'left',2185,1137)
    send(6.1,'move',2291,1085)
    capture(6.45,2)
    send(7.05,'left',2291,1085)
    send(7.6,'key',86)
    send(8.05,'right',1420,745)
    schedule(8.9,function() trace('ISOLATED_COMPLETE probe') end)
end
