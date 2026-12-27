-- 小地图与投影线段都使用纯色非交互图片。仅在属性改变时调用 Y3 控件接口。
local M={}
function M.draw(node,x,y,w,h,z,angle,color,alpha)
    local s=node.abyssSprite
    if not s then s={};node.abyssSprite=s end
    if s.z~=z then node:set_z_order(z);s.z=z end
    if s.x~=x or s.y~=y then node:set_pos(x,y);s.x,s.y=x,y end
    if s.w~=w or s.h~=h then node:set_ui_size(w,h);s.w,s.h=w,h end
    if s.turn~=angle then node:set_widget_relative_rotation(angle);s.turn=angle end
    if s.r~=color[1] or s.g~=color[2] or s.b~=color[3] then
        s.r,s.g,s.b,s.alpha=color[1],color[2],color[3],nil
        node:set_image_color(s.r,s.g,s.b,255)
    end
    local percent=math.floor(alpha*100/255+.5)
    if node.set_alpha and s.alpha~=percent then node:set_alpha(percent);s.alpha=percent end
    if not s.shown then node:set_visible(true);s.shown=true end
end
function M.hide(pool,first,last)
    for i=first,last do
        local n=pool[i]
        n:set_visible(false)
        n.abyssSprite.shown=false
    end
end
return M
