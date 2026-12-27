-- Project world geometry each frame. Reuse non-interactive HUD elements.
local M={}
local white=require 'ui_images'.white
local pool,arrows={},{}
local used,unit,height,width,root,scale
local function canvas(player)
    local h=y3.ui.get_window_height()
    if h<=0 then return false end
    height,width,unit=h,y3.ui.get_window_width(),1080/h
    scale=math.max(.5,math.min(width/1672,height/941))
    root=root or y3.ui.get_ui(player,'CommandHUD')
    return true
end
local function project(x,y,z)
    return y3.game.world_pos_to_camera_pos(y3.point.create(x,y,z))
end
local function line(x,y,a,b,thick,c,alpha,z)
    if not x or not a or math.max(x,a)<0 or math.max(y,b)<0 or math.min(x,a)>width or math.min(y,b)>height then return end
    used=used+1
    local n=pool[used]
    if not n then
        n=root:create_child('图片')
        n:set_image(white)
        n:set_anchor(.5,.5)
        n:set_intercepts_operations(false)
        pool[used]=n
    end
    n:set_z_order(z or 4)
    n:set_pos((x+a)*unit/2,(y+b)*unit/2)
    n:set_ui_size((math.sqrt((x-a)^2+(y-b)^2)+.75)*unit,math.max(1,thick*scale)*unit)
    n:set_widget_relative_rotation(-math.deg(math.atan(b-y,a-x)))
    n:set_image_color(c[1],c[2],c[3],alpha)
    n:set_visible(true)
end
function M.clear()
    for _,n in ipairs(pool) do n:set_visible(false) end
    used=0
end
local fields,event={},nil
function M.reset() M.clear();arrows={};fields={};event=nil end
function M.fire(player,w,p,t)
    local dx,dy=p:get_x()-w.x,p:get_y()-w.y
    local d=math.max(1,math.sqrt(dx*dx+dy*dy))
    local forward=56/d
    arrows[#arrows+1]={x=w.x+dx*forward,y=w.y+dy*forward,a=p:get_x(),b=p:get_y(),start=t}
end
function M.event(e) event=e and e.phase~='result' and e or nil end
function M.field(x,y,r,hostile)
    fields[#fields+1]={x=x,y=y,r=r,hostile=hostile}
end
function M.arc(p,q,t,enemy)
    arrows[#arrows+1]={x=p:get_x(),y=p:get_y(),a=q:get_x(),b=q:get_y(),start=t,arc=true,enemy=enemy}
end
function M.bolt(p,w,t)
    arrows[#arrows+1]={x=p:get_x(),y=p:get_y(),a=w.x,b=w.y,start=t,bolt=true}
end
local blue,red,dark,gold={92,238,231},{255,97,89},{3,14,22},{255,214,106}
function M.draw(player,t,w,r,reason,preview)
    local bosses=require('tide').bosses
    if not event and #fields==0 and #bosses==0 and not w and #arrows==0 and (used or 0)==0 then return end
    if not canvas(player) then fields={};return end
    local previous=used or 0
    used=0
    if event and event.x then
        local e=event
        local alpha=145+math.floor(60*math.sin(t*5))
        local function pointOnEdge(i)
            local a=math.pi*i/12
            if e.hx then
                local x,y=math.cos(a),math.sin(a)
                local scale=math.max(math.abs(x),math.abs(y))
                return project(e.x+e.hx*x/scale,e.y+e.hy*y/scale,8)
            end
            local radius=(e.phase=='forecast' and 185 or 136)+10*math.sin(t*4)
            return project(e.x+radius*math.cos(a),e.y+radius*math.sin(a),8)
        end
        for i=0,23 do
            local x,y=pointOnEdge(i)
            local a,b=pointOnEdge(i+(e.phase=='forecast' and .63 or .94))
            line(x,y,a,b,5,dark,135,5)
            line(x,y,a,b,2.6,e.color,alpha+40,6)
        end
        if e.hx then
            for i=-4,4 do
                local left,right=e.x-e.hx,e.x+e.hx
                local x,y=project(left,e.y+e.hy*i/5-85,6)
                local a,b=project(right,e.y+e.hy*i/5+85,6)
                line(x,y,a,b,5,e.color,48,3)
            end
        end
    end
    for _,f in ipairs(fields) do
        local function edge(i)
            local theta=i*math.pi/16+t*.22
            return project(f.x+f.r*math.cos(theta),f.y+f.r*math.sin(theta),6)
        end
        for i=1,32 do
            local x,y=edge(i)
            local a,b=edge(i+.78)
            local color=f.hostile=='heal' and {93,255,149} or f.hostile and red or blue
            line(x,y,a,b,4,color,35,3)
            line(x,y,a,b,1.4,color,165,4)
        end
    end
    fields={}
    for _,boss in ipairs(bosses) do
        if boss.area then
            require('boss_skills').lines(boss.area,function(x,y,a,b,outline)
                local u,v=project(x,y)
                local p,q=project(a,b)
                line(u,v,p,q,outline and 4 or 3,red,outline and 255 or 115,13)
            end)
        end
    end
    if w then
        local c,alpha=reason and red or blue,reason and 224 or 204
        local function point(i,n,radius)
            local a=i*2*math.pi/n
            return project(w.x+radius*math.cos(a),w.y+radius*math.sin(a))
        end
        for i=0,71 do
            local x,y=point(i,72,r)
            local a,b=point(i+(reason and .6 or 1),72,r)
            line(x,y,a,b,4,dark,158,3)
            line(x,y,a,b,2,c,alpha)
            if reason and i%6==0 and x then
                for _,s in ipairs({-1,1}) do line(x-5,y-5*s,x+5,y+5*s,2,c,alpha) end
            end
        end
        if not reason then
            for i=0,47 do
                local x,y=point(i,48,r)
                local a,b=point(i,48,r-(i%4==0 and 22 or 13))
                line(x,y,a,b,2,c,alpha)
            end
        end
        if not preview then
            local x,y=project(w.x,w.y)
            if x then for _,s in ipairs({-1,1}) do line(x,y-22*scale,x+s*8*scale,y-14*scale,3,c,255) end end
        end
    end
    for i=#arrows,1,-1 do
        local a=arrows[i]
        local age=t-a.start
        if age>(a.arc and .34 or .18) then table.remove(arrows,i)
        elseif a.arc then
            local x,y=project(a.x,a.y,84)
            local u,v=project(a.a,a.b,68)
            if x and u then
                local px,py=x,y
                for j=1,7 do
                    local jitter=j==7 and 0 or math.sin(j*11+age*18)*8*scale
                    local nx,ny=x+(u-x)*j/7+jitter,y+(v-y)*j/7-jitter
                    line(px,py,nx,ny,5,a.enemy and red or blue,155,9)
                    line(px,py,nx,ny,1.6,{245,255,255},245,10)
                    px,py=nx,ny
                end
            end
        else
            local x,y=project(a.x,a.y,a.bolt and 85 or 113)
            local u,v=project(a.a,a.b,60)
            if x and u then
                local f=math.min(1,.32+age*5)
                line(x+(u-x)*(f-.32),y+(v-y)*(f-.32),x+(u-x)*f,y+(v-y)*f,3,a.bolt and blue or gold,245,8)
            end
        end
    end
    for i=used+1,previous do pool[i]:set_visible(false) end
end
return M
