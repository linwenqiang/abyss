-- 单个本地投影层。优先显示落点，结束预览后恢复选中目标。
local M={}
local dots={}
local colors={good={84,241,151},bad={255,79,70},selected={105,218,255},enemy={255,160,89}}
local previous

local function hide(i)
    local d=dots[i]
    if d.visible then d.node:set_visible(false); d.visible=false end
end

function M.clear(tint)
    if tint and (not previous or previous.tint~=tint) then return end
    previous=nil
    for i=1,#dots do hide(i) end
end

local function make(player,i)
    local n=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
    n:set_intercepts_operations(false)
    n:set_anchor(.5,.5)
    n:set_ui_size(28,28)
    n:set_z_order(20)
    n:set_text_alignment('中','中')
    n:set_font_size(i%4==1 and 13 or 10)
    n:set_text('●')
    dots[i]={node=n,visible=true}
    return dots[i]
end

function M.show(player,w,tint)
    local radius=w and w.spec.radius
    if not radius or radius<=0 then M.clear();return end
    local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
    if width<=0 or height<=0 then M.clear();return end
    local count=math.min(64,math.max(24,math.ceil(radius/60)*4))
    local changed=not previous or previous.x~=w.x or previous.y~=w.y or previous.radius~=radius
    local same=not changed and previous.tint==tint and previous.width==width and previous.height==height
    local color=colors[tint]
    -- 先投影四个正方向。镜头和格心静止时，跳过剩余采样和所有 UI 写入。
    for pass=1,2 do
        for i=1,count do
            if (pass==1)==((i-1)%(count//4)==0) then
                local d=dots[i] or make(player,i)
                if changed then
                    local angle=(i-1)*2*math.pi/count
                    d.point=y3.point.create(w.x+radius*math.cos(angle),w.y+radius*math.sin(angle))
                end
                local x,y=y3.game.world_pos_to_camera_pos(d.point)
                if d.x~=x or d.y~=y then same=false end
                d.x,d.y=x,y
                if not x or not y or x<0 or y<0 or x>width or y>height then
                    hide(i)
                else
                    if d.tint~=tint then
                        d.node:set_text_color(color[1],color[2],color[3],210)
                        d.tint=tint
                    end
                    local px,py=x*1080/height,y*1080/height
                    if d.px~=px or d.py~=py then d.node:set_pos(px,py);d.px,d.py=px,py end
                    if not d.visible then d.node:set_visible(true);d.visible=true end
                end
            end
        end
        if same then return end
    end
    for i=count+1,#dots do hide(i) end
    previous={x=w.x,y=w.y,radius=radius,tint=tint,width=width,height=height}
end
return M
