-- Isolated native resource depletion, no input or extra update loop.
do
    ecology.seed=17
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',tostring(err)) end
        end)
    end
    local tree,ore
    local function check(n,id,shot)
        local model=n.u:get_model()
        local x,y=y3.game.world_pos_to_camera_pos(n.p)
        trace('RESOURCE shot=%d model=%s left=%d x=%.2f y=%.2f',shot,tostring(model),n.left,x,1440-y)
        assert(tonumber(model)==id)
        privateFrame(shot)
    end
    local function deplete(n)
        local stock=n.left
        for j=1,stock do assert(grove.devour(n.p,now(),1)) end
        assert(n.left==0 and n.u:is_exist())
    end
    at(2,function()
        require('camera_panel').show(false)
        for _,n in ipairs(grove.nodes) do
            if n.rich then ore=ore or n else tree=tree or n end
        end
        assert(tree and ore)
        camera.panTo(tree.p)
    end)
    at(3,function() check(tree,134293102,1) end)
    at(4,function() deplete(tree) end)
    at(5,function() check(tree,134293117,2) end)
    at(6,function() camera.panTo(ore.p) end)
    at(7,function() check(ore,134293116,3) end)
    at(8,function() deplete(ore) end)
    at(9,function() check(ore,134293117,4) end)
    at(10,function() grove.closeMine(ore) end)
    at(11,function() assert(not ore.u:is_exist());privateFrame(5) end)
    at(17,function() camera.panTo(tree.p) end)
    at(18,function() check(tree,134293117,6) end)
    at(20,function() assert(tree.left==18);check(tree,134293102,7) end)
    at(24,function() trace('ISOLATED_COMPLETE SPENT') end)
end
