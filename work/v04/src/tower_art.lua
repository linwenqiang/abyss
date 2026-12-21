local coords=require 'art31'
local images=require 'ui_images'
local A={}
local nodes={}
local caption={}
local function label(player,w,x,y,l,s,u,z)
    -- #31 动态字中心 (936,603)，左边留给标签中自带的勾/叉。
    local tx=x+(936-l[1]-l[3]/2)*s
    local ty=y+(l[2]+l[4]/2-603)*s
    for i,offset in ipairs({{-1,0},{1,0},{0,-1},{0,1},{0,0}}) do
        local n=caption[i]
        if not n then
            n=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_text_alignment('中','中')
            if i==5 then n:set_text_color(255,242,207,255)
            else n:set_text_color(2,12,23,255) end
            caption[i]=n
        end
        n:set_z_order(z+i)
        n:set_ui_size(104*s*u,l[4]*s*u)
        n:set_pos((tx+offset[1])*u,(ty+offset[2])*u)
        n:set_font_size(math.floor(15*s*u+.5))
        n:set_text(w.reason or (w.spec.name..' '..require('buildings').cost(w.kind)..' 木'))
        n:set_visible(true)
    end
end
local function project(x,y)
    return y3.game.world_pos_to_camera_pos(y3.point.create(x,y))
end
local index=0
local function paint(player,w,states)
    local x,y=project(w.x,w.y)
    if not x or not y then return end
    local left=project(w.x-100,w.y)
    local right=project(w.x+100,w.y)
    local h=y3.ui.get_window_height()
    if not left or not right or h<=0 then return end
    local u=1080/h
    local s=math.abs(right-left)/200*600/325
    if s<.01 then s=h/941 end
    local base=coords[13]
    local cx,cy=base[1]+base[3]/2,base[2]+base[4]/2
    for _,id in ipairs(states) do
        index=index+1
        local n=nodes[index]
        if not n then
            n=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            nodes[index]=n
        end
        local l=coords[id+1]
        local dx,dy=(l[1]+l[3]/2-cx)*s,(cy-l[2]-l[4]/2)*s
        local isLabel=id==14 or id==15
        local size=s
        if isLabel then
            size=math.min(y3.ui.get_window_width()/1672,h/941)
            local bottom=y+dy-l[4]*size/2
            if bottom<156*size then dy=(cy-coords[11][2])*s+24*size end
            label(player,w,x+dx,y+dy,l,size,u,8+index)
        end
        n:set_image(images['tower'..id])
        n:set_ui_size(l[3]*size*u,l[4]*size*u)
        n:set_pos((x+dx)*u,(y+dy)*u)
        n:set_z_order(8+index)
        n:set_visible(true)
    end
end
function A.draw(player,preview)
    index=0
    for _,n in ipairs(caption) do n:set_visible(false) end
    if preview then paint(player,preview,preview.reason and {13,9,11,15} or {12,8,10,14}) end
    for i=index+1,#nodes do nodes[i]:set_visible(false) end
end
return A
