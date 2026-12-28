local lights={}
return function(player,trace)
    -- Non-targetable, collision-free carriers for the ground and moving batches.
    -- Created only at map boot, outside the round reset path.
    local function layer(id,x,y)
        local carrier=assert(y3.unit.create_unit(player,520020,y3.point.create(x or 0,y or 0),0))
        carrier:set_name_show_type('无')
        carrier:set_blood_bar_type('无')
        carrier:set_alert_range(0)
        carrier:set_collision_radius(0)
        for _,state in ipairs({'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','无视动态碰撞','AI无视'}) do
            carrier:add_state(state)
        end
        carrier:replace_model(id)
        carrier:set_scale(1)
        carrier.handle:api_hide_head_bar(true)
        carrier.handle:api_set_unit_is_mini_map_show(false)
        trace('GROTTO model=%s',carrier:get_model())
        return carrier
    end
    require('scenery_cells')(require('wall').blockScenery,trace)
    require('shelf_cells')(require('wall').blockScenery,trace)
    local basalt=layer(134293103)
    -- Unit carriers outside the camera can be culled independently of their
    -- meshes. Keep a nearby copy of the same phase-aligned 30 m stone tiles.
    -- Shelf and forest are static. Neither joins the per-frame wind loop.
    local sector=134293129
    for x=-3000,3000,3000 do
        for y=-3000,3000,3000 do
            layer(134293128,x,y)
            if x~=0 or y~=0 then
                layer(sector,x,y)
                sector=sector+1
            end
        end
    end
    local banks={}
    for i=1,6 do
        local id=i==1 and 134293104 or 134293113+3*(i-2)
        banks[i]={layer(id),layer(id+1),layer(id+2)}
    end
    layer(134293107)
    layer(134293108)
    y3.game.set_day_night_time(19.20)
    y3.game.set_day_night_speed(0)
    -- 创建高度使用米，位置和范围回读为厘米。首帧读到的是默认值。
    local config={
        {-580,315,1360,1280,255,90,32},
        {45,355,1320,1060,255,100,45},
        {-260,970,1170,570,44,157,236},
    }
    for i,c in ipairs(config) do
        local light=assert(y3.light.create_point_light_at_point(y3.point.create(c[1],c[2]),3.05))
        lights[i]=light
        y3.timer.wait(.3,function()
            light:set_shadow_casting_status(false)
            for j,key in ipairs({'light_range','light_intensity','light_color_r','light_color_g','light_color_b'}) do
                light:set_point_light_attribute(key,c[j+2])
            end
        end)
        y3.timer.wait(1,function()
            local function get(key) return light:get_light_attribute(key) end
            trace('LIGHT %d x=%.2f y=%.2f height=%.2f range=%.2f intensity=%.2f rgb=%.0f,%.0f,%.0f shadow=%s',i,
                get('position_x'),get('position_z'),get('position_y'),get('light_range'),get('light_intensity'),
                get('light_color_r'),get('light_color_g'),get('light_color_b'),tostring(light:get_light_cast_shadow_state()))
        end)
    end
    -- All motion is cosmetic. The single timer and the carriers live for the map lifetime.
    local grove,wall=require 'grove',require 'wall'
    local sin,pi=math.sin,math.pi
    local function move(u,x,y)
        u:set_point(y3.point.create(x,y),false)
    end
    local fires={}
    for i=1,2 do
        local f={body=layer(134293109),tip=layer(134293109),sparks={}}
        fires[i]=f
        for j=1,3 do f.sparks[j]=layer(134293110) end
    end
    local dust={layer(134293111),layer(134293112)}
    -- Period, phase, major-axis amplitude and heading. Paired cap and dew never shear.
    local wind={{4.83,.2,12,.35},{3.57,1.14,8,-.71},{5.41,2.17,11,.87},
                {3.14,3.22,7,.29},{4.28,4.3,13,-.36},{5.66,5.11,10,1.23}}
    local frame=0
    local function animate()
        frame=frame+1
        local t=y3.game.current_game_run_time()
        for i,f in ipairs(fires) do
            local c=config[i]
            local a=t+i*1.73
            local flicker=.53*sin(a*5.6)+.31*sin(a*8.7)+.16*sin(a*13.2)
            move(f.body,c[1]+7*sin(4*a),c[2]+5*sin(a*5.5))
            local breeze=sin(t*1.34)+.42*sin(3.8*a)
            move(f.tip,c[1]+13*breeze,c[2]+6*sin(3*a))
            f.tip:set_height(146+11*flicker,0)
            f.tip:set_scale(.47+.11*sin(7*a)-.08*flicker)
            f.tip:set_facing((a*73+90)%360,0)
            f.body:set_height(110,0)
            f.body:set_scale(1.08+.235*flicker)
            f.body:set_facing((a*117+25*sin(a*5))%360,0)
            if frame>12 then
                lights[i]:set_point_light_attribute('light_intensity',c[4]*(1+.08*sin(2.8*a)+.065*flicker))
            end
            for j,s in ipairs(f.sparks) do
                local age=(t*(.54+.063*j)+.31*i+j/3)%1
                local drift=age*age
                move(s,c[1]+drift*(30+19*breeze)+18*sin(a*3+j*2),c[2]+18*sin(a*2+j*5))
                s:set_height(140+age*(165+j*23),0)
                s:set_scale(.03+(1.21-.13*j)*sin(age*pi)^.85)
            end
        end
        for i,u in ipairs(dust) do
            local a=t*(.38+.13*i)+i*3
            move(u,113*sin(a)+39*sin(2*a),73*sin(a*.84+3))
            u:set_height(65+56*sin(a*1.53),0)
            u:set_scale(1+.027*sin(a*.63))
        end
        for i=frame==1 and 1 or 1+frame%3,#banks,frame==1 and 1 or 3 do
            local bank=banks[i]
            local w=wind[i]
            local phase=t*2*pi/w[1]-w[2]
            local drift=w[3]*(sin(phase)+.19*sin(phase*1.73+.53*i))
            local x=drift*math.cos(w[4])
            local y=drift*sin(w[4])+2.8*sin(1.2*phase)
            move(bank[1],x,y)
            move(bank[2],x,y)
            local leaf=phase*1.29-.6
            move(bank[3],.49*w[3]*sin(leaf),3.6*sin(leaf+w[4]))
        end
        do
            for j=1+frame%2,#grove.nodes,2 do
                local n=grove.nodes[j]
                if n.u and n.u:is_exist() and not n.restore then
                    local period=2.81+(j*17%31)*.094
                    local phase=t*2*pi/period+j*2.39996
                    local pulse=sin(phase)*.83+.17*sin(phase*1.81)
                    n.u:set_scale(n.scale*(n.left==0 and .81 or 1+(.041+.006*(j%5))*pulse))
                end
            end
            if frame%2==0 then wall.breathe(t) end
        end
        if frame==60 then trace('LIVING tick=%d nodes=%d fires=2 sparks=6 clouds=2',frame,#grove.nodes) end
    end
    animate()
    y3.timer.loop(1/30,animate)
    trace('BASALT model=%s lights=%d terrain=%s',basalt:get_model(),#lights,y3.game.get_point_texture(y3.point.create(0,0)))
end
