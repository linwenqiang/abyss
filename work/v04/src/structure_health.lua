-- 建筑的耐久由实例结算。原生单位只用于减伤，不能用其生命条。
local white=require('ui_images').white
local rules=require('buildings').rules
local pool={}
local M={}

local function create(player)
    local root=y3.ui.get_ui(player,'CommandHUD')
    local function node(kind,z)
        local n=root:create_child(kind)
        n:set_anchor(.5,.5)
        n:set_intercepts_operations(false)
        n:set_z_order(z)
        if kind=='图片' then n:set_image(white) end
        return n
    end
    local bg,fill,text=node('图片',18),node('图片',19),node('文本',20)
    bg:set_ui_size(88,31)
    bg:set_image_color(12,20,24,227)
    text:set_ui_size(88,23)
    text:set_text_alignment('中','中')
    text:set_font_size(17)
    text:set_text_color(255,250,231,255)
    local progress=node('图片',20)
    local timer=node('文本',21)
    timer:set_ui_size(110,22)
    timer:set_text_alignment('中','中')
    timer:set_font_size(16)
    timer:set_text_color(255,218,143,255)
    return {bg=bg,fill=fill,text=text,progress=progress,timer=timer}
end

function M.hide(used)
    for i=(used or 0)+1,#pool do
        local bar=pool[i]
        bar.timer:set_visible(false)
        bar.progress:set_visible(false)
        bar.bg:set_visible(false)
        bar.fill:set_visible(false)
        bar.text:set_visible(false)
    end
end

function M.draw(player,parts,selected)
    local used=0
    if not player or #parts==0 then M.hide(); return end
    local width,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    if h<=0 then M.hide(); return end
    for _,w in ipairs(parts) do
        if w.hp>0 and (w==selected or w.job or rules.showHealth or w.hp<w.maxHp) then
            local x,y=y3.game.world_pos_to_camera_pos(y3.point.create(w.x,w.y))
            if x and y and x>=0 and x<=width and y>0 and y<h then
                used=used+1
                local bar=pool[used] or create(player)
                pool[used]=bar
                x,y=x*1080/h,y*1080/h+(w.bow and 132 or 96)
                local j=1
                while j<used do
                    local other=pool[j]
                    if math.abs(x-other.x)<90 and math.abs(y-other.y)<56 then
                        y,j=other.y+56,1
                    else j=j+1 end
                end
                bar.x,bar.y=x,y
                bar.bg:set_pos(x,y)
                bar.text:set_pos(x,y+4)
                local ratio=w.hp/w.maxHp
                local length=math.max(1,82*ratio)
                bar.fill:set_ui_size(length,6)
                bar.fill:set_pos(x-41+length/2,y-10)
                if ratio<.30 then bar.fill:set_image_color(255,85,63,255)
                elseif ratio<=.5 then bar.fill:set_image_color(255,185,54,255)
                else bar.fill:set_image_color(83,221,145,255) end
                local job=w.job
                bar.timer:set_visible(job~=nil)
                bar.progress:set_visible(job~=nil)
                if job then
                    local total=math.max(.05,job.duration*.05)
                    local done=math.min(total,job.work or 0)
                    local len=math.max(1,82*done/total)
                    bar.progress:set_ui_size(len,3)
                    bar.progress:set_pos(x-41+len/2,y+17)
                    bar.progress:set_image_color(255,186,77,255)
                    bar.timer:set_pos(x,y+30)
                    bar.timer:set_text(('%s %.1fs'):format(job.action,(total-done)/(job.action=='维修' and require('meme').rate() or 1)))
                end
                bar.text:set_text(('%g/%g'):format(w.hp,w.maxHp))
                bar.bg:set_visible(true)
                bar.fill:set_visible(true)
                bar.text:set_visible(true)
            end
        end
    end
    M.hide(used)
end
return M
