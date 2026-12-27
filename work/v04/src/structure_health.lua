-- Project friendly bars into CommandHUD. Damage history belongs to the entity,
-- never to the reusable node at its current draw index.
local art=require('ui_v4').atlas
local layout=require 'battle_layout'
local rules=require('buildings').rules
local meme=require 'meme'
local pool,labels={},{}
local history=setmetatable({},{__mode='k'})
local M={}

function M.hide(used,count)
    for i=(count or 0)+1,#labels do labels[i]:set_visible(false) end
    for i=(used or 0)+1,#pool do pool[i]:set_visible(false) end
    if not used then history=setmetatable({},{__mode='k'}) end
end

function M.draw(player,parts,hero,time,step,enemies)
    if not player then M.hide();return end
    local width,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    if width<=0 or h<=0 then M.hide();return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    local scale=layout.scale(width,h)
    local used,placed,count=0,{},0
    local function sprite(key,x,y,w,height,z,f)
        if f and f<=0 then return end
        used=used+1
        local box=pool[used]
        if not box then
            box=root:create_child('空节点')
            pool[used]=box
            box:set_anchor(0,0)
            box:set_intercepts_operations(false)
            if GameAPI.set_layout_clipping_enable then GameAPI.set_layout_clipping_enable(player.handle,box.handle,true) end
            local n=box:create_child('图片')
            n:set_anchor(0,0)
            n:set_pos(0,0)
            n:set_ui_9_enable(false)
            n:set_intercepts_operations(false)
            n:set_visible(true)
            box.v4image=n
        end
        box:set_visible(true)
        box:set_z_order(z)
        box:set_pos(x*scale,y*scale)
        box:set_ui_size(w*scale*(f or 1),height*scale)
        local fraction=GameAPI.set_layout_clipping_enable and 1 or f or 1
        box.v4image:set_ui_size(w*scale*fraction,height*scale)
        box.v4image:set_image(art[key].id)
    end
    local function text(x,y,value)
        count=count+1
        local label=labels[count] or root:create_child('文本')
        labels[count]=label
        label:set_visible(true)
        label:set_intercepts_operations(false)
        label:set_anchor(.5,0)
        label:set_z_order(21)
        label:set_text_alignment('中','中')
        label:set_text_color(255,240,215,255)
        label:set_font_size(math.max(9,math.floor(12*scale)))
        label:set_ui_size(98*scale,16*scale)
        label:set_pos(x*scale,y*scale)
        label:set_text(value)
    end
    -- 建筑只依赖自身世界坐标。拥挤时只将次要文字放到底部，不移动血条。
    local function draw(w,p,offset,hp,maxHp,show)
        local x,y=y3.game.world_pos_to_camera_pos(p)
        if not x or not y or x<0 or x>width or y<=0 or y>=h then return end
        x,y=x*1080/h/scale-43,(y*1080/h+offset)/scale
        local crowded=0
        for _,prev in ipairs(placed) do
            if math.abs(x-prev.x)<92 and math.abs(y-prev.y)<28 then crowded=crowded+1 end
        end
        if w~=meme.hero and show then placed[#placed+1]={x=x,y=y} end
        if show and w~=meme.hero and (not w.enemy or meme.count(w)>0) then
            text(x+43,y+(crowded>0 and -21* crowded or 11),w.enemy and meme.role(w) or ('%g/%g'):format(hp,maxHp))
        end
        if show then
            local f=math.max(0,math.min(1,hp/maxHp))
            local prev=history[w]
            local tail=prev and math.max(f,prev.tail-math.max(0,time-prev.time)*.65) or f
            history[w]={tail=tail,time=time}
            sprite('hp_track',x,y,86,11,18)
            if tail>f then sprite('hp_damage_tail',x+2,y+2,82,7,19,tail) end
            sprite((w.enemy or f<.3) and 'hp_fill_red' or 'hp_fill_green',x+2,y+2,82,7,20,f)
            if f<.3 then sprite('hp_danger_corner',x+90,y-1,14,14,21) end
        end
        for i,slot in ipairs(meme.slots(w)) do
            if slot.item then
                local row=(i-1)//2
                sprite(meme.badges[slot.item],i%2==1 and x-23 or x+104,y-5+row*23,22,22,21)
            end
        end
        local job=w.job
        if job and job.action and job.ticks and job.duration>0 then
            local repair=job.action=='维修'
            local remaining=math.max(0,job.duration*step-(job.work or 0))
            text(x+85,y-23,('%.1fs'):format(remaining/(repair and meme.rate(true) or 1)))
            sprite(repair and 'icon_wrench_green' or 'icon_hammer_red',x+1,y-23,16,16,21)
            sprite('hp_track',x+18,y-20,50,9,18)
            sprite(repair and 'progress_repair_fill' or 'progress_dismantle_stripe',
                x+20,y-18,46,5,20,math.min(1,(job.work or 0)/(job.duration*step)))
        end
    end
    if hero then draw(meme.hero,hero:get_point(),106,hero:get_hp(),hero:get_attr('最大生命'),true) end
    for _,w in ipairs(parts) do
        local show=rules.showHealth or w.hp<w.maxHp
        if w.hp>0 and (show or meme.count(w)>0 or w.job) then
            local z=w.spec and w.spec.sizeCm and w.spec.sizeCm[3] or 124
            draw(w,y3.point.create(w.x,w.y,z),26,w.hp,w.maxHp,show)
        elseif w.hp==w.maxHp then
            history[w]={tail=1,time=time}
        end
    end
    for _,u in ipairs(enemies or {}) do
        local kind=require('tide').get(u)
        if kind and u:is_exist() and u:is_alive() then
            local p=u:get_point()
            draw(kind,y3.point.create(p:get_x(),p:get_y(),p:get_z()+kind.top),kind.boss and 54 or 27,u:get_hp(),u:get_attr('最大生命'),true)
        end
    end
    M.hide(used,count)
end
return M
