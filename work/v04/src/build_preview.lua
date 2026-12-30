-- Same crystal socket mesh as the building. Only preview materials carry colour.
local B=require 'buildings'
local P={}
local warm
function P.reset()
    if warm and warm:is_exist() then warm:remove() end
    warm=nil
end
-- Resolve the first mesh before the first placement. A hidden preview
-- carries no pathing; the order takes ownership and clears it on exit.
function P.prepare(player,spawn)
    if warm or not player or not spawn or not y3.scene_ui or not y3.sync.isSingleMode() then return end
    local d={player=player}
    P.draw(d,{mx=spawn:get_x(),my=spawn:get_y(),yaw=B.base.yaw,spec=B.base})
    if d.ghost then
        warm=d.ghost
        warm:add_state('隐藏')
    end
end
function P.clear(d)
    if d.ghost and d.ghost:is_exist() then d.ghost:remove() end
    d.ghost,d.mx,d.my,d.angle,d.skin=nil,nil,nil,nil,nil
end
function P.draw(d,w,reason)
    if not w or d.action or math.abs(w.mx)>B.limit or math.abs(w.my)>B.limit then P.clear(d);return end
    if not y3.sync.isSingleMode() then return end
    local u=d.ghost
    local ready=not u and warm and warm:is_exist()
    if ready then
        u,warm=warm,nil
        d.ghost,d.skin=u,134293114
    end
    if not u or not u:is_exist() then
        u=y3.unit.create_unit(d.player,520034,y3.point.create(w.mx,w.my),w.yaw)
        if not u then return end
        d.ghost=u
        d.skin,d.mx,d.my,d.angle=nil,nil,nil,nil
        u:set_name_show_type('无')
        u:set_blood_bar_type('无')
        u:set_alert_range(0)
        u:set_collision_radius(0)
        for _,s in ipairs{'禁止普攻','禁止移动','无敌','无法被选中','无法被攻击','无视静态碰撞','无视动态碰撞','AI无视','隐身'} do u:add_state(s) end
        u:set_scale(w.spec.scale)
        if u.set_transparent_when_invisible then
            u:set_transparent_when_invisible(true)
            u.handle:api_hide_head_bar(true)
            u.handle:api_set_unit_is_mini_map_show(false)
        end
    end
    local skin=reason and 134293115 or 134293114
    if d.skin~=skin then
        if d.skin then u:cancel_replace_model(d.skin) end
        u:replace_model(skin)
        u:set_outlined_color(reason and 255 or 40,reason and 42 or 255,reason and 24 or 112)
        u:set_outline_visible(true)
        d.skin=skin
    end
    if d.mx~=w.mx or d.my~=w.my then
        u:set_point(y3.point.create(w.mx,w.my),false)
        d.mx,d.my=w.mx,w.my
    end
    if d.angle~=w.yaw then u:set_facing(w.yaw,0);d.angle=w.yaw end
    if ready then u:remove_state('隐藏') end
end
return P
