-- 预览只读已经判定的 50 cm 格。虚影使用独立零碰撞原型，不进建筑、战斗或资源表。
local B=require 'buildings'
local sprite=require 'projected_sprite'
local white=require('ui_images').white
local P={}
local pool={}
local used=0
local green,red={39,255,112},{255,44,45}
local function hide()
    sprite.hide(pool,1,used)
    used=0
end
function P.clear(d)
    hide()
    if d.ghost and d.ghost:is_exist() then d.ghost:remove() end
    d.ghost,d.mx,d.my,d.angle=nil,nil,nil,nil
end
local function ghost(d,w)
    if not y3.sync.isSingleMode() then return end
    local u=d.ghost
    if not u or not u:is_exist() then
        u=y3.unit.create_unit(d.player,520034,y3.point.create(w.mx,w.my),w.yaw)
        if not u then return end
        d.ghost=u
        u:set_name_show_type('无')
        u:set_blood_bar_type('无')
        u:set_alert_range(0)
        u:set_collision_radius(0)
        for _,s in ipairs{'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','无视静态碰撞','无视动态碰撞','AI无视','隐身'} do u:add_state(s) end
        u:replace_model(w.spec.model)
        u:set_scale(w.spec.scale)
        if u.set_transparent_when_invisible then
            u:set_transparent_when_invisible(true)
            u.handle:api_hide_head_bar(true)
            u.handle:api_set_unit_is_mini_map_show(false)
        end
    end
    if d.mx~=w.mx or d.my~=w.my then
        u:set_point(y3.point.create(w.mx,w.my),false)
        d.mx,d.my=w.mx,w.my
    end
    if d.angle~=w.yaw then u:set_facing(w.yaw,0);d.angle=w.yaw end
end
local function tile(player,x,y,w,h,angle,color,alpha,z)
    used=used+1
    local n=pool[used]
    if not n then
        n=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
        n:set_anchor(.5,.5)
        n:set_image(white)
        n:set_ui_9_enable(false)
        n:set_intercepts_operations(false)
        pool[used]=n
    end
    sprite.draw(n,x,y,w,h,z,angle,color,alpha)
end
function P.draw(d,w)
    if not w or d.action or math.abs(w.mx)>B.limit or math.abs(w.my)>B.limit then P.clear(d);return end
    ghost(d,w)
    local previous=used
    used=0
    local scale=1080/math.max(1,y3.ui.get_window_height())
    local half=B.cell/2
    local function project(x,y)
        local a,b=y3.game.world_pos_to_camera_pos(y3.point.create(x,y))
        if a and b then return a*scale,b*scale end
    end
    for i,p in ipairs(w.cells) do
        local x,y=p:get_x(),p:get_y()
        local l,a=project(x-half,y)
        local r,b=project(x+half,y)
        local u,c=project(x,y-half)
        local v,e=project(x,y+half)
        if l and r and u and v then
            local dx,dy=r-l,b-a
            local width=math.max(1,math.sqrt(dx*dx+dy*dy))
            local height=math.abs(dx*(e-c)-dy*(v-u))/width
            local angle=-math.deg(math.atan(dy,dx))
            local color=w.blockedCells[i] and red or green
            -- 一条暗缝隔开每格，尺寸随相机投影而变，绝不写入世界缩放。
            tile(d.player,(l+r)/2,(a+b)/2,width,height,angle,{6,24,24},90,44)
            tile(d.player,(l+r)/2,(a+b)/2,math.max(1,width-1.6),math.max(1,height-1.6),angle,color,151,45)
        end
    end
    sprite.hide(pool,used+1,previous)
end
return P
