-- 仅注入带校验的私桌副本。时间为本场景逻辑秒，所有操作都直接经过游戏处理器。
do
    local R=require 'debug_registry'
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local function apply(id,v) assert(R.apply(id,v)) end
    local function build(x,y,key)
        local p=y3.point.create(x,y)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=p})
        at(.4,function()
            local w=assert(wall.at(p),'no base at '..x..','..y)
            assert(wall.selection()==w)
            command(key,1)
            assert(meme.has(w,key))
        end)
    end
    local function prepare()
        apply('game.defaults')
        apply('game.pause',true)
        apply('build.instant',true)
        apply('build.showHealth',true)
        apply('hero.god',true)
        require('camera_panel').show(false)
    end
    at(2.8,function() prepare();privateFrame(1) end)
    at(4,function() build(-925,325,'G') end)
    at(5,function() build(225,125,'X') end)
    at(6.6,function()
        assert(#grove.nodes==14 and #wall.structures()==2)
        apply('monster.god',true)
        apply('game.boss')
        trace('LIVING_BEGIN distance=5500')
    end)
    at(18.6,function() trace('LIVING_END') end)
    at(19.5,function() privateFrame(2) end)
    at(22,function() trace('ISOLATED_COMPLETE LIVING') end)
end
