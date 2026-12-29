-- Private fixture only. Observe the actual HP delta, hurt queue and projected line.
do
    ecology.seed=17
    -- Split screenshot requests across replays, never alter the firing cadence.
    local args=require 'y3.develop.arg'
    local phase=assert(tonumber(args.lua_hit_phase))
    local R=require 'debug_registry'
    local pt=y3.point.create
    local site=pt(-75,125)
    local w,u,k
    local seq,frames=0,0
    local snap,arrived,removed,completed
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    local function add()
        k=tide.create('ram')
        k.hp=2000
        u=assert(spawnGroup(1,true,k,nil,{x=350,y=125}))
        trace('SYNC target=%d x=%.1f y=%.1f',u:get_id(),u:get_point():get_x(),u:get_point():get_y())
    end
    require('battle_layout').hitProbe=function(event,target,value)
        local t=now()
        if completed then return end
        if event=='start' then
            assert(target==u)
            seq=seq+1
            arrived,removed=false,false
            if seq==21 then k.exposed=t+.45;tide.visualDirty=true end
        end
        if event~='tick' then
            if event=='line' and value==1 then
                if arrived then return end
                arrived=true
            end
            trace('SYNC n=%d frame=%d t=%.6f %s %.6f',seq,frames,t,event,value or 0)
            if event=='deal' then snap=seq end
            return
        end
        frames=frames+1
        if snap then
            if (snap-1)%3+1==phase then
                trace('SYNC shot=%d phase=%d',snap,phase)
                privateFrame(math.ceil(snap/3))
            end
            if snap==21 then
                at(.066,function() trace('SYNC weak outline=%d hp=%.3f',k.outline,u:get_hp()) end)
            end
            snap=nil
        end
        if seq>=22 and w.shot and t-w.shot.started>=.06 and not removed then
            removed=true
            local n=seq
            if n==22 then u:set_point(pt(1050,125)) else u:kill_by(explorer.hero) end
            trace('SYNC cancel=%d t=%.6f',n,t)
            at(.28,function()
                trace('SYNC verify=%d pending=%s bolts=%d hp=%.3f',n,tostring(w.shot~=nil),require('tower_ring').transients().bolts,live(u) and u:get_hp() or 0)
                if n==22 then u:set_point(pt(350,125))
                else completed=true;trace('ISOLATED_COMPLETE HIT') end
            end)
        end
    end
    at(2,function()
        R.apply('build.instant',true)
        R.apply('monster.frozen',true)
        R.apply('monster.disarmed',true)
        require('camera_panel').show(false)
        command('Q')
        click('LEFT',{player=explorer.player,pointing_world_pos=site})
    end)
    at(2.5,function()
        command('X',1)
        wall.select(nil)
        w=assert(wall.at(site))
        add()
    end)
    at(23,function() if not completed then trace('FRAME_ERROR timeout %d',seq);trace('ISOLATED_COMPLETE FAILED') end end)
end
