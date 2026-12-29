-- Normalized in-game pointer only. Exercise the same title and order handlers.
do
    ecology.seed=17
    local panel=require 'camera_panel'
    local cursor=require 'battle_layout'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR drag %s',err) end
        end)
    end
    local function focus() return y3.point.get_by_handle(GameAPI.get_local_player_camera_focus()) end
    local function position(x,y) cursor.panelX,cursor.panelY=x,y end
    local firstX,firstY,h0,c0,z0,draft,event,W,H
    local function show(i,open)
        local x,y,w,h=panel.bounds()
        assert(tech.open and panel.open==open and not panel.collapsed and (not x)==(not open))
        if x then assert(x+w<W-420 and y>0 and y+h<H) end
        trace('DESK frame=%d open=%s tech=%s page=%s x=%.2f y=%.2f width=%d height=%d',i,tostring(panel.open),
            tostring(tech.open),panel.page,x or -1,y or -1,w or 0,h or 0)
        privateFrame(i)
    end
    at(1.8,function()
        local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        local s=math.min(w/1672,h/941)
        W,H=w/s,h/s
        assert(not panel.open and not panel.collapsed and not panel.bounds())
        command('TECH')
    end)
    at(2.5,function() show(1,false) end)
    at(3.5,function() command('F8') end)
    at(4.7,function() show(2,true) end)
    at(5.1,function()
        command('Q')
        draft=assert(input.draft)
        event={player=explorer.player,pointing_world_pos=y3.point.create(-75,125)}
        firstX,firstY=panel.bounds()
        position((firstX+90)/W,(firstY+590-25)/H)
        h0,c0,z0=explorer.hero:get_point(),focus(),y3.camera.get_attr_integer('focus_distance')
        panel.press()
        assert(panel.captured)
        queue('LEFT',event,false)
        position(.999,.001)
    end)
    at(5.75,function()
        local x,y=panel.bounds()
        trace('DESK clamp right=%.2f bottom=%.2f',W-x-534,y)
        assert(math.abs(W-x-534-6)<.05 and math.abs(y-6)<.05)
        assert(panel.captured and camera.blocked() and not camera.wheel(-1))
        queue('RIGHT',event,false)
        assert(input.pending.RIGHT.blocked and input.pending.LEFT.blocked)
        releaseClick('RIGHT',event)
        position(660/W,1-132/H)
    end)
    at(6.3,function()
        assert(panel.captured and draft==input.draft)
        panel.release()
        releaseClick('LEFT',event)
    end)
    at(7.15,function()
        local x,y=panel.bounds()
        local hero,cam=dist(h0,explorer.hero:get_point()),dist(c0,focus())
        local dz=y3.camera.get_attr_integer('focus_distance')-z0
        trace('DESK delta=%.2f hero=%.2f focus=%.2f zoom=%d wood=%d structures=%d',x-firstX,hero,cam,dz,wall.wood(),wall.count())
        assert(x-firstX>300 and hero<1 and cam<1 and dz==0 and wall.wood()==8 and wall.count()==0)
        assert(not panel.captured and camera.blocked() and draft==input.draft and not draft.site)
        position((firstX+30)/W,(firstY+560)/H)
        assert(not camera.blocked())
        command('ESCAPE')
        show(3,true)
    end)
    at(8.2,function() command('F8') end)
    at(9.5,function() show(4,false) end)
    at(10.5,function() command('INTERNAL_CAMERA') end)
    at(11.8,function() assert(panel.page=='camera');show(5,true) end)
    at(13,function()
        command('INTERNAL_CAMERA')
        assert(not panel.bounds() and not panel.open and not panel.collapsed)
        trace('ISOLATED_COMPLETE DRAG')
    end)
end
