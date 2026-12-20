-- #29 的 10A、10B 共用一个输入面，子层只绘制。open 仅指展开，二者皆 false 为隐藏。
local M = {open=false, collapsed=false, page='tune', captured=false}
local ui = require 'ui29'
local images = require 'ui_images'
local tune = require 'tune'
local spec = require 'buildings'.tower
local bg, action, mouse, window
local nodes, frame, page, screen, left, top, scale
local camera, message, low, high, canUndo
local edit, drag, hover
local blockUntil, nextRefresh = -1, 0
local function now() return y3.game.current_game_run_time() end
local function consume() blockUntil = now()+.09 end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
local function round(v) return math.floor(v+.5) end

-- 沿用 CommandHUD 高 1080、左下原点和归一化鼠标。先在窗口像素中对齐 TR。
local width,height
local function place(o)
    local l=o.layer
    local w,x=o.w or l.w,o.x or l.x
    local cx,cy=(x+w/2)*scale,(frame.h-l.y-l.h/2)*scale
    o.n:set_ui_size(math.max(1,w*scale),l.h*scale)
    if l.size then
        local size=math.max(1,round(l.size*scale))
        o.n:set_font_size(size)
        o.shadow:set_font_size(size)
        o.shadow:set_ui_size(w*scale,l.h*scale)
        o.shadow:set_pos(cx,cy)
        cy=cy+scale
        if o.bold then
            o.bold:set_font_size(size)
            o.bold:set_ui_size(w*scale,l.h*scale)
            o.bold:set_pos(cx+scale,cy)
        end
    end
    o.n:set_pos(cx,cy)
end
local function layout(ww,wh)
    if not ww or not wh or ww<=0 or wh<=0 then ww,wh=1672,941 end
    if width==ww and height==wh then return false end
    width,height=ww,wh
    local unit=1080/wh
    local s=math.min(ww/1672,wh/941)
    screen,scale=ww*unit,s*unit
    left,top=round(ww-(1672-frame.x)*s)*unit,round(frame.y*s)*unit
    bg:set_pos(left,1080-top-frame.h*scale)
    bg:set_ui_size(frame.w*scale,frame.h*scale)
    for _,o in ipairs(nodes) do place(o) end
    return true
end
local function localPoint(mx,my)
    if mx and my then return (mx*screen-left)/scale, ((1-my)*1080-top)/scale end
end
local function inside(o,x,y)
    return x and y and x>=o.x and x<o.x+o.w and y>=o.y and y<o.y+o.h
end
function M.blocked(mx,my,ww,wh)
    if M.captured or now()<=blockUntil then return true end
    if not M.open and not M.collapsed then return false end
    layout(ww,wh)
    local x,y=localPoint(mx,my)
    if not x then return hover~=nil end
    return x>=0 and x<frame.w and y>=0 and y<frame.h
end
local function hitAt(x,y)
    for _,h in ipairs(page.hits) do if inside(h,x,y) then return h end end
end

local function child(kind,z)
    local n=bg:create_child(kind)
    n:set_anchor(.5,.5)
    n:set_intercepts_operations(false)
    n:set_z_order(z)
    return n
end
local align={l='左',m='中',r='右'}
local function makeLayer(l,i)
    local o={layer=l,hit=hitAt(l.x+l.w/2,l.y+l.h/2)}
    if l.size then
        o.shadow=child('文本',2*i)
        o.shadow:set_text_color(6,13,19,255)
        o.shadow:set_text_alignment(align[l.align],'中')
        o.n=child('文本',2*i+1)
        o.n:set_text_alignment(align[l.align],'中')
        if l.bold then
            o.bold=child('文本',2*i+1)
            o.bold:set_text_alignment(align[l.align],'中')
        end
    else
        o.n=child('图片',2*i)
    end
    return o
end
local function label(o,str,color,alpha)
    if o.str~=str then
        o.str=str
        o.n:set_text(str)
        o.shadow:set_text(str)
        if o.bold then o.bold:set_text(str) end
    end
    if o.color~=color or o.alpha~=alpha then
        o.color,o.alpha=color,alpha
        local r,g,b=tonumber(color:sub(2,3),16),tonumber(color:sub(4,5),16),tonumber(color:sub(6,7),16)
        o.n:set_text_color(r,g,b,alpha)
        if o.bold then o.bold:set_text_color(r,g,b,alpha) end
        o.shadow:set_text_color(6,13,19,alpha)
    end
end
local function texture(o,key,alpha,tint)
    if o.image~=key then
        o.n:set_image(assert(images[key],key))
        o.image=key
    end
    if o.alpha~=alpha or o.tint~=tint then
        o.n:set_image_color(tint,tint,tint,alpha)
        o.alpha,o.tint=alpha,tint
    end
end
local speeds={['原生']=0,['慢']=1,['中']=2,['快']=3}
local names={['distance值']='distance',['buildTime值']='seconds',['recenter值']='center_ms'}
local tracks={['distance轨']='distance',['buildTime轨']='seconds',['recenter轨']='center_ms'}
local stages={prep='准备中',ready='准备中',rest='休整中',fight='战斗中',win='胜利',lose='失败'}
local function state()
    return _G.AbyssV01Debug and _G.AbyssV01Debug.state() or {}
end
local function disabled(k,s)
    if speeds[k] and camera.edge==0 then return '推边已关' end
    if k=='undo' and not canUndo then return '暂无撤销' end
    if (k=='next' or k=='quickNext') and (s.stage=='win' or s.stage=='lose') then return '本局结束' end
end
local marks,lastMark,lastMode,lastScale={}
local function mark(h,down)
    if h==lastMark and down==lastMode and scale==lastScale then return end
    lastMark,lastMode,lastScale=h,down,scale
    for _,n in pairs(marks) do n:set_visible(false) end
    if not h then return end
    local function strip(i,x,y,w,v)
        local n=marks[i]
        if not n then
            n=child('图片',150)
            n:set_image(images.white)
            if i==5 then n:set_image_color(0,0,0,56) else n:set_image_color(130,255,220,255) end
            marks[i]=n
        end
        n:set_ui_size(w*scale,v*scale)
        n:set_pos((x+w/2)*scale,(frame.h-y-v/2)*scale)
        n:set_visible(true)
    end
    if down then strip(5,h.x,h.y,h.w,h.h)
    else
        strip(1,h.x,h.y,h.w,1)
        strip(2,h.x,h.y+h.h-1,h.w,1)
        strip(3,h.x,h.y,1,h.h)
        strip(4,h.x+h.w-1,h.y,1,h.h)
    end
end
local function refresh()
    if not camera or not (M.open or M.collapsed) then return end
    nextRefresh=now()+.12
    local s=state()
    local seconds=drag and drag.track=='seconds' and drag.last or tune.seconds()
    local switches={god=s.godMode,grid=s.grid,bounds=s.bounds,edge=camera.edge==1,follow=camera.follow==1}
    local fields={seconds=('%g 秒'):format(seconds),center_ms=('%.2f 秒'):format(camera.center_ms/1000),distance=tostring(camera.distance)}
    local fraction={seconds=(seconds-.5)/4.5,center_ms=camera.center_ms/600,distance=(camera.distance-low)/math.max(1,high-low)}
    local status=page==ui.pages.tune and tune.feedback() or message
    if status~='已保存' and status~='已恢复设置' then status='仅本局生效' end
    local reason=hover and disabled(hover.key,s)
    if reason then status='不可用·'..reason end
    local target=drag and drag.hit or hover
    if target and (disabled(target.key,s) or images[target.key..'_normal'] or (drag and drag.moved)) then target=nil end
    mark(target,drag~=nil)
    for _,o in ipairs(nodes) do
        local l=o.layer
        local k=o.hit and o.hit.key
        local off=disabled(k,s)
        local down=o.hit and drag and drag.hit==o.hit and not drag.moved
        local hot=o.hit and hover==o.hit
        local alpha=off and 115 or 255
        if l.size then
            local str,color=l.text,l.color
            if str=='塔伤害' then str='塔伤害 '..spec.damage
            elseif str=='射程' then str='射程 '..spec.radius
            elseif str=='建筑者攻击' then str='主角攻击 '..(s.power or 48)
            elseif names[k] then
                str=edit and edit.key==names[k] and (edit.raw..'|') or fields[names[k]]
            elseif speeds[k] then color=speeds[k]==camera.speed and '#25f7b5' or '#f6faf7'
            elseif k=='pause' then str=s.spawnPaused and '继续刷怪' or '暂停刷怪'
            elseif k=='next' or k=='quickNext' then str=s.stage=='fight' and '下一波' or '立即来敌'
            elseif str=='准备中' then str=s.spawnPaused and '已暂停' or stages[s.stage] or str
            elseif str=='仅本局生效' then str=status
            elseif str=='100' then str=tostring(low)
            elseif str=='4200' then str=tostring(high)
            elseif k=='展开' then
                if str:find('F8') then str='F8 调试'
                else
                    local wave=s.stage=='fight' and ('余敌 %d 只'):format(s.alive or 0)
                        or ('巨蝎 %d 只'):format(tune.count() or 1)
                    local phase=(s.stage=='prep' or s.stage=='rest') and ('等待 %d 秒'):format(math.ceil(s.eta or 0))
                        or stages[s.stage] or '准备中'
                    str=wave..'    '..phase..'    施工 '..fields.seconds
                end
            elseif str=='推边速度' and camera.edge==0 then str='速度不可用' end
            label(o,str,color,alpha)
        else
            local key,tint=l.key,255
            if key:match('_normal$') then
                key=k..(off and '_off' or down and '_down' or hot and '_hover' or '_normal')
                alpha=255
            elseif key:match('^switch') then key=switches[k] and 'switch1' or 'switch0'
            elseif key:match('^seg') then key=speeds[k]==camera.speed and 'seg0' or 'seg1'
            elseif key=='knob' or key:match('Fill$') then
                local dx=342*clamp(fraction[tracks[k]],0,1)
                local x,w=l.x,dx
                if key=='knob' then x,w=o.hit.x+dx,l.w end
                if o.x~=x or o.w~=w then
                    o.x,o.w=x,w
                    place(o)
                    o.n:set_visible(w>0)
                end
            end
            texture(o,key,alpha,tint)
        end
    end
end

function M.paint(p,actual,msg,ok,min,max,undoable)
    camera,message,low,high,canUndo=p,msg,min or 100,max or 4200,undoable
    refresh()
end
local function buildIndex(v) return clamp(round(v*2),1,10) end
function M.typing() return edit~=nil end
function M.key(key)
    if not edit then return end
    local raw=edit.raw
    if key=='ENTER' or key=='NUM_ENTER' then
        local value,k=tonumber(raw),edit.key
        edit=nil
        if value then
            if k=='seconds' then action(k,buildIndex(value))
            else action(k,k=='distance' and value or value*1000) end
        end
    elseif key=='BACKSPACE' then edit.raw=raw:sub(1,-2)
    elseif key=='PERIOD' or key=='NUM_PERIOD' then
        if edit.key~='distance' and not raw:find('.',1,true) then
            edit.raw=raw=='' and '0.' or raw..'.'
        end
    else
        local digit=key:match('_(%d)$')
        if digit and ((edit.key=='distance' and #raw<4)
            or (edit.key~='distance' and (raw=='' or raw:match('^%d%.%d?$')))) then
            edit.raw=raw..digit
        end
    end
    refresh()
end
function M.cancel()
    if not edit and not drag then return false end
    local prev=drag
    drag,edit,M.captured=nil,nil,false
    if prev then
        consume()
        if prev.track then action('cancel') end
    end
    refresh()
    return true
end

local cache={}
function M.show(flag,name)
    M.cancel()
    M.open,M.collapsed=flag,name=='fold'
    if name=='camera' or name=='tune' then M.page=name end
    hover=nil
    bg:set_visible(false)
    if not flag and not M.collapsed then return end
    page=ui.pages[M.collapsed and 'fold' or M.page]
    frame=ui.panels[M.collapsed and '10B' or '10A']
    bg:set_image(assert(images[page.layers[1].key]))
    for _,o in ipairs(nodes or {}) do
        o.n:set_visible(false)
        if o.shadow then o.shadow:set_visible(false) end
        if o.bold then o.bold:set_visible(false) end
    end
    if not cache[page] then
        nodes={}
        for i=2,#page.layers do nodes[#nodes+1]=makeLayer(page.layers[i],i) end
        cache[page]=nodes
    end
    nodes=cache[page]
    for _,o in ipairs(nodes) do
        o.n:set_visible(o.w~=0)
        if o.shadow then o.shadow:set_visible(true) end
        if o.bold then o.bold:set_visible(true) end
    end
    width=nil
    layout(window())
    refresh()
    bg:set_visible(true)
end
local commands={
    quickRestart='RESET',restart='RESET',quickNext='NEXT_WAVE',next='NEXT_WAVE',
    wood='ADD_WOOD',heal='HEAL_HERO',pause='TOGGLE_SPAWN',clear='CLEAR_ENEMIES',
    god='TOGGLE_GOD',grid='TOGGLE_GRID',bounds='TOGGLE_BOUNDS',
}
local function activate(k)
    if log then log.info('[AbyssCam] ACTIVATE '..k) end
    if disabled(k,state()) then return end
    if k=='折叠' then M.show(false,'fold')
    elseif k=='隐藏' then M.show(false)
    elseif k=='展开' or k=='对局调试' then M.show(true,'tune')
    elseif k=='镜头与窗口' then M.show(true,'camera')
    elseif k=='damageUp' or k=='damageDown' then spec.damage=clamp(spec.damage+(k=='damageUp' and 5 or -5),5,100)
    elseif k=='rangeUp' or k=='rangeDown' then spec.radius=clamp(spec.radius+(k=='rangeUp' and 50 or -50),100,1200)
    elseif names[k] then edit={key=names[k],raw=''}
    elseif commands[k] then
        if _G.AbyssV01Debug then _G.AbyssV01Debug.command('INTERNAL_'..commands[k]) end
    elseif speeds[k] then action('speed',speeds[k])
    elseif k=='full' then action('window')
    elseif k=='default' then action('defaults')
    else action(k) end
end
local function updateDrag(mx,my)
    local d=drag
    local x,y=localPoint(mx,my)
    if not x then d.moved=true; return end
    if d.track then
        local f=clamp((x-d.hit.x-10)/342,0,1)
        local v=d.track=='seconds' and buildIndex(.5+4.5*f)/2
            or d.track=='distance' and round(low+f*(high-low)) or round(f*12)*50
        if d.last~=v then
            d.last=v
            if d.track=='seconds' then refresh() else action('preview',v) end
        end
    elseif not d.moved and (not inside(d.hit,x,y) or math.abs(x-d.x)>8 or math.abs(y-d.y)>8) then
        d.moved=true
        refresh()
    end
end
function M.release()
    if not drag then return end
    consume()
    updateDrag(mouse())
    local d=drag
    if log then log.info('[AbyssCam] RELEASE '..d.hit.key..' moved='..tostring(d.moved)) end
    drag,M.captured=nil,false
    if d.track then
        action('commit',d.track=='seconds' and d.last and buildIndex(d.last) or nil)
    elseif not d.moved then activate(d.hit.key) end
    refresh()
end
function M.step(mx,my,ww,wh)
    local resized=layout(ww,wh)
    if resized and drag then M.cancel() end
    if drag then updateDrag(mx,my); return end
    local best=hitAt(localPoint(mx,my))
    if resized or hover~=best or now()>=nextRefresh then
        hover=best
        refresh()
    end
end
function M.build(owner,dispatch,getMouse,getWindow)
    action,mouse,window=dispatch,getMouse,getWindow
    bg=y3.ui.get_ui(owner,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_z_order(100)
    bg:set_intercepts_operations(true)
    bg:add_local_event('右键-按下',consume)
    bg:add_local_event('左键-按下',function()
        consume()
        if drag or not (M.open or M.collapsed) then return end
        layout(window())
        local mx,my=mouse()
        local x,y=localPoint(mx,my)
        local h=hitAt(x,y)
        if log then log.info('[AbyssCam] PRESS '..tostring(h and h.key)) end
        edit=nil
        if h and not disabled(h.key,state()) then
            drag={hit=h,x=x,y=y,track=tracks[h.key]}
            M.captured=true
            if drag.track then
                action('begin',drag.track)
                updateDrag(mx,my)
            end
        end
        refresh()
    end)
    bg:add_local_event('左键-抬起',M.release)
    M.show(false,'fold')
end
return M
