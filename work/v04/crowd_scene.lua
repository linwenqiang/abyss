-- Private 2K fixture. One boss, 29 live attackers, no user input.
do
    ecology.seed=17
    local layout=require 'battle_layout'
    local pt=y3.point.create
    local R=require 'debug_registry'
    local boss,k,b
    local n,nextShot,cut=0,3.4,0
    local function at(t,fn)
        y3.timer.wait(t,function()
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then trace('FRAME_ERROR %s',err) end
        end)
    end
    at(2,function()
        require('camera_panel').show(false)
        assert(R.apply('hero.god',true))
        assert(R.apply('monster.god',true))
        info.nextSurvey=math.huge
        clearEnemies()
        info.world.groups[1].alert=true
        k=tide.create('boss','ZC')
        boss=assert(spawnGroup(1,false,k,nil,{x=55,y=105}))
        b=k.encounter
        b.index,b.next=2,2.4
        for i=1,29 do
            local a=i*2.39996
            local r=350+math.floor(i/8)*135
            local kind=tide.create(({'fin','ram','bell','eel'})[1+i%4],({'Z','C','X','F',''})[1+i%5])
            assert(spawnGroup(1,false,kind,nil,{x=-260+r*math.cos(a),y=105+r*math.sin(a)}))
        end
        assert(#enemies==30)
        refresh()
    end)
    for i=1,20 do
        at(2.6+(i-1)*1.6,function()
            camera.panTo(pt(-260+math.sin(i*2.1)*320,105+math.cos(i*1.3)*190))
            boss:set_hp(k.hp*(.52+.024*((i*7)%21)))
        end)
    end
    layout.sampleCrowd=function(t)
        if not b or n>=20 then return end
        if b.energy and b.due-t<1.12 then
            require('depth').hit(boss,t,90,{},explorer.hero)
            b.index=2
            cut=cut+1
        end
        if t+.00001<nextShot then return end
        local rows,visible,drawn,dup={},0,0,0
        for _,u in ipairs(enemies) do
            if live(u) then
                local p,kind=u:get_point(),tide.get(u)
                local x,y=y3.game.world_pos_to_camera_pos(p)
                y=1440-y
                local bar=layout.auditBars[kind]
                if x>0 and x<2560 and y>0 and y<1440 then visible=visible+1 end
                if bar then drawn=drawn+1;dup=dup+bar[5]-1 end
                rows[#rows+1]=string.format('%d,%s,%.2f,%.2f,%.2f,%.2f,%s',u:get_id(),kind.id,p:get_x(),p:get_y(),x,y,bar and string.format('%.2f,%.2f,%.2f,%.2f',table.unpack(bar)) or '-')
            end
        end
        if #rows~=30 or visible~=30 then trace('FRAME_ERROR crowd count=%d visible=%d',#rows,visible);return end
        n=n+1
        local warn=layout.auditWarnings[1]
        trace('CROWD n=%d t=%.3f alive=%d onscreen=%d drop=%d dup=%d top=%s charge=%s weak=%s warn=%s',n,t,#rows,visible,30-drawn,dup,tostring(layout.auditTop),tostring(b.energy~=nil),tostring((k.exposed or 0)>t),warn and string.format('%.2f,%.2f,%.2f,%.2f',table.unpack(warn)) or '-')
        for i=1,30,5 do trace('BODIES %d %s',n,table.concat(rows,';',i,i+4)) end
        privateFrame(n)
        nextShot=nextShot+1.6
    end
    at(35,function()
        assert(n==20 and #enemies==30 and live(boss))
        trace('LOAD_BEGIN count=30')
        at(1,function()
            local ns=python.debug_ns_timestamp
            local start=ns()
            local prev,dt=start,{}
            y3.ltimer.loop_frame(1,function(timer)
                local t=ns()
                dt[#dt+1]=(t-prev)/1e6
                prev=t
                if #dt==480 then
                    timer:remove()
                    table.sort(dt)
                    local visible=0
                    for _,u in ipairs(enemies) do
                        local x,y=y3.game.world_pos_to_camera_pos(u:get_point())
                        if live(u) and x>0 and x<2560 and y>0 and y<1440 then visible=visible+1 end
                    end
                    assert(visible==30 and layout.auditBars[k] and layout.auditTop)
                    trace('LOAD_END count=%d frames=480 hz=%.3f p95=%.2f p99=%.2f max=%.2f',visible,480e9/(t-start),dt[456],dt[476],dt[480])
                    trace('ISOLATED_COMPLETE CROWD cuts=%d',cut)
                end
            end)
        end)
    end)
end
