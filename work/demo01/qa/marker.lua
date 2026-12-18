-- 草地上的浅色粒子在部分画质下难辨，叠加四枚向中心收拢的亮色指针。
-- 固定 9999 镜头。先用镜头参数估算落点，原生投影可用时随镜头平滑移动。
local arrows
local function pulse(player,point,cx,cy,t)
    if not player or not y3.ui or not y3.ui.get_ui then return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    if not arrows then
        local list={}
        for i,glyph in ipairs({'▼','▲','▶','◀','◆'}) do
            for layer=1,2 do
                local n=root:create_child('文本')
                n:set_visible(false)
                n:set_anchor(.5,.5)
                n:set_intercepts_operations(false)
                n:set_z_order(60+layer)
                n:set_ui_size(64,64)
                n:set_text_alignment('中','中')
                n:set_font_size((i==5 and 18 or 27)+(layer==1 and 6 or 0))
                if layer==1 then n:set_text_color(9,64,46,255)
                else n:set_text_color(176,255,212,255) end
                n:set_text(glyph)
                list[#list+1]=n
            end
        end
        arrows=list
    end
    local dx,dy=point:get_x()-(cx or 0),point:get_y()-(cy or 0)
    local ratio=1712.7/(2050-.5592*dy)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local width=1080*ww/wh
    local x,y=width*.5+ratio*dx,540-.829*dy*ratio
    local ok,u,v=pcall(y3.game.world_pos_to_camera_pos,point)
    if ok and u and v then
        u,v=u*1080/wh,v*1080/wh
        if math.abs(u-x)<90 and math.abs(v-y)<90 then x,y=u,v end
    end
    local r=9+51*(1-t)^1.25
    for i,offset in ipairs({{0,r*.76},{0,-r*.76},{-r,0},{r,0},{0,0}}) do
        for layer=1,2 do
            local n=arrows[2*i-2+layer]
            n:set_pos(x+offset[1],y+offset[2])
            n:set_visible(true)
        end
    end
end
