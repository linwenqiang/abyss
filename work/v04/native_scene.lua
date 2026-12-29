do
    ecology.seed=17
    ecology.reference=true
    local pt=y3.point.create
    local function at(t,f)
        y3.timer.wait(t,function()
            local ok,msg=xpcall(f,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',msg) end
        end)
    end
    local h,u,a,p,base
    at(2,function()
        require('camera_panel').show(false)
        h=explorer.hero
        p=pt(225,125)
        local raw=GameAPI.set_point_collision(p.handle,true,true,false)
        trace('NATIVE GRID raw=%s read=%s',tostring(raw),tostring(y3.ground.get_collision(p)))
        GameAPI.set_point_collision(p.handle,false,true,false)
        trace('NATIVE CLEAR read=%s',tostring(y3.ground.get_collision(p)))
        for _,v in ipairs({h,info.world.boss,info.world.groups[2].units[1].u,grove.nodes[1].u,info.world.groups[3].resources[1].node.u}) do
            trace('NATIVE BODY key=%s radius=%s alert=%s cancel=%s',v:get_key(),v:get_collision_radius(),v:get_alert_range(),v:get_cancel_alert_range())
        end
        privateFrame(1)
    end)
    at(3,function()
        a=y3.area.create_circle_area(pt(-260,105),310)
        a:event('区域-进入',function(_,d) if d.unit==u then trace('NATIVE ENTER') end end)
        a:event('区域-离开',function(_,d) if d.unit==u then trace('NATIVE LEAVE') end end)
        u=y3.unit.create_unit(enemy,520025,pt(310,105),180)
        u:set_scale(.445)
        u:set_alert_range(900)
        u:set_cancel_alert_range(2100)
        u:set_attr('物理攻击',1)
        u:set_attr('移动速度',270)
        base=u:get_point()
        trace('NATIVE WATCH x=%.1f alert=%s',base:get_x(),u:get_alert_range())
    end)
    at(5.7,function()
        trace('NATIVE AUTO delta=%.1f gap=%.1f hp=%.1f',dist(base,u:get_point()),dist(h:get_point(),u:get_point()),h:get_hp())
        privateFrame(2)
        u:add_state('禁止普攻')
        u:stop()
        base=u:get_point()
        local m=require('depth').push(u,1,0,200)
        trace('NATIVE MOVER created=%s',tostring(m~=nil))
    end)
    at(6.5,function()
        trace('NATIVE MOVED delta=%.1f released=%s',dist(base,u:get_point()),tostring(not require('depth').moving(u)))
        local speed=u:get_attr('移动速度')
        u:add_attr('移动速度',-70,'增益')
        trace('NATIVE SLOW before=%.1f after=%.1f base=%.1f',speed,u:get_attr('移动速度'),u:get_attr('移动速度','基础'))
        u:add_attr('移动速度',70,'增益')
        trace('NATIVE RESTORE speed=%.1f',u:get_attr('移动速度'))
        local ok,buff=pcall(u.add_buff,u,{key=970401,source=u,time=.25})
        trace('NATIVE MODIFIER reserved=970401 ok=%s attached=%s',tostring(ok),tostring(ok and buff~=nil))
        if ok and buff then buff:remove() end
        u:move_to_pos(pt(380,105),0)
    end)
    at(8,function()
        trace('NATIVE OUT gap=%.1f',dist(h:get_point(),u:get_point()))
        a:remove()
        u:remove()
        privateFrame(3)
    end)
    local g
    at(9,function()
        g=info.world.groups[2]
        h:set_point(pt(g.x+100,g.y),false)
    end)
    at(10,function()
        trace('NATIVE GROUP active=%s',tostring(g.alert))
        h:set_point(pt(-1090,275),false)
        command('S') -- 移到圈外后再驻守，避免原生 hold 把英雄带回原点。
        input.allow_auto=99
    end)
    for _,delay in ipairs({10.35,11.15,11.95,13.75}) do
        at(delay,function()
            local v=g.units[1]
            trace('NATIVE FOLLOW t=%.3f command=%s state=%s gap=%.1f home=%.1f',now(),
                tostring(v.kind.following==h),v.kind.ai,dist(h:get_point(),v.u:get_point()),dist(v.u:get_point(),pt(v.x,v.y)))
        end)
    end
    at(14.7,function()
        trace('NATIVE HOME active=%s state=%s',tostring(g.alert),g.units[1].kind.ai)
        reset()
    end)
    local site=pt(-75,125)
    local R=require 'debug_registry'
    local w,foe
    local function order(point)
        click('RIGHT',{player=explorer.player,pointing_world_pos=point})
    end
    local function cross(goal,through)
        local nearest=9999
        local start=now()
        order(goal)
        y3.timer.loop(1/30,function(timer)
            nearest=math.min(nearest,dist(h:get_point(),site))
            if now()-start>2.4 then
                timer:remove()
                trace('NATIVE CROSS through=%s min=%.1f end=%.1f',tostring(through),nearest,dist(h:get_point(),goal))
            end
        end)
    end
    at(16,function()
        h=explorer.hero
        trace('NATIVE RESET round=%d groups=%d',round,#info.world.groups)
        R.apply('build.instant',true)
        R.apply('build.remote',true)
        R.apply('monster.disarmed',true)
        R.apply('monster.frozen',true)
        assert(wall.begin(explorer.player,h,'base'))
        assert(wall.place(site))
    end)
    at(16.6,function()
        w=assert(wall.at(site))
        trace('NATIVE WALL key=%d radius=%.1f cells=%d',w.unit:get_key(),w.unit:get_collision_radius(),w.sealed)
        cross(pt(325,125),false)
    end)
    at(17.2,function() privateFrame(4) end)
    at(19.2,function()
        foe=assert(spawnGroup(1,true,tide.create('fin'),nil,{x=-410,y=125}))
        meme.grant('X')
        meme.swap(w,'X',h,1)
    end)
    local cancelled,second
    y3.timer.loop(1/30,function(timer)
        if now()>21 then timer:remove();return end
        if not foe or not w.shot then return end
        if not cancelled then
            cancelled=w.ready
            trace('NATIVE TOWER start=%.3f hp=%.1f ready=%.3f',now(),foe:get_hp(),w.ready)
            meme.swap(w,'V',h,1)
            meme.swap(w,'X',h,1)
        elseif not second then
            second=true
            trace('NATIVE TOWER retry=%.3f hp=%.1f due=%.3f',now(),foe:get_hp(),w.shot.due)
            at(.22,function()
                trace('NATIVE TOWER hit=%.3f hp=%.1f',now(),foe:get_hp())
                meme.swap(w,'V',h,1)
            end)
        end
    end)
    at(21.3,function()
        R.apply('monster.clear')
        wall.select(w)
        assert(wall.request('拆除',explorer.player,h))
        assert(wall.confirm(wall.quote()))
    end)
    at(24,function()
        trace('NATIVE DEMOLISH gone=%s occupied=%s',tostring(not wall.at(site)),tostring(require('footprint').occupied(site)))
        cross(pt(-260,125),true)
    end)
    at(24.9,function() privateFrame(5) end)
    at(27,function() trace('ISOLATED_COMPLETE NATIVE') end)
end
