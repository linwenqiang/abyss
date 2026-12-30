-- Scene cards follow engine anchors. Damage history belongs to the entity,
-- never to the reusable node at its current draw index.
local art=require('ui_v4').atlas
local layout=require 'battle_layout'
local rules=require('buildings').rules
local meme=require 'meme'
local pool,labels={},{}
local drawn,shown=0,0
local history=setmetatable({},{__mode='k'})
local offsets=setmetatable({},{__mode='k'})
local tags=require 'world_tags'
local cards={}
local M={}

function M.hide(used,count)
    if not used then
        for key,c in pairs(cards) do tags.close(c);cards[key]=nil end
    end
    for i=(count or 0)+1,shown do labels[i]:set_visible(false) end
    for i=(used or 0)+1,drawn do pool[i]:set_visible(false) end
    drawn,shown=used or 0,count or 0
    if not used then M.layout=nil;offsets=setmetatable({},{__mode='k'});history=setmetatable({},{__mode='k'}) end
end

-- 飘字与血条、进度、徽章共用同一帧的排布，输出 1080 基准像素偏移。
function M.float(p,dy,dx,w,h,key)
    if not M.layout then return end
    local x,y=y3.game.world_pos_to_camera_pos(p)
    local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
    if not x or not y or x<0 or x>width or y<0 or y>height or height<=0 then return end
    x,y=x*1080/height,y*1080/height
    local cx,cy=M.label(x+dx,y+dy,w,h,nil,key)
    if cx then return cx-x,cy-y end
end

-- 资源标签已经有屏幕投影，沿用同一排布，不再读一次引擎坐标。
function M.label(x,y,w,h,maxOffset,key)
    local slots=M.layout
    if not slots then return end
    local s=slots.scale
    local l,b=slots.place((x-w/2)/s,(y-h/2)/s,w/s,h/s,maxOffset and maxOffset/s,key)
    if l then return l*s+w/2,b*s+h/2 end
end

function M.draw(player,parts,hero,time,step,enemies)
    if not player then M.hide();return end
    local width,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    if width<=0 or h<=0 then M.hide();return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    local pool,labels,drawn,shown=pool,labels,drawn,shown
    for _,c in pairs(cards) do c.seen,c.draw=false,false end
    local scale=layout.scale(width,h)
    local used,count=0,0
    local span,high=width*1080/h/scale,1080/scale
    local placed=require('tag_layout').new(span,high,offsets)
    placed.scale=scale
    M.layout=placed
    placed.reserve(0,0,span,160)
    placed.reserve(0,160,211,enemies and #enemies>12 and 80 or 54)
    placed.reserve(span-303,160,303,145)
    placed.reserve(0,high-163,136,163)
    placed.reserve(136,high-76,380,76)
    placed.reserve(span/2-277,high-218,554,218)
    local px,py,pw,ph=require('camera_panel').bounds()
    if px then placed.reserve(px,py,pw,ph) end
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
        if used>drawn then box:set_visible(true) end
        if box.v4z~=z then box:set_z_order(z);box.v4z=z end
        x,y,w,height=x*scale,y*scale,w*scale,height*scale
        if not box.v4x or math.abs(box.v4x-x)>.25 or math.abs(box.v4y-y)>.25 then box:set_pos(x,y);box.v4x,box.v4y=x,y end
        local clip=w*(f or 1)
        if box.v4width~=clip or box.v4height~=height then
            box:set_ui_size(clip,height)
            box.v4width=clip
        end
        local image=GameAPI.set_layout_clipping_enable and w or clip
        if box.v4imageWidth~=image or box.v4height~=height then
            box.v4image:set_ui_size(image,height)
            box.v4imageWidth,box.v4height=image,height
        end
        if box.v4key~=key then box.v4image:set_image(art[key].id);box.v4key=key end
    end
    local function text(x,y,value)
        count=count+1
        local label=labels[count]
        if not label then
            label=root:create_child('文本')
            labels[count]=label
            label:set_intercepts_operations(false)
            label:set_anchor(.5,0)
            label:set_z_order(21)
            label:set_text_alignment('中','中')
            label:set_text_color(255,240,215,255)
        end
        if count>shown then label:set_visible(true) end
        if label.v4scale~=scale then
            label:set_font_size(math.max(9,math.floor(12*scale)))
            label:set_ui_size(98*scale,16*scale)
            label.v4scale=scale
        end
        if label.left~=x or label.bottom~=y or label.lastScale~=scale then
            label:set_pos(x*scale,y*scale)
            label.left,label.bottom,label.lastScale=x,y,scale
        end
        if label.v4text~=value then label:set_text(value);label.v4text=value end
    end
    local dense=enemies and #enemies>12
    local function draw(w,p,offset,hp,maxHp,show,unit,ground)
        local existing=cards[w]
        if existing then existing.seen=true end
        local x,y=y3.game.world_pos_to_camera_pos(p)
        if not x or not y or x<0 or x>width or y<=0 or y>=h then return end
        if unit then
            hp,maxHp=unit:get_hp(),unit:get_attr('最大生命')
        end
        local short=dense and w.enemy and not w.boss
        local bar=short and 60 or 86
        x,y=x*1080/h/scale-bar/2,(y*1080/h+offset)/scale
        -- 世界悬浮卡与采集飘字还要给开拓者本体留出空间。
        local heroX,heroY=x+bar/2,y-offset/scale
        local n=meme.count(w)
        local label=show and w~=meme.hero and (not w.enemy or w.core or n>0 and not short)
        local badge=w.badgeOffset or -5
        local left,right=label and -6 or 0,label and 92 or bar
        local low,high=-1,label and 28 or 13
        if hp<maxHp*.3 then right=bar+18 end
        for i,s in ipairs(meme.slots(w)) do
            if s.item then
                if i%2==1 then left=-25 else right=bar+42 end
                high=math.max(high,badge+((i-1)//2)*23+22)
                low=math.min(low,badge)
            end
        end
        if w.job then low,right=-24,math.max(right,134) end
        -- 建筑先占稳定位置，贴身开拓者、首领、精英和普通怪依次就近避让。
        local l,b=placed.place(x+left,y+low,right-left,high-low,nil,w)
        if not l then return end
        x,y=l-left,b-low
        if w==meme.hero then placed.reserve(heroX-41,heroY-23,82,23+offset/scale) end
        local card
        if y3.scene_ui then
            -- The engine owns translation. Only the layout displacement and the
            -- projected model height are applied in local UI coordinates.
            local anchor=ground or (unit and p) or y3.point.create(w.x,w.y)
            local ax,ay=heroX,heroY
            if ground or not unit then
                ax,ay=y3.game.world_pos_to_camera_pos(anchor)
                if not ax or not ay then return end
                ax,ay=ax*1080/h/scale,ay*1080/h/scale
            end
            card=cards[w]
            if not card then
                card=tags.open(player,anchor,unit)
                cards[w]=card
                card.pool,card.labels,card.drawn,card.shown={},{},0,0
            end
            card.seen,card.draw=true,true
            root,pool,labels,drawn,shown=card.root,card.pool,card.labels,card.drawn,card.shown
            used,count=0,0
            x,y=x-ax,y-ay
        end
        if label then
            text(x+bar/2,y+12,w.completedUntil and time<w.completedUntil and '完工 100%' or w.form and require('research').forms[w.form] or w.core and '聚集核' or w.enemy and (n>3 and ('精英 · %d 枚'):format(n) or meme.role(w)) or ('%g/%g'):format(hp,maxHp))
        end
        if show then
            local f=math.max(0,math.min(1,hp/maxHp))
            local prev=history[w]
            local tail=prev and math.max(f,prev.tail-math.max(0,time-prev.time)*.65) or f
            history[w]={tail=tail,time=time}
            sprite('hp_track',x,y,bar,11,18)
            if tail>f then sprite('hp_damage_tail',x+2,y+2,bar-4,7,19,tail) end
            sprite((w.enemy or f<.3) and 'hp_fill_red' or 'hp_fill_green',x+2,y+2,bar-4,7,20,f)
            if f<.3 then sprite('hp_danger_corner',x+bar+3,y-1,14,14,21) end
        end
        for i,slot in ipairs(meme.slots(w)) do
            if slot.item then
                local row=(i-1)//2
                sprite(meme.badges[slot.item],i%2==1 and x-24 or x+bar+19,y+badge+row*23,22,22,21)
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
        if card then
            for i=count+1,shown do labels[i]:set_visible(false) end
            for i=used+1,drawn do pool[i]:set_visible(false) end
            card.drawn,card.shown=used,count
        end
    end
    for _,w in ipairs(parts) do
        local show=w.completedUntil and time<w.completedUntil or w.form~=nil or rules.showHealth or w.hp<w.maxHp
        if w.hp>0 and (show or meme.count(w)>0 or w.job) then
            local z=w.spec and w.spec.sizeCm and w.spec.sizeCm[3] or 124
            if w.spec and w.spec.scale then z=z*w.spec.scale/2 end
            draw(w,y3.point.create(w.x,w.y,z),26,w.hp,w.maxHp,show)
        elseif w.hp==w.maxHp then
            history[w]={tail=1,time=time}
        end
    end
    if hero then draw(meme.hero,hero:get_point(),106,nil,nil,true,hero) end
    local groups={{},{},{}}
    local tide=require 'tide'
    for _,u in ipairs(enemies or {}) do
        local k=tide.get(u)
        if k and u:is_exist() and u:is_alive() then
            local list=groups[k.boss and 1 or meme.count(k)>0 and 2 or 3]
            list[#list+1]=u
        end
    end
    for _,list in ipairs(groups) do
        for _,u in ipairs(list) do
            local k,p=tide.get(u),u:get_point()
            draw(k,y3.point.create(p:get_x(),p:get_y(),p:get_z()+k.top),k.barOffset,nil,nil,true,u,p)
        end
    end
    if y3.scene_ui then
        for key,c in pairs(cards) do
            if not c.seen then
                tags.close(c)
                cards[key]=nil
            elseif c.visible~=c.draw then
                c.root:set_visible(c.draw)
                c.visible=c.draw
            end
        end
    else M.hide(used,count) end
end
return M
