-- Private 9401 only. Set up known distances and health, then observe production timers and damage.
do
    local depth,R=require 'depth',require 'debug_registry'
    local function apply(id,v) assert(R.apply(id,v),id) end
    local function pt(x,y) return y3.point.create(x,y) end
    local function build(site)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=site})
        assert(input.building=='work',tostring(wall.status()))
    end
    local function startCase()
        apply('game.defaults')
        apply('game.pause',true)
        apply('build.instant',true)
        apply('hero.god',true)
        apply('game.all')
        require('camera_panel').show(false)
        camera.panTo(pt(250,105))
    end
    local shot=0
    local function snap(label)
        shot=shot+1
        trace('DEPTH_FRAME i=%d label=%s actors=%d',shot,label,#enemies)
        privateFrame(shot)
    end
    local function spawnAt(kind,x,y)
        local u=assert(spawnGroup(1,true,tide.create(kind),nil,{x=x,y=y}))
        assert(tonumber(u:get_model())==tide.get(u).model)
        return u
    end
    local front,gun=pt(225,125),pt(-25,125)
    local boss,guard,tower,sac,eel,ram,bell
    local i,steps=0,{}
    local function at(t,f) steps[#steps+1]={t,f} end
    at(2.6,function() startCase();build(front) end)
    at(3.1,function() guard=assert(wall.at(front));command('Z',1);assert(meme.has(guard,'Z'));build(gun) end)
    at(3.7,function()
        tower=assert(wall.at(gun))
        apply('game.boss')
        boss=assert(tide.boss)
        boss.unit:set_point(pt(555,125),false)
        apply('monster.frozen',true)
        camera.panTo(pt(250,105))
    end)
    at(8.3,function() assert(boss.area and boss.area.shape=='line');snap('line') end)
    at(9.8,function()
        assert(not boss.area and boss.kind.exposed>now())
        snap('parry')
    end)
    at(12.9,function()
        assert(boss.energy and boss.energy>0)
        snap('throat')
        meme.swap(tower,'X',nil,1)
        meme.swap(tower,'L',nil,2)
        assert(meme.effects(tower).cutCast)
    end)
    at(14.5,function()
        trace('DEPTH_INTERRUPT hp=%g energy=%s exposure=%s',boss.unit:get_hp(),tostring(boss.energy),tostring(boss.kind.exposed))
        assert(not boss.area and boss.kind.exposed>now())
        snap('interrupt')
        meme.swap(tower,'V',nil,1)
    end)
    at(16.7,function() boss.unit:set_hp(535) end)
    at(17.3,function()
        assert(boss.area and boss.area.shape=='fan' and boss.called and #enemies==6)
        for _,u in ipairs(enemies) do if tide.get(u).id=='sac' then sac=u end end
        assert(sac);snap('fan')
    end)
    at(18.1,function() sac:set_hp(0) end)
    at(18.6,function() assert(depth.pending());snap('fuse') end)
    at(19.7,function()
        assert(boss.kind.armor==2)
        trace('DEPTH_ARMOR armor=%d hp=%g',boss.kind.armor,boss.unit:get_hp())
        snap('shatter')
    end)
    at(21,function() startCase();build(front) end)
    at(21.6,function()
        guard=assert(wall.at(front));command('Z',1)
        apply('monster.frozen',true)
        arrival=now()
        ram=spawnAt('ram',525,125)
        bell=spawnAt('bell',575,475)
    end)
    at(23.1,function() assert(tide.get(ram).cast and tide.get(bell).cast);snap('root') end)
    at(24.6,function() assert(tide.get(ram).exposed>now());snap('shell') end)
    at(26,function() startCase();build(front) end)
    at(26.5,function()
        guard=assert(wall.at(front));command('X',1)
        apply('monster.frozen',true)
        apply('monster.max',1500)
        arrival=now()
        eel=spawnAt('eel',425,125);sac=spawnAt('sac',425,-175)
        command('BAG_PAGE')
    end)
    at(29,function()
        assert(tide.get(eel).cast and guard.slowUntil>now())
        trace('DEPTH_MODELS sac=%d eel=%d',sac:get_model(),eel:get_model())
        snap('siphon')
    end)
    at(31,function() startCase();apply('monster.max',5000);apply('build.invincible',true);build(front) end)
    at(31.6,function()
        command('F',1);command('O',2)
        arrival=now()
        for n=1,30 do
            spawnAt(({'fin','ram','bell','sac','eel'})[1+(n-1)%5],-455+((n-1)%6)*190,-285+math.floor((n-1)/6)*195)
        end
        assert(#enemies==30)
    end)
    local first,frames
    at(34,function() snap('load30') end)
    at(35.5,function() first=python.debug_ns_timestamp();frames=0 end)
    at(44,function()
        local elapsed=(python.debug_ns_timestamp()-first)/1e9
        assert(#enemies==30)
        for _,u in ipairs(enemies) do assert(live(u)) end
        trace('DEPTH_FPS count=30 frames=%d real=%.3f hz=%.3f configured=%d',frames,elapsed,frames/elapsed,GameAPI.api_get_logic_fps())
        first=nil
        apply('game.defaults')
    end)
    at(45,function() assert(not depth.pending() and not tide.boss and #enemies==0);snap('reset') end)
    at(46.3,function() trace('ISOLATED_COMPLETE DEPTH %d',shot) end)
    y3.ltimer.loop_frame(1,function(timer)
        if first then frames=frames+1 end
        local step=steps[i+1]
        if not step then timer:remove();return end
        if now()<step[1] then return end
        i=i+1
        local ok,err=xpcall(step[2],debug.traceback)
        if not ok then timer:remove();trace('FRAME_ERROR step=%d %s',i,tostring(err)) end
    end)
end
