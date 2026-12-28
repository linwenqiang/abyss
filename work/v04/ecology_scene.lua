-- Isolated route. Natural game clock, player commands and wheel hit testing only.
do
    ecology.seed=72
    local layout=require 'battle_layout'
    layout.probe={.5,.5}
    local index,lastShot,step,lastReport,deadline=0,0,0,0,0
    local function shot()
        index=index+1
        lastShot=now()
        privateFrame(index)
    end
    local function equip(key,i)
        if meme.bag[key]>0 and not meme.has(meme.hero,key) then
            command('HERO')
            command('KEY_'..(4+i))
            command(key)
            trace('EQUIP %s %s',key,meme.role(meme.hero))
        end
    end
    local function unlock(i)
        local ui=require 'ui_v4'
        command('HERO')
        local width=1920/layout.scale(2560,1440)
        for _,r in ipairs(ui.sockets) do
            if r.v4_index==i then
                layout.probe={(r.center[1]+width-ui.canvas[1])/width,1-r.center[2]/ui.canvas[2]}
                queue('LEFT',{player=explorer.player},false)
                input.pending.LEFT=nil
                layout.probe={.5,.5}
                assert(meme.capacityOf(meme.hero)==i)
            end
        end
    end
    local sites={{325,-2325},{125,-2425},{525,-2325},{325,-2125},{725,-2425}}
    local cursor,site=0,nil
    local function fortify()
        if input.building then return end
        if site then
            local w=wall.at(site)
            if w then
                click('LEFT',{player=explorer.player,pointing_world_pos=site,unit=w.unit})
                command('X',1)
                command('O',2)
                trace('OUTPOST kit=%s wood=%d',meme.role(w),wall.wood())
                command('HERO')
            end
            site=nil
        end
        if wall.count()==0 and cursor<#sites then
            cursor=cursor+1
            site=y3.point.create(table.unpack(sites[cursor]))
            command('Q')
            click('LEFT',{player=explorer.player,pointing_world_pos=site})
            if input.building~='work' then command('ESCAPE');site=nil end
            return
        end
        if hp(explorer.hero)>=316 then step=7 end
    end
    local function run(timer)
        local t=now()
        if t<4 then return end
        if step==0 then shot();step=1;return end
        if step==1 and t>=6 then ecology.seed=17;reset();step=2;return end
        if step==2 and t>=8 then shot();step=20 end
        if t<9 then return end
        local world=info.world
        local hero=explorer.hero
        local g=world.groups
        if t>lastReport+1 then
            trace('ROUTE t=%.1f step=%d hp=%d wood=%d pos=%.0f,%.0f active=%d cleared=%d kit=%s',t,step,hp(hero),wall.wood(),hero:get_point():get_x(),hero:get_point():get_y(),world.active,world.cleared,meme.role(meme.hero))
            lastReport=t
            camera.center()
        end
        if stage=='win' or stage=='lose' or t>182 then
            if step~=99 then step=99;deadline=t+2;return end
            if t>=deadline then
                shot();timer:remove()
                y3.timer.wait(2,function() trace('ISOLATED_COMPLETE ECO %d %s',index,stage) end)
            end
            return
        end
        if step==20 then
            step=3
            equip('X',1);equip('G',2)
            click('RIGHT',{player=explorer.player,pointing_world_pos=grove.nodes[1].p})
            return
        end
        if step==3 then
            if wall.wood()<20 and t<22 then return end
            unlock(3)
            if wall.wood()>=12 then unlock(4) end
            move(y3.point.create(1450,-245))
            step=4;deadline=t+5
            return
        end
        if step==4 then
            if not (g[6].alert and g[5].alert) and t<deadline then return end
            step=5
        end
        if t-lastShot>(step==6 and 12 or 4) then shot() end
        equip('Z',2);equip('E',3)
        if meme.capacityOf(meme.hero)>=4 then equip('L',4) end
        if step==5 and world.cleared>=4 and world.active==0 then step=6 end
        if step==6 then fortify();return end
        local priority={6,5,7,2,3,4,1}
        for _,id in ipairs(priority) do
            if g[id].alert or id==6 or id==5 or id==7 or id==1 then
                for _,p in ipairs(g[id].units) do
                    if live(p.u) then
                        if id==1 and step==5 then step=6;return end
                        if input.order~='attack' or input.beast~=p.u then attack(p.u,'explore') end
                        return
                    end
                end
            end
        end
    end
    y3.timer.loop(.25,function(timer)
        local ok,err=xpcall(run,debug.traceback,timer)
        if not ok then trace('FRAME_ERROR %s',err);timer:remove();trace('ISOLATED_COMPLETE ECO %d error',index) end
    end)
end
