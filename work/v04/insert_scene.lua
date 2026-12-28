-- Isolated replay, using the actual inventory command, hotkey and carrier handler.
do
    local R=require 'debug_registry'
    local layout=require 'battle_layout'
    layout.probe={.5,.5}
    local p=y3.point.create(225,125)
    local w
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function press()
        click('LEFT',{player=explorer.player,pointing_world_pos=p,unit=w and w.unit})
    end
    local function check(i,via,items)
        local s=meme.slots(w)
        local actual=table.concat({s[1].item or '-',s[2].item or '-',s[3].item or '-'},',')
        trace('INSERT step=%d via=%s base=%d slots=%s unlocked=%d bagG=%d bagX=%d bagC=%d',i,via,w.id,
            actual,meme.capacityOf(w),meme.bag.G,meme.bag.X,meme.bag.C)
        assert(w==wall.at(p) and actual==items)
        if i==1 or i==3 then
            local ui=require 'ui_v4'
            local width=1920/layout.scale(2560,1440)
            local r=ui.inventory[i==1 and 1 or 2]
            layout.probe={.5+(r[1]+r[3]/2-ui.canvas[1]/2)/width,1-(r[2]+r[4]/2)/ui.canvas[2]}
            at(.8,function() layout.probe={.5,.5} end)
        end
        at(.3,function() privateFrame(i) end)
    end
    at(2,function()
        local rock=y3.point.create(-2975,425)
        assert(not wall.lineClear(rock,rock))
        trace('SHELF_BLOCK tested=-2975,425')
        assert(R.apply('game.pause',true))
        assert(R.apply('build.instant',true))
        require('camera_panel').show(false)
        command('Q');press()
    end)
    at(3,function()
        w=assert(wall.at(p))
        meme.grant('O');meme.grant('L')
        command('BAG_PAGE')
        assert(meme.page==2)
        command('PICK_O');press()
        check(1,'bag','O,-,-')
    end)
    at(5,function()
        memeHotkey('L');press()
        check(2,'hotkey','O,L,-')
    end)
    at(7,function()
        meme.grant('C')
        local before=meme.bag.C
        command('PICK_C');press()
        assert(meme.bag.C==before)
        check(3,'full','O,L,-')
    end)
    at(9,function()
        wall.unlock(w,3)
        assert(meme.capacityOf(w)==3)
        memeHotkey('C');press()
        check(4,'unlock','O,L,C')
    end)
    at(11,function()
        meme.grant('Z')
        command('PICK_Z')
        local ui=require 'ui_v4'
        local width=1920/layout.scale(2560,1440)
        for _,r in ipairs(ui.sockets) do
            if r.v4_index==2 then
                layout.probe={(r.center[1]+width-ui.canvas[1])/width,1-r.center[2]/ui.canvas[2]}
                queue('LEFT',{player=explorer.player},false)
                input.pending.LEFT=nil
                layout.probe={.5,.5}
            end
        end
        check(5,'petal','O,Z,C')
    end)
    at(13,function()
        for i=1,8 do assert(camera.wheel(-1)) end
        layout.followProbe=true
        assert(camera.down())
        command('F1')
    end)
    at(13.75,function()
        explorer.hero:set_point(y3.point.create(2780,2520),false)
    end)
    at(14.6,function()
        privateFrame(6,function(_,c)
            local h=explorer.hero:get_point()
            assert(math.abs(c:get_x()-h:get_x())<2 and math.abs(c:get_y()-h:get_y())<2 and c:get_x()>2500)
        end)
    end)
    at(15,function() layout.followProbe=false;camera.up() end)
    at(18,function() trace('ISOLATED_COMPLETE INSERT') end)
end
