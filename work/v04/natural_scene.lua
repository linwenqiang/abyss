-- 只在全新私桌副本加载。使用正式按键、点选、轮盘和自然时钟，不改人物、敌人或经济数据。
do
    local ui,layout=require 'ui_v4',require 'battle_layout'
    layout.probe={.5,.5}
    local index,stamp,shotAt,phaseAt,phase=0,0,-1,0,''
    local delayed,done,readied={},false,false
    local function point(x,y) return y3.point.create(x,y) end
    local sites={
        farm=point(-925,325),gun=point(-25,125),front=point(225,125),flank=point(225,-125),
        wood=point(-625,-125),rear=point(-25,-125),guard=point(-575,725),
    }
    local function site(id) return wall.at(sites[id]) end
    local function event() return events.snapshot(now()) end
    local function report(tag)
        local farms,slots,duo=0,0,0
        for _,w in ipairs(wall.structures()) do
            if meme.has(w,'G') then farms=farms+1 end
            if meme.has(w,'G') and meme.has(w,'F') then duo=duo+1 end
            slots=math.max(slots,meme.capacityOf(w))
        end
        local e=event()
        trace('NATURAL tag=%s t=%.2f stage=%s wave=%d alive=%d hp=%d wood=%d bases=%d farms=%d double=%d cap=%d event=%s:%s G=%d X=%d Z=%d E=%d C=%d F=%d',
            tag,now()-beginAt,stage,waveIndex,aliveCount(),hp(explorer.hero),wall.wood(),wall.count(),farms,duo,slots,
            e and e.id or '-',e and e.phase or '-',meme.bag.G,meme.bag.X,meme.bag.Z,meme.bag.E,meme.bag.C,meme.bag.F)
    end
    local function economy()
        local sums,balance={},8
        for _,row in ipairs(wall.ledger()) do
            assert(not row.reason:find('调试',1,true))
            balance=balance+row.delta
            assert(balance==row.balance and balance>=0)
            sums[row.reason]=(sums[row.reason] or 0)+row.delta
        end
        assert(balance==wall.wood())
        local expansion=0
        for i=3,6 do
            local spent=-(sums['扩槽 '..i] or 0)
            if stage=='win' then assert(spent==meme.price[i]) end
            expansion=expansion+spent
        end
        trace('NATURAL_LEDGER opening=8 ore=%d auto=%d hand=%d construction=%d expansion=%d balance=%d',
            sums['原质富矿'] or 0,sums['自动采集'] or 0,sums['手采'] or 0,-(sums['预扣'] or 0)-(sums['撤销'] or 0),expansion,balance)
    end
    local function capture(label)
        if now()-shotAt<.85 or delayed[label] then return false end
        delayed[label]=true
        shotAt=now()
        index=index+1
        local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
        local u=explorer.hero:get_point()
        report('shot'..index..'-'..label)
        trace('P0SIZE %d %d %d',index,w,h)
        trace('P0SHOT %d %.3f %d %.1f %.1f %.1f %.1f %d',index,now(),explorer.hero:get_id(),u:get_x(),u:get_y(),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
        GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('PREFIX%04d',index),w,h)
        return true
    end
    local function clickAt(button,p,u) click(button,{player=explorer.player,pointing_world_pos=p,unit=u}) end
    local function build(id)
        if input.building or wall.wood()<1 or site(id) then return false end
        command('Q')
        clickAt('LEFT',sites[id])
        if input.building~='work' then
            trace('NATURAL rejected=%s reason=%s',id,tostring(wall.status()))
            command('ESCAPE')
            return false
        end
        report('build-'..id)
        return true
    end
    local function selectSite(id)
        local w=site(id)
        if w then
            clickAt('LEFT',sites[id],w.unit)
            if wall.selection()==w then return w end
        end
    end
    local function equip(id,key)
        local w=site(id)
        if not w or meme.bag[key]==0 or meme.has(w,key) then return false end
        for i,s in ipairs(meme.slots(w)) do
            if s.open and not s.item and selectSite(id) then
                command('KEY_'..((i+4)%10));command(key)
                assert(meme.has(w,key))
                report('equip-'..id..'-'..key)
                return true
            end
        end
    end
    local function unlock(id,i)
        local w=site(id)
        if not w or meme.capacityOf(w)~=i-1 or wall.wood()<meme.price[i] or not selectSite(id) then return false end
        local before=wall.wood()
        local width=1920/layout.scale(2560,1440)
        for _,r in ipairs(ui.sockets) do
            if r.v4_index==i then
                layout.probe={(r.center[1]+width-ui.canvas[1])/width,1-r.center[2]/ui.canvas[2]}
                queue('LEFT',{player=explorer.player},false)
                input.pending.LEFT=nil
                layout.probe={.5,.5}
                assert(meme.capacityOf(w)==i and wall.wood()==before-meme.price[i])
                stamp=now()-beginAt+1.2
                report('unlock'..i..'-'..id)
                return true
            end
        end
    end
    local function orderAttack(t)
        local boss=tide.boss
        if boss and boss.area then
            local p=explorer.hero:get_point()
            if tide.inside(boss.area,p:get_x(),p:get_y()) then
                clickAt('RIGHT',point(-340,p:get_y()>105 and 590 or -380))
                stamp=t+1.8
            end
            return
        end
        local active=event()
        if active and active.id=='raid' and active.phase=='active' then
            for _,u in ipairs(enemies) do
                if manual[u] and live(u) then
                    if u~=input.beast or input.order~='attack' then clickAt('RIGHT',u:get_point(),u) end
                    return
                end
            end
        end
        if live(input.beast) and input.order=='attack' then return end
        local u,r=nearest()
        if u and r<815 then
            clickAt('RIGHT',u:get_point(),u)
            stamp=t+.8
        end
    end
    local function play(t)
        if t>235 then error('normal clock exceeded') end
        local status=stage..waveIndex
        if status~=phase then
            phaseAt,phase=t,status
            report('phase')
        end
        if stage=='win' or stage=='lose' then
            if t-phaseAt>.55 and capture('result') then
                done=true
                economy()
                y3.timer.wait(1.3,function() trace('ISOLATED_COMPLETE NATURAL %s %d',stage,index) end)
            end
            return
        end
        if not readied then
            assert(round==1 and stage=='prep' and combat.prep==24 and combat.rest==10 and wall.wood()==8)
            assert(meme.bag.G==1 and meme.bag.X==1 and not spawnPaused and not combat.hero.god and not combat.monster.god)
            readied=true
        end
        local e=event()
        if t>=2.5 and t<4 then capture('opening') end
        if e and e.phase=='active' then
            if e.id~='ore' or (e.gain or 0)>=4 then capture(e.id) end
        end
        if stage=='fight' and t-phaseAt>1 then capture('wave'..waveIndex) end
        if tide.boss and tide.boss.called then capture('rally') end
        local gun=site('gun')
        if gun and meme.capacityOf(gun)>=3 then capture('slots'..meme.capacityOf(gun)) end
        local farm=site('farm')
        if farm and meme.has(farm,'F') and farm.harvesting then capture('double') end
        if t<stamp or input.building then return end
        stamp=t+.6
        if stage=='prep' then
            if t<3 then return end
            if build('farm') or equip('farm','G') or build('gun') or equip('gun','X') or build('front') or build('flank') then return end
        elseif waveIndex>=2 then
            if stage=='rest' then
                if not delayed[status] then
                    delayed[status]=true
                    clickAt('RIGHT',waveIndex==3 and point(-525,425) or point(-260,105))
                    return
                end
                if build('wood') or equip('wood','G') or build('rear') or equip('rear','X') then return end
                if build('gun') or equip('gun','X') then return end
                if waveIndex==3 and build('guard') then return end
                if build('front') or equip('front','Z') or equip('gun','E') then return end
                if unlock('gun',3) or unlock('gun',4) then return end
                if waveIndex==3 and e and e.phase=='active' then orderAttack(t);return end
                if build('flank') then return end
            end
            if equip('farm','F') or equip('gun','C') or equip('gun','F') then return end
            if stage=='rest' and waveIndex==4 and (unlock('gun',5) or unlock('gun',6)) then return end
        end
        if battling() then orderAttack(t) end
    end
    y3.timer.loop(.2,function()
        if done or not beginAt then return end
        local ok,err=xpcall(play,debug.traceback,now()-beginAt)
        if not ok then done=true;trace('FRAME_ERROR %s',tostring(err)) end
    end,'Natural 9201')
end
