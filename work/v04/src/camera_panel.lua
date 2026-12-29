-- 单个 CommandHUD 输入面。图层只负责绘制，偏好保存不含编辑、指引或未提交值。
local M={open=false,collapsed=false,page='tune',captured=false}
local V=require 'panel_view'
local R=require 'debug_registry'
local white=require 'ui_images'.white
local bg,mouse,window,save
local pool,hits={},{}
local width,height,screen,scale,left,top,frameH
local view={category='对局',first=1,tab=1}
local drag,blockUntil,nextRefresh=nil,-1,0
local function now() return y3.game.current_game_run_time() end
local function consume() blockUntil=now()+.09 end
local function clamp(v,l,h) return math.max(l,math.min(h,v)) end
local function round(v) return math.floor(v+.5) end

-- 沿用 1080 高、左下原点。先在实际像素里对齐面板左上，再反算鼠标。
local function layout(ww,wh)
    if not ww or not wh or ww<=0 or wh<=0 then ww,wh=1672,941 end
    if width==ww and height==wh then return false end
    width,height=ww,wh
    local unit,s=1080/wh,math.min(ww/1672,wh/941)
    screen,scale=ww*unit,s*unit
    left,top=round(224*s)*unit,round(84*s)*unit
    return true
end
local function position(x,y)
    left=clamp(x,6*scale,screen-540*scale)
    top=clamp(y,6*scale,1080-(frameH+6)*scale)
    bg:set_pos(left,1080-top-frameH*scale)
end
local function localPoint(mx,my)
    if mx and my then return (mx*screen-left)/scale,((1-my)*1080-top)/scale end
end
local function inside(x,y)
    return x and y and x>=0 and x<534 and y>=0 and y<frameH
end
local function hitAt(x,y)
    if not inside(x,y) then return end
    for _,h in ipairs(hits) do
        if x>=h.x and x<h.x+h.w and y>=h.y and y<h.y+h.h then return h end
    end
end
-- 与实际绘制同源的 HUD 逻辑坐标，供投影标记、指引和悬停卡片避让。
function M.bounds()
    if (M.open or M.collapsed) and frameH and scale then
        return left/scale,(1080-top)/scale-frameH,534,frameH
    end
end
function M.blocked(mx,my,ww,wh)
    if M.captured or now()<=blockUntil then return true end
    if not M.open and not M.collapsed then return false end
    if ww~=width or wh~=height then M.step(mx,my,ww,wh) end
    return inside(localPoint(mx,my)) or false
end

-- 分开复用同种节点，仅更新有变化的属性。滚动再长也只分配一屏。
local function draw(layers)
    local used={['文本']=0,['图片']=0}
    for z,l in ipairs(layers) do
        local kind=l.str and '文本' or '图片'
        used[kind]=used[kind]+1
        local id=kind..used[kind]
        local o=pool[id]
        if not o then
            local n=bg:create_child(kind)
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            if not l.str then n:set_image(white) end
            o={n=n,kind=kind,index=used[kind]}
            pool[id]=o
        end
        local n=o.n
        if not o.visible then n:set_visible(true);o.visible=true end
        if o.z~=z then n:set_z_order(z);o.z=z end
        local w,h=l.w*scale,l.h*scale
        local x,y=l.x*scale+w/2,(frameH-l.y)*scale-h/2
        if o.w~=w or o.h~=h then n:set_ui_size(w,h);o.w,o.h=w,h end
        if o.x~=x or o.y~=y then n:set_pos(x,y);o.x,o.y=x,y end
        if o.color~=l.color or o.alpha~=l.alpha then
            local c=l.color
            local r,g,b=math.floor(c/65536),math.floor(c/256)%256,c%256
            if l.str then n:set_text_color(r,g,b,l.alpha) else
                n:set_image_color(r,g,b,255)
                if n.set_alpha then n:set_alpha(math.floor(l.alpha*100/255+.5)) end
            end
            o.color,o.alpha=c,l.alpha
        end
        if l.str then
            local size=round(l.size*scale)
            if o.size~=size then n:set_font_size(size);o.size=size end
            if o.align~=l.align then n:set_text_alignment(l.align,'中');o.align=l.align end
            if o.str~=l.str then n:set_text(l.str);o.str=l.str end
        end
    end
    for _,o in pairs(pool) do
        if o.visible and o.index>used[o.kind] then o.n:set_visible(false);o.visible=false end
    end
end
local aliases={tune='对局',camera='镜头与窗口'}
local function selectCategory(name)
    view.category=aliases[name] or name
    M.page=view.category=='对局' and 'tune' or view.category=='镜头与窗口' and 'camera' or view.category
    view.first,view.tab,view.registered=1,1,false
    for i,c in ipairs(R.categories()) do
        if c==view.category then view.tab=math.max(1,i-4) end
    end
end
local function refresh()
    if not (M.open or M.collapsed) then return end
    if view.confirmQuit and now()>view.confirmQuit then view.confirmQuit=nil end
    nextRefresh=now()+.12
    view.fold,view.down=M.collapsed,drag~=nil
    if M.open and not view.guide then
        view.names=R.categories()
        local found=false
        for _,name in ipairs(view.names) do
            if name==view.category then found=true;break end
        end
        -- 启动时各系统可分批注册。已显示的分类撤销后才切回首个可用分类。
        if view.registered and not found and view.names[1] then
            selectCategory(view.names[1])
            view.edit,view.choice,view.slider,drag,M.captured=nil,nil,nil,nil,false
            view.hint,view.err=nil,nil
            found=true
        end
        view.registered=found
    end
    local layers
    layers,hits,frameH=V.draw(view)
    position(left,top)
    bg:set_ui_size(534*scale,frameH*scale)
    draw(layers)
end
function M.paint() refresh() end
local function clear()
    view.confirmQuit=nil
    view.edit,view.err,view.hint,view.choice,view.hover,view.slider=nil,nil,nil,nil,nil,nil
    drag,M.captured=nil,false
end
function M.cancel()
    if not (view.edit or drag or view.choice or view.confirmQuit) then return false end
    if drag then consume() end
    clear()
    refresh()
    return true
end
function M.show(flag,name)
    if drag then consume() end
    clear()
    local opening=not (M.open or M.collapsed)
    M.open,M.collapsed=flag,name=='fold'
    view.guide=name=='guide'
    if name and name~='fold' and not view.guide then selectCategory(name) end
    view.first=1
    bg:set_visible(false)
    if flag or M.collapsed then
        layout(window())
        -- A deliberate drag can cross the research area. Reopen clear of it.
        if (opening or name=='camera') and left+534*scale>screen-430*scale and top<244*scale then
            left,top=224*scale,84*scale
        end
        refresh()
        bg:set_visible(true)
    end
    if save and save(flag and 'open' or M.collapsed and 'fold' or 'hidden',view.category)==false then
        view.hint='面板偏好未保存 · 仅本次生效'
    end
end
function M.toggle()
    M.show(not (M.open or M.collapsed))
end
local function current(d)
    local v=R.pending(d.id)
    if v~=nil then return v end
    return R.read(d.id)
end
local function apply(d,value)
    local ok,result=R.apply(d.id,value)
    view.err=not ok
    if not ok then view.hint=result
    elseif d.kind=='action' then view.hint=type(result)=='string' and result or d.label..' · 已执行'
    else
        view.hint=d.label..'　'..V.fmt(result)..(d.unit or '')
        local pending=R.pending(d.id)
        if pending~=nil then view.hint=view.hint..' · '..d.when..' '..V.fmt(pending) end
    end
    return ok
end
function M.typing() return view.edit~=nil end
function M.key(key)
    local e=view.edit
    if not e then return end
    local d=e.d
    if key=='ESC' or key=='ESCAPE' then M.cancel();return end
    if key=='ENTER' or key=='NUM_ENTER' then
        local n=tonumber(e.raw)
        local steps=n and (n-d.min)/d.step
        if not n or n<d.min or n>d.max or math.abs(steps-round(steps))>1e-6 then
            view.err=true
            view.hint=('请输入 %g–%g，步长 %g，仍为 %s%s'):format(d.min,d.max,d.step,V.fmt(current(d)),d.unit or '')
            e.selected=true
        elseif apply(d,n) then view.edit=nil end
    else
        local raw=e.selected and '' or e.raw
        local digit=key:match('_(%d)$')
        if key=='BACKSPACE' then raw=raw:sub(1,-2)
        elseif key=='PERIOD' or key=='NUM_PERIOD' then raw=raw..'.'
        elseif key=='MINUS' or key=='NUM_MINUS' then raw=raw..'-'
        elseif digit then raw=raw..digit
        else return end
        e.raw,e.selected=raw:sub(1,16),false
        view.err,view.hint=false,e.hint
    end
    refresh()
end
function M.scroll(dir)
    if not M.open or drag then return end
    view.edit,view.err,view.hint,view.hover=nil,nil,nil,nil
    view.first=clamp(view.first+dir,1,view.max)
    refresh()
end
local function stepped(d,index)
    local last=math.floor((d.max-d.min)/d.step+1e-6)
    return clamp(d.min+clamp(round(index),0,last)*d.step,d.min,d.max)
end
local function activate(h)
    local k,d=h.key,h.d
    local confirm=view.confirmQuit
    view.confirmQuit=nil
    if k=='quit' then
        if confirm and now()<=confirm then
            local ok=pcall(function() require('quit').request() end)
            view.err,view.hint=not ok,ok and '正在关闭游戏' or '请通过试玩快捷方式启动'
        else
            view.confirmQuit=now()+3
        end
        return
    end
    local was=view.choice
    view.choice,view.hint,view.err=nil,nil,nil
    if k=='fold' then M.show(M.collapsed,M.open and 'fold' or nil)
    elseif k=='guide' then
        if view.guide then M.show(true) else M.show(true,'guide') end
    elseif k=='tab' then M.show(true,h.v)
    elseif k=='prev' or k=='next' then view.tab=clamp(view.tab+(k=='next' and 1 or -1),1,math.max(1,#R.categories()-4))
    elseif k=='resetAll' then
        local ok,msg=R.resetCategory(view.category)
        view.err,view.hint=not ok,msg or '已恢复本类'
    elseif k=='reset' then
        local ok,msg=R.reset(d.id)
        view.err,view.hint=not ok,msg or d.label..' · 已恢复'
    elseif k=='input' then
        local raw=V.fmt(current(d))
        view.hint='当前 '..raw..(d.unit or '')..'　回车提交　Esc 取消'
        view.edit={d=d,raw=raw,selected=true,hint=view.hint}
    elseif k=='choice' then
        if was~=d.id then
            view.choice=d.id
            if h.y>420 then view.first=view.first+2 end
        end
    elseif k=='option' then apply(d,h.v)
    elseif k=='toggle' then apply(d,not current(d))
    elseif k=='inc' or k=='dec' then
        local v=tonumber(current(d)) or d.min
        apply(d,stepped(d,(v-d.min)/d.step+(k=='inc' and 1 or -1)))
    elseif k=='action' then apply(d)
    else
        local ok,msg=R.apply(k)
        view.err,view.hint=not ok,type(msg)=='string' and msg or nil
    end
end
-- 自动回放与键盘跳转走同一组真实行、校验及聚焦逻辑。
function M.locate(id)
    if not M.open or view.guide then return false end
    local group,index=nil,0
    for _,d in ipairs(V.rows(view.category)) do
        if d.group~=group then group=d.group;index=index+1 end
        index=index+1
        if d.id==id then
            clear()
            view.first=index
            refresh()
            return true
        end
    end
    return false
end
function M.focus(id)
    if not M.locate(id) then return false end
    for _,h in ipairs(hits) do
        if h.key=='input' and h.d.id==id and not h.off then
            activate(h)
            view.edit.awaitEntry=not inside(localPoint(mouse()))
            refresh()
            return true
        end
    end
    return false
end
local function updateDrag(x,y)
    local h=drag.hit
    if h.key=='title' then
        -- Local pointer coordinates are relative to the *current* origin.
        if x and y then position(left+(x-drag.x)*scale,top+(y-drag.y)*scale) end
        drag.moved=true
        return
    end
    if not inside(x,y) then drag.moved=true;return end
    if h.key=='scroll' then
        local f=(y-drag.y)/h.v
        view.first=clamp(drag.first+round(f*(view.max-1)),1,view.max)
    elseif h.key=='slider' then
        local d=h.d
        local f=clamp((x-h.x-6)/(h.w-12),0,1)
        local value=stepped(d,(d.max-d.min)*f/d.step)
        if not view.slider or view.slider.value~=value then apply(d,value) end
        view.slider={d=d,value=value}
    else
        local over=hitAt(x,y)
        if not over or over.id~=h.id or math.abs(x-drag.x)>8 or math.abs(y-drag.y)>8 then
            drag.moved=true
        end
    end
end
function M.release()
    if not drag then return end
    consume()
    updateDrag(localPoint(mouse()))
    local h,moved=drag.hit,drag.moved
    drag,M.captured=nil,false
    if not moved then
        if h.key~='slider' and h.key~='scroll' then activate(h) end
    end
    view.slider=nil
    refresh()
end
function M.step(mx,my,ww,wh)
    local resized=layout(ww,wh)
    if resized and drag then M.cancel() end
    local x,y=localPoint(mx,my)
    local h=hitAt(x,y)
    if inside(x,y) then
        if view.edit then view.edit.awaitEntry=nil end
    elseif not drag and (view.edit and not view.edit.awaitEntry or view.choice) then M.cancel() end
    if drag then updateDrag(x,y) end
    local id=h and h.id
    if resized or view.hover~=id or now()>=nextRefresh or drag and (view.slider or drag.hit.key=='scroll') then
        view.hover=id
        refresh()
    end
end
function M.press()
    consume()
    if drag or not (M.open or M.collapsed) then return end
    layout(window())
    local x,y=localPoint(mouse())
    local h=hitAt(x,y)
    view.edit,view.err,view.hint=nil,nil,nil
    if h and not h.off then
        drag={hit=h,x=x,y=y,first=view.first}
        M.captured=true
        updateDrag(x,y)
    else
        view.choice=nil
        view.hint=h and h.off or nil
    end
    refresh()
end
function M.build(owner,dispatch,getMouse,getWindow,mode,category,savePanel)
    mouse,window=getMouse,getWindow
    bg=y3.ui.get_ui(owner,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_z_order(100)
    bg:set_image(require('ui_images').nav0)
    bg:set_intercepts_operations(true)
    bg:add_local_event('右键-按下',function()
        consume()
        if not drag or drag.hit.key~='title' then M.cancel() end
    end)
    bg:add_local_event('右键-抬起',consume)
    bg:add_local_event('左键-按下',M.press)
    bg:add_local_event('左键-抬起',M.release)
    selectCategory(category or '对局')
    -- Visibility never survives a fresh launch, including legacy open/fold saves.
    M.show(false)
    save=savePanel
end
return M
