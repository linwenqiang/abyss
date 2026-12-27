-- 小地图与战场共用对象坐标。营地所在的 ±1600 cm 占主体，余下边带保留全图。
local limit=require('buildings').limit
local white=require('ui_images').white
local tide=require 'tide'
local meme=require 'meme'
local M={}
local function axis(v)
    local d=math.min(limit,math.abs(v))
    local a=d<=1600 and d*.04 or 64+(d-1600)*18/(limit-1600)
    return 112+(v<0 and -a or a)
end
-- 9999 镜头的 +Y 在屏幕下方。地图、点击、方位和离屏指示使用同一方向。
function M.project(x,y) return axis(x),axis(-y) end
function M.unproject(x,y)
    local function coord(v)
        local d=math.min(82,math.abs(v-112))
        local delta=d<=64 and d*25 or 1600+(d-64)*(limit-1600)/18
        return v<112 and -delta or delta
    end
    return y3.point.create(coord(x),-coord(y))
end

local names={'东','东北','北','西北','西','西南','南','东南'}
local arrows={'→','↗','↑','↖','←','↙','↓','↘'}
function M.direction(x,y)
    local index=math.floor(math.atan(-y,x)*4/math.pi+.5)%8+1
    return names[index],arrows[index]
end
local function live(u) return u and u:is_exist() and u:is_alive() end
function M.scan(hero,parts,nodes,entries,enemies,event,ended)
    local view={points={}}
    if ended or not live(hero) then return view end
    local function add(kind,x,y)
        local p={kind=kind,x=x,y=y}
        view.points[#view.points+1]=p
        return p
    end
    local function point(kind,p) return add(kind,p:get_x(),p:get_y()) end
    for _,p in ipairs(entries) do point('gate',p) end
    for _,n in ipairs(nodes) do
        if n.left>0 then point(n.rich and 'ore' or 'wood',n.p) end
    end
    for _,w in ipairs(parts) do if w.hp>0 then add('base',w.x,w.y) end end
    local q=hero:get_point()
    local hx,hy=q:get_x(),q:get_y()
    local closest
    for _,u in ipairs(enemies) do
        if live(u) then
            local k=tide.get(u)
            local mark=point(k and k.boss and 'boss' or k and meme.count(k)>0 and 'elite' or 'enemy',u:get_point())
            local d=(mark.x-hx)^2+(mark.y-hy)^2
            if not closest or d<closest then closest,view.enemy=d,mark end
        end
    end
    view.hero=add('hero',hx,hy)
    if event and event.phase~='result' and event.x then
        view.event=add('event',event.x,event.y)
        view.event.color=event.color
        view.event.direction,view.event.arrow=M.direction(event.x-hx,event.y-hy)
    end
    local focus=view.enemy or view.points[1]
    if focus then view.direction,view.arrow=M.direction(focus.x-hx,focus.y-hy) end
    return view
end

local dark,cyan,gold,red={7,24,30},{85,232,245},{255,198,73},{255,57,68}
local styles={
    wood={5,{126,204,118},45},ore={8,gold,45},base={6,cyan},hero={8,{242,253,255},45},
    enemy={5,red},elite={7,red,45},boss={9,{255,46,74},45},gate={4,{249,128,61}},
}
function M.new(root)
    local pins={}
    return function(scale,view,width,height)
        local used=0
        local function pin(x,y,w,h,color,angle,alpha,z)
            used=used+1
            local n=pins[used]
            if not n then
                n=root:create_child('图片')
                n:set_anchor(.5,.5)
                n:set_image(white)
                n:set_ui_9_enable(false)
                n:set_intercepts_operations(false)
                pins[used]=n
            end
            n:set_visible(true)
            n:set_z_order(z or 58)
            n:set_pos(x*scale,y*scale)
            n:set_ui_size(w*scale,h*scale)
            n:set_widget_relative_rotation(angle or 0)
            n:set_image_color(color[1],color[2],color[3],255)
            if n.set_alpha then n:set_alpha(math.floor((alpha or 255)*100/255+.5)) end
        end
        if view and #view.points>0 then
            local grid={77,135,143}
            for i=-2,2 do
                pin(112+i*32,112,1,170,grid,0,50,56)
                pin(112,112+i*32,170,1,grid,0,50,56)
            end
            local x,y=M.project(-260,105)
            pin(x,y,24,24,{38,102,110},45,60,56)
            for _,p in ipairs(view.points) do
                local x,y=M.project(p.x,p.y)
                local style=styles[p.kind]
                if p.kind=='event' then
                    local span=7+math.sin(y3.game.current_game_run_time()*5)
                    for _,side in ipairs({-1,1}) do
                        pin(x+side*span,y,2,6,p.color,0,255,65)
                        pin(x,y+side*span,6,2,p.color,0,255,65)
                    end
                else
                    local size,color,angle=table.unpack(style)
                    local priority=p.kind=='hero' or p.kind=='boss' or p.kind=='elite'
                    local z=priority and 61 or 58
                    local edge=p.kind=='elite' and gold or p.kind=='boss' and {255,226,213} or p.kind=='hero' and cyan or dark
                    pin(x,y,size+2,size+2,edge,angle,255,z-1)
                    pin(x,y,size,size,color,angle,255,z)
                    if p.kind=='hero' then pin(x,y,4,4,{14,111,146},45,255,62)
                    elseif p.kind=='boss' then pin(x,y,3,3,dark,45,255,62)
                    elseif p.kind=='gate' then pin(x-3,y,4,1,color,0,235,59) end
                end
            end
            -- 离屏提示按镜头中心到实际投影的向量落在安全边界。小地图和底栏保留操作空间。
            local function edgeArrow(p,color,margin)
                if not p then return end
                local x,y=y3.game.world_pos_to_camera_pos(y3.point.create(p.x,p.y))
                if not x or not y then return end
                local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
                x,y=x/w*width,y/h*height
                if x>=0 and x<=width and y>=0 and y<=height then return end
                local dx,dy=x-width/2,y-height/2
                local factor=math.min((width/2-margin)/math.max(.01,math.abs(dx)),
                    (height/2-(dy>0 and 135 or 222)-margin)/math.max(.01,math.abs(dy)))
                x,y=width/2+dx*factor,height/2+dy*factor
                local angle=math.atan(dy,dx)
                for _,sign in ipairs({1,-1}) do
                    local a=angle+sign*.63
                    local u,v=x-9*math.cos(a),y-9*math.sin(a)
                    pin(u,v,20,7,dark,-math.deg(a),230,66)
                    pin(u,v,18,4,color,-math.deg(a),255,67)
                end
            end
            edgeArrow(view.enemy,red,26)
            edgeArrow(view.event,view.event and view.event.color,54)
        end
        for i=used+1,#pins do pins[i]:set_visible(false) end
    end
end
return M
