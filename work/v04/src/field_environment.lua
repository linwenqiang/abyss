local lights={}
return function(player,trace)
    -- One non-targetable, collision-free carrier per static material batch.
    -- Created only at map boot, outside the round reset path.
    local function layer(id)
        local carrier=assert(y3.unit.create_unit(player,520020,y3.point.create(0,0),0))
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
    local basalt=layer(134293103)
    for id=134293104,134293108 do layer(id) end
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
    trace('BASALT model=%s lights=%d terrain=%s',basalt:get_model(),#lights,y3.game.get_point_texture(y3.point.create(0,0)))
end
