-- Read back the actual rendered buttons and test Y3's own UI event delivery.
do
    local seq=0
    local function at(t,f)
        y3.timer.wait(t,function()
            local ok,err=xpcall(f,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local function receipt(label)
        local x,y=GameAPI.get_local_player_ui_pos_x(),GameAPI.get_local_player_ui_pos_y()
        local rx,ry=GameAPI.get_role_real_mouse_x(player.handle),GameAPI.get_role_real_mouse_y(player.handle)
        local px,py=GameAPI.get_player_ui_pos_x(player.handle),GameAPI.get_player_ui_pos_y(player.handle)
        trace('LAB_RAW %.3f %s local=%s,%s real=%s,%s player=%s,%s pick=%s preview=%s',now(),label,tostring(x),tostring(y),tostring(rx),tostring(ry),tostring(px),tostring(py),tostring(arming),tostring(building))
    end
    at(1.7,function()
        local x,y=y3.game.world_pos_to_camera_pos(y3.point.create(225,125))
        trace('LAB_SITE %.1f,%.1f',x,1440-y)
        for k,n in pairs(_G.rdControls) do
            trace('LAB_NODE %s %s xy=%.2f,%.2f rel=%.2f,%.2f wh=%s,%s real=%.2f,%.2f visible=%s',k,tostring(n.handle),
                n:get_absolute_x(),n:get_absolute_y(),n:get_relative_x(),n:get_relative_y(),
                tostring(n:get_width()),tostring(n:get_height()),n:get_real_width(),n:get_real_height(),tostring(n:is_real_visible()))
        end
        y3.game:event('本地-鼠标-移动',function() receipt('motion') end)
        y3.game:event('本地-鼠标-按下','LEFT',function() receipt('local') end)
        y3.game:event('鼠标-按下','LEFT',function() receipt('down') end)
        receipt('init')
    end)
    local function input(t,op,x,y)
        at(t,function() seq=seq+1;trace('LAB_INPUT %d %s %d %d',seq,op,x,y or 0) end)
    end
    input(2,'move',1280,720)
    input(2.4,'move',1744,1276)
    input(2.8,'left',1744,1276)
    input(3.2,'move',1488,763)
    at(3.6,function()
        local n=_G.rdControls.PICK_X
        local id=string.format('$fast_event:%s@%s','左键-按下',n.handle)
        trace('LAB_UI %s',id)
        n:send_event(id)
    end)
    at(4,function() receipt('after-ui-x') end)
    at(4.25,function()
        trace('P0SHOT 1 %.3f %d %d',now(),dimensions())
        GameAPI.screenshot_func_for_lua('mcp_screenshots','@@PREFIX@@0001',2560,1440)
    end)
    at(4.9,function()
        local n=_G.rdControls.Q
        n:send_event(string.format('$fast_event:%s@%s','左键-按下',n.handle))
    end)
    at(5.3,function() receipt('after-ui-q') end)
    at(6,function() trace('ISOLATED_COMPLETE calibrate') end)
end
