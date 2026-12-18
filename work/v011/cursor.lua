-- 复用点击的身体/钳子投影。只画提示，不给角色下命令，不拦截鼠标。
local attackCursor={}
local function createCursor(player)
    local parent=y3.ui.get_ui(player,'CommandHUD')
    local function text(label,dx,dy,size,r,g,b,z)
        local n=parent:create_child('文本')
        n:set_visible(false)
        n:set_anchor(.5,.5)
        n:set_intercepts_operations(false)
        n:set_z_order(z)
        n:set_ui_size(124,54)
        n:set_text_alignment('中','中')
        n:set_text_color(r,g,b,255)
        n:set_font_size(size)
        n:set_text(label)
        attackCursor[#attackCursor+1]={n,dx,dy}
    end
    -- 使用原生字形叠出红色准星，阴影在明亮地面上也可读。
    for i=0,1 do
        local shadow=i==0
        local c=shadow and 1 or 0
        text('○',c,-c,shadow and 34 or 32,shadow and 53 or 255,shadow and 9 or 62,shadow and 7 or 40,54+i)
        text('十',c,-c,shadow and 24 or 22,shadow and 53 or 255,shadow and 9 or 101,shadow and 7 or 60,56+i)
        text('右键攻击',c,-26-c,18,shadow and 24 or 255,shadow and 12 or 219,shadow and 10 or 181,58+i)
    end
end
local cursorShown=false
function M.hover(player,point)
    local x,y,w,h
    if point then
        w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
        x,y=y3.game.world_pos_to_camera_pos(point)
        if not x or not y or h<=0 or w<=0 or x<0 or x>w or y<0 or y>h then point=nil end
    end
    if not point then
        if cursorShown then for _,c in ipairs(attackCursor) do c[1]:set_visible(false) end end
        cursorShown=false
        return
    end
    if #attackCursor==0 then createCursor(player) end
    local k=1080/h
    x,y=x*k,y*k
    x=x+(x>w*k-94 and -48 or 48)
    y=math.min(1080-20,math.max(44,y+10))
    for _,c in ipairs(attackCursor) do
        c[1]:set_pos(x+c[2],y+c[3])
        if not cursorShown then c[1]:set_visible(true) end
    end
    cursorShown=true
end
