-- 原生攻击与伤害提供时钟。短效仅保存落点，死亡、重开后不再引用已移除的单位。
local F={}
local sprite=require 'projected_sprite'
local skills=require 'boss_skills'
local white=require('ui_images').white
local sac,foam=134291040,134291041
local amber,cyan,pearl,violet,mud={255,112,29},{75,249,218},{242,255,218},{203,114,248},{201,224,112}
local sin,cos,pi=math.sin,math.cos,math.pi
local marks,pool,events,shakes={},{},{},{}
local root,hero,scale,used,last,labels=nil,nil,1,0,0,0
local audio=require 'combat_sound'
local owner
local seen={}
local function particle(id,p,size,life)
    if not owner or not y3.particle then return end
    local obj=y3.particle.create{type=id,target=p,scale=size,time=life,height=32,immediate=true}
    if not seen[id] then
        seen[id]=true
        log.info(('[TideFX] particle=%d handle=%s'):format(id,tostring(obj and obj:get_handle())))
    end
end
function F.setup(builder,player)
    hero,owner=builder,player
    audio.setup(owner)
end
function F.reset()
    owner=nil
    audio.setup(nil)
    sprite.hide(pool,1,last)
    for i=1,labels do marks[i]:set_visible(false) end
    last,labels,events,shakes,hero=0,0,{},{},nil
end
local function push(id,x,y,t,c,r,dx,dy)
    events[#events+1]={id=id,x=x,y=y,t=t,c=c,r=r,dx=dx,dy=dy}
end
function F.number(p,amount,weak,t)
    if amount<=0 then return end
    push('number',p:get_x(),p:get_y(),t,weak and {255,218,96} or pearl,weak and 29 or 24)
    events[#events].text=(weak and '×2  ' or '−')..math.floor(amount+.5)
end
function F.snap(u,t)
    local p=u:get_point()
    push('snap',p:get_x(),p:get_y(),t,violet,102)
    particle(105180,p,.62,.24)
    audio.play('snap',p,t)
end
function F.expose(u,t)
    local p=u:get_point()
    particle(105180,p,1.15,.32)
    audio.play('expose',p,t)
end
function F.charge(u,t,id)
    audio.play(id=='eel' and 'snap' or 'charge',u:get_point(),t)
end
function F.blast(b,t)
    local p=y3.point.create(b.x,b.y)
    if b.hostile then
        particle(101734,p,1.32,.43)
        particle(105180,p,1.4,.36)
        audio.play('blast',p,t)
    end
    push('blast',b.x,b.y,t,b.hostile and violet or cyan,b.r)
end
function F.hurt(u,t,source)
    audio.play('hurt',u:get_point(),t)
    local p=u:get_point()
    local x,y=p:get_x(),p:get_y()
    local a,b=source and source.x,source and source.y
    if not a and hero and hero:is_exist() then
        local q=hero:get_point()
        a,b=q:get_x(),q:get_y()
    end
    push('hurt',x,y,t,cyan,53,x-(a or x-1),y-(b or y))
end
function F.death(u,t,k)
    local p=u:get_point()
    audio.play('death',p,t)
    push('death',p:get_x(),p:get_y(),t,{126,196,157},k.boss and 171 or 100)
end
-- Both the ambient and impact clocks write the same composed shell size.
function F.structureScale(w,t)
    local factor=w.breath or 1
    local start=shakes[w]
    if start then
        local age=t-start
        if age>=.23 then shakes[w]=nil
        else factor=factor*(1+.046*sin(age*87)*(1-age/.23)) end
    end
    local size=w.visualScale or w.spec.scale
    if size<w.spec.scale then factor=math.min(1,factor) end
    w.unit:set_scale(size*factor)
end
function F.shake(w,t,owner)
    if w.unit and w.spec then shakes[w]=t end
    if owner and y3.camera and y3.camera.camera_shake_with_decay then
        y3.camera.camera_shake_with_decay(owner,5,30,21,.15,0)
    end
end
function F.hit(u,k,target,t,w)
    if not k then return end
    local p=u:get_point()
    audio.play(k.id,target,t)
    local x,y=target:get_x(),target:get_y()
    local dx,dy=p:get_x()-x,p:get_y()-y
    local d=math.max(1,math.sqrt(dx*dx+dy*dy))
    local f=math.min(.55,(w and 70 or 25)/d)
    local c=k.id=='ram' and mud or k.ranged and violet or cyan
    push(k.id,x+dx*f,y+dy*f,t,c,k.id=='ram' and 102 or 62,dx*(1-f),dy*(1-f))
    if w and k.id=='ram' then F.shake(w,t) end
end
function F.spawn(u,t)
    local p=u:get_point()
    push('spawn',p:get_x(),p:get_y(),t,violet,85)
end
function F.burst(a,t)
    local d=a.length or (a.arc and a.radius*.63 or 0)
    local p=y3.point.create(a.x+a.fx*d,a.y+a.fy*d)
    audio.play('burst',p,t)
    particle(105180,p,1.66,.39)
    particle(101734,p,1.22,.48)
    F.shake({},t,owner)
    if a.shape=='circle' then
        push('sink',a.x,a.y,t,cyan,178)
    else
        for i=-2,2 do
            local d=a.length or a.radius*.75
            local angle=(a.arc or 0)*i/2
            local x,y=d*cos(angle),a.arc and d*sin(angle) or i*a.half*.38
            push(a.shape,a.x+x*a.fx-y*a.fy,a.y+x*a.fy+y*a.fx,t,cyan,84,-a.fx*x,-a.fy*x)
        end
    end
end
local function project(x,y,z)
    local a,b=y3.game.world_pos_to_camera_pos(y3.point.create(x,y,z or 0))
    if a and b then return a*scale,b*scale end
end
local function draw(id,x,y,w,h,z,c,alpha,angle)
    if not x or w<.5 or h<.5 or alpha<2 then return end
    used=used+1
    local n=pool[used]
    if not n then
        n=root:create_child('图片')
        n:set_anchor(.5,.5)
        n:set_intercepts_operations(false)
        pool[used]=n
    end
    if n.fxId~=id then n:set_image(id);n.fxId=id end
    sprite.draw(n,x,y,w,h,z,angle or 0,c,math.min(255,alpha))
end
local function glow(x,y,r,c)
    draw(sac,x,y,r*2,r*1.6,6,c,207)
    draw(sac,x,y,r*.65,r*.65,7,c,255)
end
local function segment(id,x,y,u,v,h,z,c,alpha)
    if not x or not u then return end
    local dx,dy=u-x,v-y
    draw(id,(x+u)/2,(y+v)/2,math.sqrt(dx*dx+dy*dy)+1,h,z,c,alpha,-math.deg(math.atan(dy,dx)))
end
local function warn(a,t,f)
    -- 位置取自锁定的判定，纹理仅填充内部，投影后的边界始终独立。
    if a.length then
        local u,v=project(a.x,a.y)
        local p,q=project(a.x+a.fx*a.length,a.y+a.fy*a.length)
        local r,h=project(a.x-a.fy*a.half,a.y+a.fx*a.half)
        if u and p and r then
            local w=math.sqrt((p-u)^2+(q-v)^2)
            local height=2*math.abs((r-u)*(q-v)-(h-v)*(p-u))/math.max(w,1)
            local angle=180-math.deg(math.atan(q-v,p-u))
            draw(134291044,(p+u)/2,(q+v)/2,w,height,4,{255,255,255},195,angle)
            draw(134291043+math.min(17,math.floor(18*f)),(p+u)/2,(q+v)/2,w,height,5,{255,255,255},170,angle)
        end
    else
        local span=a.arc or pi
        local count=a.arc and 13 or 30
        for i=0,count-1 do
            local angle=math.atan(a.fy,a.fx)+span*((i+.5)*2/count-1)
            local x,y=project(a.x,a.y)
            for j=1,5 do
                local r=a.radius*j/5
                local yaw=angle+.048*sin(i*11+j*7)+.01*sin(t*3+i+j)
                local u,v=project(a.x+cos(yaw)*r,a.y+sin(yaw)*r)
                local wave=math.exp(-((j/5-f+.07*sin(i*5))*6)^2)
                segment(foam,x,y,u,v,6+wave*9,5,i%3==0 and violet or cyan,70+wave*145)
                segment(white,x,y,u,v,1+wave,6,cyan,62+wave*154)
                x,y=u,v
            end
        end
    end
    -- 边界和命中共用同一份世界坐标快照。内层按截面铺带，避免用包围盒填满扇形。
    local pulse=126+15*sin(t*8)
    local function strip(x,y,u,v,width)
        local m,n=project(x,y)
        local p,q=project(u,v)
        segment(white,m,n,p,q,width,3,{76,25,137},pulse)
    end
    if a.arc then
        local prevX,prevY
        for i=1,18 do
            local r=i*a.radius/18
            local w=math.min(r*math.tan(a.arc),math.sqrt(a.radius^2-r^2))
            local x,y=a.x+r*a.fx,a.y+r*a.fy
            local px,py=project(x,y)
            if prevX and px then
                local h=math.sqrt((px-prevX)^2+(py-prevY)^2)*1.02
                strip(x-w*a.fy,y+w*a.fx,x+w*a.fy,y-w*a.fx,h)
            end
            prevX,prevY=px,py
        end
    elseif not a.length then
        local r=a.radius
        for i=-10,10 do
            local d=(i+.0)*r/10
            local w=math.sqrt(math.max(0,r*r-d*d))
            local x,y=a.x+d*a.fx,a.y+d*a.fy
            local m,n=project(x,y)
            local u,v=project(x+r*.1*a.fx,y+r*.1*a.fy)
            if m and u then strip(x-w*a.fy,y+w*a.fx,x+w*a.fy,y-w*a.fx,math.sqrt((u-m)^2+(v-n)^2)*1.01) end
        end
    end
    skills.lines(a,function(x,y,u,v,edge)
        if not edge then return end
        local m,n=project(x,y)
        local p,q=project(u,v)
        segment(white,m,n,p,q,7,12,{62,15,112},210)
        segment(white,m,n,p,q,2.5,13,cyan,250)
    end)
end
local function label(x,y,text,size,c)
    local layout=require 'structure_health'
    if layout.layout then
        local a,b=layout.label(x,y,120,44,146)
        if not a then return end
        x,y=a,b
    end
    labels=labels+1
    local m=marks[labels]
    if not m then
        m=root:create_child('文本')
        m:set_anchor(.5,.5)
        m:set_intercepts_operations(false)
        m:set_z_order(10)
        m:set_ui_size(170,42)
        m:set_text_alignment('中','中')
        marks[labels]=m
    end
    c=c or {255,206,85}
    if m.font~=size then m:set_font_size(size);m.font=size end
    if m.tint~=c then m:set_text_color(c[1],c[2],c[3],255);m.tint=c end
    if m.caption~=text then m:set_text(text);m.caption=text end
    draw(foam,x,y,118,43,9,{8,16,34},245)
    m:set_pos(x,y)
    m:set_visible(true)
end
local function cast(b,t,x,y)
    if b.kind.exposed and t<b.kind.exposed then
        glow(x,y+28,42+10*sin(t*8),{255,187,57})
        glow(x+21,y+28,23-6*sin(t*8),cyan)
        -- depth.label already places the timed vulnerability above the boss.
    end
    local a=b.area
    if not a then return end
    if not a.lit then
        a.lit=true
        audio.play('charge',b.unit:get_point(),t)
        particle(105630,b.unit,.82,math.min(.85,a.skill.windup))
    end
    local f=math.max(0,1-math.max(0,b.due-t)/a.skill.windup)
    warn(a,t,f)
    if a.length then
        local u,v=project(a.x+105*a.fx,a.y+105*a.fy)
        if u then
            for i=-3,3 do
                glow(x+(u-x)*i/3,y+43+(v-y)*i/3,11+22*math.exp(-(i+3-6*f)^2),amber)
            end
        end
    elseif a.arc then
        for i=-3,3 do glow(x+17*i,y+34+12*cos(i),12+17*sin(pi*f+i*.4)^2,cyan) end
    else
        local r=52-39*f
        for i=0,4 do glow(x+r*cos(i*1.257+t*5),y+29+r*.5*sin(i*1.257+t*5),13+12*f,violet) end
    end
end
local function actor(u,k,t)
    local w,b=k.windup,k.encounter
    local hurt=k.hurtUntil and k.hurtUntil>t
    if not (w or b or k.cast or hurt or k.fxScale or k.fxHeight) then return end
    local lift,size=0,1
    local p=u:get_point()
    local x,y=project(p:get_x(),p:get_y())
    if b and x then cast(b,t,x,y) end
    if b and b.area then lift=-18
    elseif b and b.kind.exposed then lift=-32;size=.96 end
    if k.id=='eel' and k.cast and x then
        local target=k.cast.target
        local u,v=project(target.x,target.y,82)
        if u then
            local a,c=project(p:get_x(),p:get_y(),108)
            local f=(t*2)%1
            if a then
                segment(foam,u,v,a,c,26,5,violet,215)
                segment(white,u,v,a,c,3,6,cyan,250)
                glow(u+(a-u)*f,v+(c-v)*f,15,pearl)
            end
        end
    end
    if w and not b then
        local f=math.min(1,math.max(0,(t-w.start)/(w.due-w.start)))
        local swell=sin(pi*f)
        if k.id=='ram' then
            lift=28*swell
            if u.set_animation_speed then
                local rate=f<.55 and .69 or f<.68 and .12 or 2.05
                -- 依据实际逻辑步长积分，补偿顿挫到快速落击的换速误差。
                w.played=(w.played or 0)+(t-(w.last or w.start))*(w.rateNow or .69)
                w.last=t
                if f>=.68 and t<w.due then
                    rate=math.max(.12,math.min(3.5,(w.due-w.start-w.played)/(w.due-t)))
                end
                if w.rateNow~=rate then u:set_animation_speed(w.rate*rate);w.rateNow=rate end
            end
        elseif k.id=='bell' then size=1+.09*swell
        else lift=-13*swell;size=1-.045*swell end
        local a,c=project(p:get_x(),p:get_y(),k.top*.63+lift)
        if a then
            if k.id=='ram' then
                for i=-1,1 do glow(a+10*i,c-4*i*i,11+16*f,amber) end
            elseif k.id=='bell' then
                for i=-1,1,2 do glow(a+i*(23-20*f),c,16+12*f,i==1 and violet or cyan) end
            else
                for i=-1,1,2 do glow(a+i*13,c,9+10*f,cyan) end
            end
        end
    end
    if w and t>=w.due then
        if w.rateNow then u:set_animation_speed(w.rate) end
        k.windup=nil
    end
    if hurt then
        local f=(k.hurtUntil-t)/.16
        if k.id=='ram' then size=size+.037*sin(12*f)
        else
            size=size-(k.boss and .02 or .082)*f
            lift=lift+(k.id=='fin' and 12 or 8)*sin(f*pi)
        end
    end
    if size~=1 or k.fxScale then u:set_scale(k.size*size);k.fxScale=size~=1 end
    if (lift~=0 or k.fxHeight) and u.set_height then u:set_height(lift,0);k.fxHeight=lift~=0 end
end
local function paint(e,t,dense)
    local age=t-e.t
    local x,y=project(e.x,e.y,e.id=='hurt' and 70 or 10)
    if not x then return end
    local r=e.r
    if e.id=='number' then
        label(x+54,y+18+age*90,e.text,e.r,e.c)
        return
    elseif e.id=='blast' then
        local f=age/.4
        local u,v
        for i=0,24 do
            local a=i*pi/12
            local m,n=project(e.x+r*f*cos(a),e.y+r*f*sin(a))
            if u then segment(foam,u,v,m,n,24,6,e.c,248*(1-f*f)) end
            u,v=m,n
        end
        return
    elseif e.id=='death' then
        local fade=1-age/1.5
        draw(foam,x,y,r*(1.15+age*.32),r*.52,3,e.c,205*fade)
        for i=1,3 do
            local a=i*2.09+age*.8
            draw(foam,x+r*.23*cos(a),y+r*.13*sin(a)+age*14,r*.64,r*.35,4,cyan,113*fade*fade,-i*47)
        end
        if age<.4 then draw(foam,x,y+24+30*age,r*1.4,r*.85,6,{189,237,207},147*(1-age/.4)) end
        return
    end
    local f=age/.4
    local u,v
    if e.dx then u,v=project(e.x+e.dx,e.y+e.dy,e.id=='bell' and 135 or 10) end
    if e.id=='fin' and u then
        local a=math.atan(v-y,u-x)
        for i=-3,3 do
            local q=a+i*.24+f*.45
            draw(sac,x+21*cos(q),y+14*sin(q),19,6,7,pearl,246*(1-f),90-math.deg(q))
        end
    elseif e.id=='bell' and u then
        local a,b=u,v
        for i=1,8 do
            local g=i/8
            local m,n=u+(x-u)*g,v+(y-v)*g+sin(pi*g)*(9+4*sin(i*2+t*21))
            segment(foam,a,b,m,n,16,6,violet,200*(1-f))
            segment(white,a,b,m,n,2.3,7,cyan,215*(1-f))
            a,b=m,n
        end
    elseif e.id=='line' and u then
        segment(foam,u,v,x,y,56,5,e.c,147*(1-f))
    end
    if e.id~='hurt' then draw(foam,x,y,r*(.85+f),r*.56,5,e.c,158*(1-f)) end
    local angle=u and math.atan(y-v,x-u) or 0
    if e.id=='hurt' and f<.34 then
        local q=1-f/.34
        draw(foam,x-9*q*math.cos(angle),y-5*q*math.sin(angle),40*q+15,22,6,pearl,215*q)
    end
    local count=dense and 3 or e.id=='ram' and 15 or 8
    for i=1,count do
        local a=e.id=='hurt' and angle+sin(i*2)*.85 or i*2.4
        local d=r*(.15+.61*f)*(.6+i%4*.15)
        local s=(1-f)*r*(.065+i%5*.019)
        draw(sac,x+d*cos(a),y+d*.52*sin(a)+r*.17*sin(pi*f),s*1.5,s,7,i%3==0 and pearl or e.c,255*(1-f*f),-i*137)
    end
end
function F.draw(player,t,units,tide)
    if not player or not y3.ui or not y3.game.world_pos_to_camera_pos then return end
    local h=y3.ui.get_window_height()
    if h<=0 then return end
    root=root or y3.ui.get_ui(player,'CommandHUD')
    if not root then return end
    scale,used=1080/h,0
    local previous=labels
    labels=0
    for _,u in ipairs(units) do
        local k=tide.get(u)
        if k and not k.dying and u:is_exist() and u:is_alive() then actor(u,k,t) end
    end
    for w in pairs(shakes) do
        if not w.unit or not w.unit:is_exist() then shakes[w]=nil
        else F.structureScale(w,t) end
    end
    local limit=used+240
    for i=#events,1,-1 do
        local e=events[i]
        if t-e.t>=(e.id=='death' and 1.5 or e.id=='number' and .72 or .4) then table.remove(events,i)
        elseif used<limit then paint(e,t,#units>=16) end
    end
    for i=labels+1,previous do marks[i]:set_visible(false) end
    sprite.hide(pool,used+1,last)
    last=used
end
return F
