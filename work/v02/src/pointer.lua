-- Demo02 · 211071 巨蝎的右键拾取与落点反馈。
local M = {}

-- 鼠标点落在地面，钳子却离地。单人镜头下以钳高平面的两个基向量
-- 反推点击在该平面的位置。多人时避免把本地镜头数据用于同步命令。
local function on_claw_plane(origin, point, scale)
    if not y3.sync.isSingleMode() then return end
    local project = y3.game.world_pos_to_camera_pos
    local x, y, z = origin:get_x(), origin:get_y(), origin:get_z()
    local h, step = z + 72 * scale, 100 * scale
    local ox, oy = project(y3.point.create(x, y, h))
    local ax, ay = project(y3.point.create(x + step, y, h))
    local bx, by = project(y3.point.create(x, y + step, h))
    local px, py = project(y3.point.create(point:get_x(), point:get_y(), z))
    ax, ay, bx, by = ax - ox, ay - oy, bx - ox, by - oy
    px, py = px - ox, py - oy
    local det = ax * by - ay * bx
    if math.abs(det) < 0.001 then return end
    local dx = step * (px * by - py * bx) / det
    local dy = step * (py * ax - px * ay) / det
    -- 有效投影虽远也必须据此判空，不能回退到较近的地面坐标。
    return y3.point.create(x + dx, y + dy, z)
end

-- Share each hit ellipse with the F8 diagnostic overlay.
local zones={{0,0,115,96},{122,119,78,61},{180,83,51,41},{225,117,54,48},{58,133,59,52},{76,76,43,46}}
local function shape(origin, point, facing, scale)
    local dx,dy=point:get_x()-origin:get_x(),point:get_y()-origin:get_y()
    local angle=math.rad(facing)
    local front=(dx*math.cos(angle)+dy*math.sin(angle))/scale
    local side=math.abs(dy*math.cos(angle)-dx*math.sin(angle))/scale
    for i,z in ipairs(zones) do
        if ((front-z[1])/z[3])^2+((side-z[2])/z[4])^2<=1 then
            return i==1 and 'body' or 'claw'
        end
    end
end
function M.outline(target,scale,mark)
    local origin=target:get_point()
    local yaw=math.rad(target:get_facing())
    local c,s=math.cos(yaw),math.sin(yaw)
    local i=10
    local function ellipse(zone,sign,h)
        for k=0,9 do
            local a=k*math.pi/5
            local x=(zone[1]+zone[3]*math.cos(a))*scale
            local y=(zone[2]+zone[4]*math.sin(a))*sign*scale
            local q=y3.point.create(origin:get_x()+x*c-y*s,origin:get_y()+x*s+y*c,origin:get_z()+h)
            i=i+1
            mark(i,q,'·',16,255,177,93)
        end
    end
    ellipse({0,0,89,89},1,0)
    local h=y3.sync.isSingleMode() and 72*scale or 0
    for _,z in ipairs(zones) do
        ellipse(z,1,h)
        if z[2]~=0 then ellipse(z,-1,h) end
    end
end

-- 普通“鼠标-按下”给 point，“鼠标-按下单位”只给 unit，可传到第五参。
function M.hit(unit, point, player, scale, picked)
    if not unit or not unit:is_exist() or not unit:is_alive() then return false, 'invalid' end
    if picked then return picked:get_id() == unit:get_id(), 'native' end
    if not point then return false, 'no-point' end
    local origin, facing = unit:get_point(), unit:get_facing()
    scale = scale or unit:get_scale()
    if not scale or scale <= 0 then scale = 1 end
    local dx, dy = point:get_x() - origin:get_x(), point:get_y() - origin:get_y()
    local r2 = (dx*dx + dy*dy) / (scale*scale)
    if r2 > 365^2 then return false, 'ground' end
    if r2 <= 89^2 then return true, 'body' end
    local ok, projected = pcall(on_claw_plane, origin, point, scale)
    if ok and projected then
        local part = shape(origin, projected, facing, scale)
        if part then return true, 'projected-' .. part end
    else
        local part = shape(origin, point, facing, scale)
        if part then return true, part end
    end
    return false, 'ground'
end

-- 移动落点：屏幕投影仅负责绘制，逻辑目标始终是已校正的可达点。
-- 单一节点池。取消、重开或快速连点都让旧计时器失效。
local nodes,active={},nil
local function hide()
    for _,n in ipairs(nodes) do n:set_visible(false) end
end
function M.clear()
    local m=active
    active=nil
    if m and m.timer then m.timer:remove() end
    hide()
end
local function prepare(player)
    if #nodes>0 then return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    for i,glyph in ipairs({'◆','○','○','━','━','┃','┃'}) do
        for layer=1,2 do
            local n=root:create_child('文本')
            n:set_visible(false)
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_z_order(37+layer)
            n:set_ui_size(130,130)
            n:set_text_alignment('中','中')
            n:set_text(glyph)
            local ring=i==2 or i==3
            n:set_font_size((ring and 90 or i==1 and 13 or 10)+(layer==1 and 3 or 0))
            nodes[#nodes+1]=n
        end
    end
end
local function render(m,t)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local ok,u,v=pcall(y3.game.world_pos_to_camera_pos,m.point)
    if not ok or not u or not v or wh<=0 or u<0 or u>ww or v<0 or v>wh then hide();return end
    local k=1080/wh
    local x,y=u*k,v*k
    local function glyph(i,dx,dy,sx,sy,alpha)
        for j=1,2 do
            local n=nodes[2*i-2+j]
            local a=math.floor(math.max(0,math.min(1,alpha))*255+.5)
            if j==1 then n:set_text_color(4,39,28,math.floor(a*.75))
            elseif i==1 then n:set_text_color(229,255,201,a)
            else n:set_text_color(110,249,175,a) end
            n:set_pos(x+dx,y+dy)
            n:set_widget_relative_scale(sx,sy)
            n:set_visible(a>0)
        end
    end
    local fade=math.min(1,(1-t)*2)
    local wave=1-(1-t)^3
    local r=12+25*(1-wave)
    local s=.17+.76*wave
    glyph(1,0,0,1,1,fade)
    glyph(2,0,0,s,s*.66,(1-t)^2)
    glyph(3,0,0,r/47,r/71,fade*.88)
    glyph(4,-r-5,0,.85,.9,fade)
    glyph(5, r+5,0,.85,.9,fade)
    glyph(6,0,-r*.66-4,.9,.68,fade)
    glyph(7,0, r*.66+4,.9,.68,fade)
end
function M.mark(point,player)
    M.clear()
    if not point or not player then return end
    local m={point=point}
    active=m
    local ok,err=pcall(function()
        prepare(player)
        render(m,0)
        m.timer=y3.timer.count_loop(.033,14,function(_,step)
            if active~=m then return end
            if step==14 then m.timer=nil;M.clear();return end
            render(m,step/14)
        end,'Abyss marker')
    end)
    if not ok then M.clear();return nil,tostring(err) end
    return m,'ring'
end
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

return M
