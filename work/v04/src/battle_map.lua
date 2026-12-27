-- 使用小地图内边框的逻辑坐标。原生地图的控件仍负责镜头交互。
local limit=require('buildings').limit
local white=require('ui_images').white
local M={}
function M.project(x,y)
    local function coord(v) return 112+math.max(-1,math.min(v/limit,1))*82 end
    return coord(x),coord(y)
end
function M.new(root)
    local pins={}
    return function(scale,e)
        local used=0
        local function pin(x,y,size,color,angle)
            used=used+1
            local n=pins[used]
            if not n then
                n=root:create_child('图片')
                n:set_anchor(.5,.5)
                n:set_image(white)
                n:set_intercepts_operations(false)
                n:set_z_order(60+used)
                pins[used]=n
            end
            n:set_visible(true)
            n:set_pos(x*scale,y*scale)
            n:set_ui_size(size*scale,size*scale)
            n:set_widget_relative_rotation(angle or 0)
            n:set_image_color(color[1],color[2],color[3],255)
        end
        if e and e.x and e.phase~='result' then
            local x,y=M.project(e.x,e.y)
            pin(x,y,10,{24,20,34},45)
            pin(x,y,8,e.color,45)
            pin(x,y,4,{24,20,34},45)
        end
        for i=used+1,#pins do pins[i]:set_visible(false) end
    end
end
return M
