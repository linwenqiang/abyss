-- Read-only projections. Show real footprints, separation radius and the
-- current steering segment. Never write terrain or issue unit orders.
local M={}
local pool={}
local cfg=require 'sandbox'
local wall=require 'wall'
local count=0
local function hideRest()
    for j=count+1,#pool do
        local n=pool[j]
        if n.visible then n.ui:set_visible(false);n.visible=false end
    end
end
function M.clear()
    count=0;hideRest()
end
function M.draw(player,hero,focus,stats,building,destination)
    if not cfg.guides and not cfg.route then
        if count>0 then M.clear() end
        return
    end
    local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
    if not width or not height or height<=0 then M.clear();return end
    count=0
    local function dot(x,y,tint)
        local px,py=y3.game.world_pos_to_camera_pos(y3.point.create(x,y))
        if not px or not py or px<0 or py<0 or px>width or py>height then return end
        count=count+1
        local n=pool[count]
        if not n then
            local ui=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
            ui:set_anchor(.5,.5);ui:set_intercepts_operations(false);ui:set_z_order(19)
            ui:set_ui_size(18,18);ui:set_font_size(12);ui:set_text_alignment('中','中')
            ui:set_text('●')
            n={ui=ui};pool[count]=n
        end
        if tint~=n.tint then
            n.ui:set_text_color(tint=='path' and 250 or 117,220,tint=='path' and 91 or 255,220);n.tint=tint
        end
        if n.px~=px or n.py~=py or n.h~=height then
            n.ui:set_pos(px*1080/height,py*1080/height);n.px,n.py,n.h=px,py,height
        end
        if not n.visible then n.ui:set_visible(true);n.visible=true end
    end
    if cfg.guides then
        if focus and stats[focus] and focus:is_exist() and focus:is_alive() then
            local p=focus:get_point()
            local r=stats[focus].values.body
            for i=1,16 do
                local a=math.pi*i/8
                dot(p:get_x()+r*math.cos(a),p:get_y()+r*math.sin(a),'body')
            end
        elseif building and building.hx and wall.details(building).valid then
            local x,y,hx,hy=building.x,building.y,building.hx,building.hy
            for i=0,7 do
                local k=i*.25-1
                dot(x+k*hx,y+hy,'box');dot(x-k*hx,y-hy,'box')
                dot(x+hx,y-k*hy,'box');dot(x-hx,y+k*hy,'box')
            end
        end
    end
    if cfg.route then
        local dest=wall.nextWaypoint(hero) or destination
        if dest then
            local p=hero:get_point()
            local x,y=p:get_x(),p:get_y()
            local dx,dy=dest:get_x()-x,dest:get_y()-y
            local steps=math.min(24,math.ceil(math.sqrt(dx*dx+dy*dy)/60))
            for i=1,steps do dot(x+i*dx/steps,y+i*dy/steps,'path') end
        end
    end
    hideRest()
end
return M
