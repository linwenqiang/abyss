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
    local basalt
    for x=-6000,6000,3000 do
        for y=-6000,6000,3000 do layer(134293128,x,y) end
    end
    for x=-1200,1200,2400 do
        for y=-800,800,1600 do
            basalt=layer(134295000+(x>0 and 2 or 0)+(y>0 and 1 or 0),x,y)
        end
    end
    local banks={}
    for _,a in ipairs(require 'field_layout') do
        local u=layer(a[1],a[2],a[3])
        if a[4]>0 then
            local bucket=1+a[4]%3
            banks[bucket]=banks[bucket] or {}
            table.insert(banks[bucket],{u=u,x=a[2],y=a[3],wind=a[4],leaf=a[5]==1})
        end
    end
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
        local f={body=layer(134293109),tip=layer(134293109),sparks={layer(134293110)}}
        fires[i]=f
    end
    local dust,habitat={},nil
    local function cloud(i,x,y,color)
        local u=dust[i] and dust[i].u or layer(134295010+color,x,y)
        dust[i]={u=u,x=x,y=y}
        u:set_facing((i*137)%360,0)
    end
    -- Only a few spores below fixed caps and a low bank above each tidal pit.
    cloud(1,-1180,-960,0)
    cloud(2,1260,1030,0)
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
                if i<=2 then
                    local range=c[3]+(require('research').level[3]==2 and 600 or 0)
                    if c.range~=range then
                        lights[i]:set_point_light_attribute('light_range',range)
                        c.range=range
                    end
                end
                lights[i]:set_point_light_attribute('light_intensity',c[4]*(1+.08*sin(2.8*a)+.065*flicker))
            end
            for j,s in ipairs(f.sparks) do
                local age=(t*(.54+.063*j)+.31*i+j/3)%1
                local drift=age*age
                move(s,c[1]+drift*(30+19*breeze)+18*sin(a*3+j*2),c[2]+18*sin(a*2+j*5))
                s:set_height(140+age*(165+j*23),0)
                s:set_scale(.03+(.55-.09*j)*sin(age*pi)^.85)
            end
        end
        local world=require('ecology').current
        if world and habitat~=world then
            habitat=world
            local index=2
            for _,g in ipairs(world.groups) do
                if g.name=='腐殖潮坑' then
                    index=index+1
                    local r=g.resources[1]
                    cloud(index,r.x,r.y,1)
                end
            end
        end
        for i=frame==1 and 1 or 1+frame%3,#dust,frame==1 and 1 or 3 do
            local d=dust[i]
            local a=t*(.18+.02*(i%5))+i*3
            move(d.u,d.x+24*sin(a)+9*sin(2*a),d.y+20*sin(a*.84+3))
            d.u:set_height(16+10*sin(a*1.53),0)
        end
        for i=frame==1 and 1 or 1+frame%3,#banks,frame==1 and 1 or 3 do
            for _,bank in ipairs(banks[i]) do
                local w=wind[bank.wind]
                local phase=t*2*pi/w[1]-w[2]
                local drift=w[3]*(sin(phase)+.19*sin(phase*1.73+.53*bank.wind))
                local x=drift*math.cos(w[4])
                local y=drift*sin(w[4])+2.8*sin(1.2*phase)
                local leaf=phase*1.29-.6
                move(bank.u,bank.x+(bank.leaf and .49*w[3]*sin(leaf) or x),bank.y+(bank.leaf and 3.6*sin(leaf+w[4]) or y))
            end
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
        if frame==60 then trace('LIVING tick=%d nodes=%d fires=2 sparks=2 clouds=%d',frame,#grove.nodes,#dust) end
    end
    animate()
    y3.timer.loop(1/30,animate)
    trace('BASALT model=%s lights=%d terrain=%s',basalt:get_model(),#lights,y3.game.get_point_texture(y3.point.create(0,0)))
end
