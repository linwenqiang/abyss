-- Project world geometry each frame. Reuse non-interactive HUD elements.
local M={}
local white=require 'ui_images'.white
local sprite=require 'projected_sprite'
local pool,arrows={},{}
local projected,view,projectionIndex={},{},0
local used,unit,height,width,root,scale
local function canvas(player)
    local h=y3.ui.get_window_height()
    if h<=0 then return false end
    height,width,unit=h,y3.ui.get_window_width(),1080/h
    scale=math.max(.5,math.min(width/1672,height/941))
    root=root or y3.ui.get_ui(player,'CommandHUD')
    return true
end
local function sample(x,y,z)
    return y3.game.world_pos_to_camera_pos(y3.point.create(x,y,z))
end
-- 同一视角的地面标线复用上次投影。四个不共面的参照点任一变化则当帧全部重算。
local function prepareProjection()
    projectionIndex=0
    local a,b=sample(0,0,0)
    local c,d=sample(400,0,0)
    local e,f=sample(0,400,0)
    local g,h=sample(0,0,250)
    if not (a and c and e and g) or a~=view[1] or b~=view[2] or c~=view[3] or d~=view[4]
        or e~=view[5] or f~=view[6] or g~=view[7] or h~=view[8] or width~=view[9] or height~=view[10] then
        projected,view={},{a,b,c,d,e,f,g,h,width,height}
    end
end
local function project(x,y,z)
    projectionIndex=projectionIndex+1
    local v=projected[projectionIndex]
    if not v then v={};projected[projectionIndex]=v end
    if v.x~=x or v.y~=y or v.z~=z then
        v.x,v.y,v.z=x,y,z
        v.a,v.b=sample(x,y,z)
    end
    return v.a,v.b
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
    sprite.draw(n,(x+a)*unit/2,(y+b)*unit/2,
        (math.sqrt((x-a)^2+(y-b)^2)+.75)*unit,math.max(1,thick*scale)*unit,
        z or 4,-math.deg(math.atan(b-y,a-x)),c,alpha)
end
function M.clear()
    sprite.hide(pool,1,used or 0)
    used=0
    projected,view={},{}
end
local fields,event,gates,resources={},nil,nil,nil
function M.reset() M.clear();arrows={};fields={};event,gates,resources=nil,nil,nil end
function M.transients()
    return {bolts=#arrows,fields=#fields,event=event~=nil,visible=used or 0,pool=#pool}
end
function M.fire(player,w,p,t,progress)
    local dx,dy=p:get_x()-w.x,p:get_y()-w.y
    local d=math.max(1,math.sqrt(dx*dx+dy*dy))
    local forward=56/d
    arrows[#arrows+1]={x=w.x+dx*forward,y=w.y+dy*forward,a=p:get_x(),b=p:get_y(),start=t,progress=progress}
end
function M.zones(entries,nodes,ended)
    gates,resources=nil,nil
    if not ended then gates,resources=entries,nodes end
end
function M.event(e) event=e and e.phase~='result' and e or nil end
function M.field(x,y,r,hostile)
    fields[#fields+1]={x=x,y=y,r=r,hostile=hostile}
end
-- Midpoint of the two antenna tips, sampled from skill.anim at 30 Hz, in cm.
local jaw={
    {58,89,13},{62,97,11},{66,101,10},{71,100,10},{77,97,12},{82,92,17},
    {86,89,23},{90,85,26},{94,80,25},{100,71,19},{103,60,11},{102,51,3},
    {95,46,-3},{86,46,-3},{77,47,-1},{70,48,4},{65,49,6},{63,51,6},
    {62,56,4},{61,64,1},{58,74,-1},{56,83,1},{56,88,6},{58,90,12},
    {61,92,19},{65,96,24},{71,100,26},{78,102,23},{86,99,18},{94,90,12},
    {98,79,8},{98,70,7},{96,63,10},{93,58,13},{91,52,14},{89,46,12},
    {87,41,7},{83,41,1},{77,45,-5},{69,53,-6},{61,60,-4},{55,65,2},
    {52,69,8},{52,73,12},{55,80,14},{58,89,13},
}
local function jawPoint(a,t)
    local phase=((t-a.cast)*30)%45
    local i=math.floor(phase)
    local b,c=jaw[i+1],jaw[i+2]
    local function sample(j) return b[j]+(c[j]-b[j])*(phase-i) end
    local dx,dy=a.a-a.x,a.b-a.y
    local d=math.max(1,math.sqrt(dx*dx+dy*dy))
    local f,r=math.min(d-8,sample(1)+4),sample(3)
    return project(a.x+(dx*f-dy*r)/d,a.y+(dy*f+dx*r)/d,sample(2))
end
function M.arc(p,q,t,enemy,cast)
    arrows[#arrows+1]={x=p:get_x(),y=p:get_y(),a=q:get_x(),b=q:get_y(),start=t,arc=true,enemy=enemy,cast=cast}
end
local blue,red,dark,gold={92,238,231},{255,97,89},{3,14,22},{255,214,106}
function M.draw(player,t,w,r,reason,preview)
    local bosses=require('tide').bosses
    if not gates and not event and #fields==0 and #bosses==0 and not w and #arrows==0 and (used or 0)==0 then return end
    if not canvas(player) then fields={};return end
    prepareProjection()
    local previous=used or 0
    used=0
    if gates then
        local function segment(x,y,u,v,color,thick,alpha)
            local a,b=project(x,y,4)
            local p,q=project(u,v,4)
            line(a,b,p,q,thick,color,alpha,2)
        end
        -- 低层、非交互的投影，不写地形、遮挡或碰撞数据。
        local campX,campY=-260,105
        for i=0,15 do
            local a,b=math.pi*(i-.25)/8,math.pi*(i+.25)/8
            segment(campX+435*math.cos(a),campY+435*math.sin(a),
                campX+435*math.cos(b),campY+435*math.sin(b),blue,i%4==0 and 3 or 1.5,i%4==0 and 150 or 92)
        end
        for _,n in ipairs(resources) do
            local x,y=n.p:get_x(),n.p:get_y()
            if not n.rich and n.left>0 and (x-campX)^2+(y-campY)^2>740^2 then
                for _,sign in ipairs({1,-1}) do
                    segment(x+sign*75,y+28,x+sign*45,y+60,gold,2,165)
                    segment(x+sign*45,y+60,x+sign*19,y+60,gold,2,165)
                end
            end
        end
        for _,p in ipairs(gates) do
            local x,y=p:get_x(),p:get_y()
            -- 入口右后方留出怪物出场和血条的空间。
            for _,s in ipairs({-1,1}) do
                segment(x+182,y+s*47,x+138,y,dark,6,135)
                segment(x+182,y+s*47,x+138,y,red,3,200+45*math.sin(t*3))
            end
        end
    end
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
                for _,side in ipairs({-1,1}) do
                    local edge=e.x+side*e.hx
                    local y0=e.y+e.hy*i/5
                    local x,y=project(edge,y0,6)
                    local a,b=project(edge-side*85,y0+side*56,6)
                    line(x,y,a,b,3,e.color,132,3)
                end
            end
        end
    end
    local dense=#fields>=5
    local segments=dense and 24 or 32
    for _,f in ipairs(fields) do
        local function edge(i)
            local theta=i*2*math.pi/segments+(dense and 0 or t*.22)
            return project(f.x+f.r*math.cos(theta),f.y+f.r*math.sin(theta),6)
        end
        for i=1,segments do
            local x,y=edge(i)
            local a,b=edge(i+.78)
            if f.hostile=='blast' or f.hostile=='fuse' then
                local outer=f.hostile=='blast'
                local crest=math.max(0,math.cos(i*math.pi*4/segments-t*8))^8
                line(x,y,a,b,(outer and 9 or 6)+crest*5,{95,29,137},188,14)
                line(x,y,a,b,outer and 3.8 or 2.2,crest>.66 and {227,255,255} or outer and {190,109,255} or {81,254,243},255,15)
            else
                local color=f.hostile=='warm' and {255,185,65} or f.hostile=='heal' and {93,255,149} or f.hostile and {195,111,255} or blue
                if not dense then line(x,y,a,b,4,color,35,3) end
                line(x,y,a,b,1.4,color,165,4)
            end
        end
    end
    fields={}
    if w and r then
        local c,alpha=reason and red or blue,reason and 224 or 204
        local function point(i,n,radius)
            local a=i*2*math.pi/n
            return project(w.x+radius*math.cos(a),w.y+radius*math.sin(a))
        end
        for i=0,71 do
            local x,y=point(i,72,r)
            local a,b=point(i+((preview or reason) and .6 or 1),72,r)
            if preview then
                line(x,y,a,b,1.4,c,116)
            else
                line(x,y,a,b,4,dark,158,3)
                line(x,y,a,b,2,c,alpha)
            end
            if not preview and reason and i%12==0 and x then
                for _,s in ipairs({-1,1}) do line(x-5,y-5*s,x+5,y+5*s,2,c,alpha) end
            end
        end
        if not preview and not reason then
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
        if age>(a.cast and .15 or a.arc and .34 or .044) then table.remove(arrows,i)
        elseif a.arc then
            local x,y
            if a.cast then x,y=jawPoint(a,t) else x,y=project(a.x,a.y,84) end
            local u,v=project(a.a,a.b,68)
            if x and u then
                local px,py=x,y
                for j=1,7 do
                    local jitter=j==7 and 0 or math.sin(j*11+age*18)*(a.enemy and 2.5 or 8)*scale
                    local nx,ny=x+(u-x)*j/7+jitter,y+(v-y)*j/7-jitter
                    line(px,py,nx,ny,5,a.enemy and {175,92,249} or blue,155,9)
                    line(px,py,nx,ny,1.6,{245,255,255},245,10)
                    px,py=nx,ny
                end
            end
        else
            local x,y=project(a.x,a.y,113)
            local u,v=project(a.a,a.b,60)
            if x and u then
                local f=a.progress
                line(x+(u-x)*(f-.32),y+(v-y)*(f-.32),x+(u-x)*f,y+(v-y)*f,3,gold,245,8)
            end
            -- Only a confirmed impact may persist. The next tick must revalidate a windup.
            if a.progress<1 then table.remove(arrows,i) end
        end
    end
    sprite.hide(pool,used+1,previous)
end
return M
