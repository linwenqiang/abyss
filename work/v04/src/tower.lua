local B=require 'buildings'
local spec=B.runtime.tower
local models=require 'tower_models'
local ring=require 'tower_ring'
local art=require 'tower_art'
local meme=require 'meme'
local T={}
local selected,preview,owner
local function live(u) return u and u:is_exist() and u:is_alive() end
local function part(w,key,model)
    local p=y3.point.create(w.x,w.y)
    local u=assert(y3.unit.create_unit(owner,520021,p,0))
    w[key]=u
    u:set_name_show_type('无')
    u:set_blood_bar_type('无')
    u:set_alert_range(0)
    u:set_collision_radius(0)
    for _,state in ipairs({'禁止普攻','无法被选中','无视动态碰撞'}) do u:add_state(state) end
    if key=='bow' then u:add_state('无敌');u:add_state('无法被攻击') end
    local function aligned()
        local q=u:get_point()
        return (q:get_x()-w.x)^2+(q:get_y()-w.y)^2<=1
    end
    if not aligned() then u:set_point(p,false) end
    assert(aligned(),'tower origin differs from footprint')
    u:replace_model(model)
    u:set_scale(models.scale)
    u:set_outlined_color(92,238,231)
    assert(tonumber(u:get_model())==model,'tower model mismatch')
    log.info(('[Tower] %s readback=%s scale=%.2f'):format(key,tostring(u:get_model()),models.scale))
end
function T.create(w,player)
    owner=player
    part(w,'mast',models.mast)
    part(w,'bow',models.bow)
    w.ready=0
end
function T.select(w)
    if selected==w then return end
    for _,key in ipairs({'mast','bow'}) do
        if selected and live(selected[key]) then selected[key]:set_outline_visible(false) end
        if w then w[key]:set_outline_visible(true) end
    end
    selected=w
    if not w and not preview then ring.clear() end
end
function T.selection() return selected end
function T.destroy(w)
    if selected==w then T.select(nil) end
    if w.mast and w.mast:is_exist() then w.mast:remove() end
    if w.bow and w.bow~=w.mast and w.bow:is_exist() then w.bow:remove() end
end
function T.preview(w,reason,player)
    preview=w
    if w then owner=player;w.reason=reason else ring.clear() end
end
function T.circle()
    if not B.rules.showRange then return end
    local w=preview or selected
    if w then return w,meme.radius(w,spec.radius),w.reason,preview~=nil end
end
function T.pick(parts,p)
    if p then for _,w in ipairs(parts) do
        if (w.x-p:get_x())^2+(w.y-p:get_y())^2<=B.pickRadius^2 then return w end
    end end
end
function T.nearest(w,units)
    local best,r=nil,meme.radius(w,spec.radius)^2
    for _,u in ipairs(units) do
        if live(u) then
            local p=u:get_point()
            local d=(w.x-p:get_x())^2+(w.y-p:get_y())^2
            if d<r or (d==r and not best) then best,r=u,d end
        end
    end
    return best
end
function T.tick(parts,units,time,fight,record)
    for i=#parts,1,-1 do
        local w=parts[i]
        if not (w.job and w.job.action=="拆除") and live(w.mast) and live(w.bow) and fight and time+.00001>=w.ready then
            local u=T.nearest(w,units)
            if u then
                local angle=w.bow:get_point():get_angle_with(u:get_point())
                w.bow:set_facing((angle+models.offset)%360,.06)
                w.lastShot,w.ready=time,time+meme.interval(w,spec.interval)
                if meme.has(w,'X') then meme.flash(w,'连射') end
                local hp=u:get_hp()
                local impact=u:get_point()
                ring.fire(owner,w,impact,time)
                if require('combat_debug').vulnerable(u) then
                    w.bow:damage{target=u,type='物理',damage=spec.damage,no_miss=true}
                end
                if meme.has(w,'C') and hp>(live(u) and u:get_hp() or 0) then
                    for _,v in ipairs(units) do
                        if v~=u and live(v) then
                            local p=v:get_point()
                            if (p:get_x()-impact:get_x())^2+(p:get_y()-impact:get_y())^2<=265^2 then
                                local before=v:get_hp()
                                w.bow:damage{target=v,type='物理',damage=spec.damage*.7,no_miss=true}
                                if record then record(w,v,time,before-(live(v) and v:get_hp() or 0)) end
                                meme.flash(w,'溅射')
                            end
                        end
                    end
                end
                if record then record(w,u,time,hp-(live(u) and u:get_hp() or 0)) end
                log.info(('[Tower] hit t=%.3f target=%d base=%d actual=%.1f'):format(time,u:get_id(),spec.damage,hp-(live(u) and u:get_hp() or 0)))
            end
        end
    end
    ring.draw(owner,time,T.circle())
    art.draw(owner,preview)
end
function T.reset()
    T.select(nil)
    preview=nil
    ring.reset()
    art.draw(owner,nil)
end
return T
