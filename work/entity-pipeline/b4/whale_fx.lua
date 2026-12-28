local M={}
function M.init(p,whale,create,crest)
    local pool={}
    local function particle(id,point,size,time)
        local fx=y3.particle.create{type=id,target=point,scale=size,time=time,height=35,immediate=true}
        log.info('B4FX '..id..' '..tostring(fx and fx:get_handle()~=nil))
    end
    function M.sound(id)
        local s=y3.sound.play_with_object(p,id,whale.u,{loop=false})
        log.info('B4SOUND '..id..' '..tostring(s~=nil))
    end
    function M.hit(a,heavy)
        particle(105180,a.u:get_point(),heavy and 1.35 or .65,.45)
        if heavy then
            M.sound(101521)
            y3.camera.camera_shake_with_decay(p,4,24,15,.14,0)
        end
    end
    function M.warn(sweep)
        particle(105630,whale.u:get_point(),1.15,1.2)
        M.sound(sweep and 108829 or 129149)
    end
    function M.weak()
        particle(101734,whale.u:get_point(),2,2.4)
        M.sound(108829)
    end
    function M.clear()
        for _,u in ipairs(pool) do u:remove() end
        pool={}
    end
    function M.ridge(sweep,x,y,yaw,t)
        local count=sweep and 16 or 6
        for i=1,count do
            local deg=sweep and i*360/count or yaw
            local a=math.rad(deg)
            local d=sweep and 680 or (300+(i-1)*164)
            local pt=y3.point.create(x+d*math.cos(a),y+d*math.sin(a))
            if not pool[i] then
                local u=create(p,520020,pt,deg,1,0)
                u:add_state('无法被选中')
                u:add_state('无视动态碰撞')
                u:replace_model(crest)
                pool[i]=u
            end
            local u=pool[i]
            u:set_scale(1.02+.06*math.cos(7*t-i))
            u:set_height(2+28*t+11*math.sin(9*t-i),0)
            if not sweep then
                local drift=35*math.sin(t*4-i*.7)
                u:set_point(y3.point.create(x+(d+drift)*math.cos(a),y+(d+drift)*math.sin(a)),false)
            end
        end
    end
end
return M
