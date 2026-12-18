-- 试玩控制台 04。所有位置都相对左上角，以同一比例换算到 CommandHUD 的左下原点。
local M={open=false,page='list',collapsed=false,captured=false}
local images=require 'ui_images'
local list=require 'checklist'
local tune=require 'tune'
local player,action,mouse,window,bg
local nodes,rows,tabs,ticks,tracks={},{},{},{},{}
local trial,go,phaseLabel,shownPhase={}
local countButtons,countLabel,shownCount,shownWait,shownBuild={}
local iconFold,iconSaved,progress,feedback,summary,undo,undoIcon,undoLabel
local speedLabel,speedHit,rail,edge,follow,diagnostic,display,help
local camera,readback,message,saved,low,high,canUndo
local edit,drag,hover,checkSaved,finished
local blockUntil=-1
local left,top,scale,screen,bodyH
local bright={242,246,250}
local dim={189,202,211}
local off={121,136,142}
local green={166,236,128}
local amber={255,196,130}
local cyan={125,231,232}
local red={255,163,151}
local function now() return y3.game.current_game_run_time() end
local function clamp(v,l,h) return math.max(l,math.min(v,h)) end
local function consume() blockUntil=now()+.09 end
local function texture(o,name)
    if o.image==name then return end
    o.n:set_image(assert(images[name],name))
    o.image=name
end
local function label(o,str,color)
    if str~=o.str then
        o.str=str
        o.n:set_text(str)
        if o.shadow then o.shadow:set_text(str) end
    end
    if color and color~=o.color then
        o.color=color
        o.n:set_text_color(color[1],color[2],color[3],255)
    end
end
local function visible(o,v)
    if o.visible~=v then
        o.n:set_visible(v)
        if o.shadow then o.shadow:set_visible(v) end
        o.visible=v
    end
end
local function layoutNode(o)
    o.n:set_ui_size(o.w*scale,o.h*scale)
    o.n:set_pos((o.x+o.w/2)*scale,(bodyH-o.y-o.h/2)*scale)
    if o.size then
        local px=math.max(1,math.floor(o.size*scale+.5))
        o.n:set_font_size(px)
        if o.shadow then
            o.shadow:set_ui_size(o.w*scale,o.h*scale)
            o.shadow:set_pos((o.x+o.w/2+1)*scale,(bodyH-o.y-o.h/2-1)*scale)
            o.shadow:set_font_size(px)
        end
    end
end
local function box(o,x,y,w,h)
    if o.x==x and o.y==y and o.w==w and o.h==h then return end
    o.x,o.y,o.w,o.h=x,y,w,h
    layoutNode(o)
end
local function move(x,y)
    left=clamp(x,0,screen-564*scale)
    -- 顶部入口与底部小地图始终留空。折叠时保留展开后的工作区。
    top=clamp(y,60*scale,1080-272-456*scale)
    bg:set_pos(left,1080-top-bodyH*scale)
end
local function layout(ww,wh)
    local width=ww and wh and ww>0 and wh>0 and ww*1080/wh or screen or 1920
    local height=M.collapsed and 50 or 456
    if width==screen and bodyH==height then return end
    local x,y=left and left/scale or 16,top and top/scale or 88
    screen,bodyH,scale=width,height,math.min(1080/942,width/596)
    bg:set_image(M.collapsed and images.header or images.panel)
    bg:set_ui_size(564*scale,height*scale)
    move(x*scale,y*scale)
    for _,o in ipairs(nodes) do layoutNode(o) end
end
local function localPoint(mx,my)
    if mx and my then return (mx*screen-left)/scale,((1-my)*1080-top)/scale end
end
local function inside(o,x,y)
    return x and y and x>=o.x and x<=o.x+o.w and y>=o.y and y<=o.y+o.h
end
function M.blocked(mx,my,ww,wh)
    if M.captured or now()<=blockUntil then return true end
    if not M.open then return false end
    layout(ww,wh)
    local x,y=localPoint(mx,my)
    if not x then return hover~=nil end
    return x>=0 and x<=564 and y>=0 and y<=bodyH
end

local function node(kind,page,x,y,w,h,z)
    local n=bg:create_child(kind)
    n:set_anchor(.5,.5)
    n:set_intercepts_operations(false)
    n:set_z_order(z)
    n:set_visible(false)
    local o={n=n,page=page,x=x,y=y,w=w,h=h,visible=false}
    nodes[#nodes+1]=o
    return o
end
local function image(page,name,x,y,w,h,z)
    local o=node('图片',page,x,y,w,h,z or 2)
    texture(o,name)
    return o
end
local function icon(page,name,x,y)
    return image(page,'icon_'..name,x-16,y-16,32,32,4)
end
local function text(page,str,x,y,w,size,color,center)
    local o=node('文本',page,x,y-size/2-4,w,size+8,6)
    o.size=size
    -- 文字阴影使用独立、不可交互的下层标签，和主字共享状态及裁切范围。
    local shadow=bg:create_child('文本')
    shadow:set_visible(false)
    shadow:set_intercepts_operations(false)
    shadow:set_anchor(.5,.5)
    shadow:set_z_order(5)
    shadow:set_text_alignment(center and '中' or '左','中')
    shadow:set_text_color(0,0,0,183)
    o.shadow=shadow
    o.n:set_text_alignment(center and '中' or '左','中')
    label(o,str,color or bright)
    return o
end
local function buttonState(o)
    if o and o.button then
        texture(o,o.disabled and 'button' or drag and drag.hit==o and not drag.moved and 'button_down'
            or hover==o and 'button_hover' or 'button')
    end
end
local function hoverAt(o)
    local prev=hover
    hover=o
    buttonState(prev)
    buttonState(o)
end
local function visit()
    hoverAt(nil)
    layout(window())
    for _,o in ipairs(nodes) do
        visible(o,o.page=='header' or (not M.collapsed and (o.page=='all' or o.page==M.page)))
    end
    texture(iconFold,M.collapsed and 'icon_expand' or 'icon_collapse')
    for page,selected in pairs(tabs) do visible(selected,not M.collapsed and page==M.page) end
end
local function status(str,ok)
    visible(iconSaved,ok==true)
    label(feedback,str,ok==true and green or ok==false and amber or dim)
    box(feedback,ok and 386 or 212,13,ok and 66 or 239,24)
    feedback.n:set_text_alignment(ok and '左' or '右','中')
    feedback.shadow:set_text_alignment(ok and '左' or '右','中')
end
local phaseText={
    ready='空格立即开打',
    prep='倒计时中 · 空格跳过等待',
    fight='战斗中 · 按 R 重开再选数量',
    win='已获胜 · 按 R 重开再选数量',
    lose='已倒下 · 按 R 重开再选数量',
}
local function refreshTrial()
    shownPhase,shownCount=tune.phase(),tune.count()
    shownWait,shownBuild=tune.delay(),tune.seconds()
    local choose=tune.canChoose()
    label(countLabel,shownCount and ('已选 %d 只'):format(shownCount) or '待选择',cyan)
    for i,btn in ipairs(countButtons) do
        local active=i==shownCount
        btn.disabled=not choose
        buttonState(btn)
        if active then btn.n:set_image_color(113,236,237,255)
        else btn.n:set_image_color(255,255,255,choose and 255 or 115) end
        label(btn.title,(active and '● ' or '')..btn.name,active and cyan or choose and bright or off)
    end
    local enabled=tune.canRelease()
    local hint=phaseText[shownPhase] or ''
    if shownPhase=='ready' and shownWait>0 then hint='空格倒计时，再按立即开打' end
    label(phaseLabel,hint,enabled and cyan or dim)
    go.disabled=not enabled
    go.n:set_image_color(255,255,255,enabled and 255 or 115)
    label(go.title,go.name,enabled and bright or off)
    buttonState(go)
    for key,row in pairs(trial) do
        local values,selected=tune.scale(key)
        if drag and drag.track==key and drag.last then selected=drag.last end
        label(row.value,tostring(values[selected])..' 秒',cyan)
        for i,mark in ipairs(row) do
            local active=selected==i
            local d=active and 28 or 14
            box(mark.dot,mark.x-d/2,row.y-d/2,d,d)
            texture(mark.dot,active and 'tick_active' or 'tick')
            label(mark.title,tostring(values[i]),active and bright or dim)
        end
    end
end
local function refresh()
    if not M.open or not camera then return end
    if M.page=='list' then
        if checkSaved==nil then status(list.status or '本机记录')
        else status(checkSaved and '已保存' or '仅本局生效',checkSaved) end
    elseif M.page=='tune' then
        if drag and drag.track then status('松开生效   Esc 取消')
        else status(tune.feedback()) end
    elseif edit then status('回车确认   Esc 取消')
    elseif drag and drag.track then status('预览中   Esc 取消')
    else status(message,saved) end
    if M.collapsed then return end
    local yes,no=0,0
    for i,row in ipairs(rows) do
        local mark=list.marks[i]
        if mark=='1' then yes=yes+1 elseif mark=='2' then no=no+1 end
        if M.page=='list' then
            for j,btn in ipairs(row) do
                local selected=mark==tostring(j)
                local color=j==1 and green or red
                label(btn.title,(selected and '● ' or '')..btn.name,selected and color or dim)
                if selected then btn.n:set_image_color(color[1],color[2],color[3],255)
                else btn.n:set_image_color(255,255,255,255) end
            end
        end
    end
    label(progress,('%d / %d'):format(yes+no,#rows))
    local undoable=canUndo
    if M.page=='tune' then undoable=tune.canUndo() end
    label(undoLabel,'撤销',undoable and dim or off)
    undoIcon.n:set_image_color(255,255,255,undoable and 255 or 100)
    visible(undo,undoable)
    if M.page=='list' then
        label(summary,('通过 %d   未通过 %d   待测 %d'):format(yes,no,#rows-yes-no))
    elseif M.page=='tune' then refreshTrial()
    elseif M.page=='tools' then
        label(diagnostic,('视距设定 %d    引擎读回约 %s'):format(camera.distance,
            readback>0 and tostring(readback) or '待测'))
        local w,h=window()
        label(display,('当前窗口  %d × %d'):format(w,h))
    else
        local enabled=camera.edge==1
        texture(edge,enabled and 'switch_on' or 'switch_off')
        texture(follow,camera.follow==1 and 'switch_on' or 'switch_off')
        label(speedLabel,'推边速度',enabled and bright or off)
        visible(speedHit,enabled)
        local alpha=enabled and 255 or 95
        rail.n:set_image_color(255,255,255,alpha)
        for i,t in ipairs(ticks) do
            local active=camera.speed==i-1
            local side=active and 28 or 14
            box(t.dot,t.x-side/2,189-side/2,side,side)
            texture(t.dot,active and 'tick_active' or 'tick')
            t.dot.n:set_image_color(255,255,255,alpha)
            label(t.title,t.name,enabled and (active and bright or dim) or off)
        end
        for key,t in pairs(tracks) do
            local f=key=='distance' and (camera.distance-low)/math.max(1,high-low) or camera.center_ms/600
            local offset=clamp(f,0,1)*t.w
            visible(t.fill,offset>0)
            if offset>0 then box(t.fill,t.x,t.y-5,math.min(t.w,offset+2),10) end
            box(t.knob,t.x+offset-t.d/2,t.y-t.d/2,t.d,t.d)
            local typing=edit and edit.key==key
            local value=key=='distance' and tostring(camera.distance) or ('%.2f 秒'):format(camera.center_ms/1000)
            label(t.value,typing and (edit.raw..'|') or value,typing and cyan or bright)
        end
        visible(help,edit~=nil)
        if edit then label(help,edit.key=='distance' and ('范围 %d 至 %d'):format(low,high)
            or '0 至 0.60 秒，每档 0.05 秒') end
    end
end
function M.paint(p,actual,msg,ok,min,max,undoable)
    camera,readback,message,saved,low,high,canUndo=p,actual,msg,ok,min,max,undoable
    refresh()
end
function M.typing() return edit~=nil end
function M.key(key)
    if not edit then return end
    local raw=edit.raw
    if key=='ENTER' or key=='NUM_ENTER' then
        local value,k=tonumber(raw),edit.key
        edit=nil
        if value then action(k,k=='distance' and value or value*1000) end
    elseif key=='BACKSPACE' then edit.raw=raw:sub(1,-2)
    elseif key=='PERIOD' or key=='NUM_PERIOD' then
        if edit.key=='center_ms' and not raw:find('.',1,true) then
            edit.raw=raw=='' and '0.' or raw..'.'
        end
    else
        local digit=key:match('_(%d)$')
        if digit and ((edit.key=='distance' and #raw<4)
            or (edit.key=='center_ms' and (raw=='' or raw:match('^%d%.%d?$')))) then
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
        finished=prev.hit
        buttonState(prev.hit)
        if prev.title then move(prev.left,prev.top) end
        if prev.title or prev.track then action('cancel') end
    end
    refresh()
    return true
end
function M.show(flag,page)
    M.cancel()
    M.open=flag
    hoverAt(nil)
    if flag then
        M.page,M.collapsed=page or M.page,false
        visit()
        refresh()
    end
    bg:set_visible(flag)
end
local function activate(o)
    local k=o.key
    if o.disabled then return end
    if o.tab then M.page=o.tab; visit()
    elseif o.field then edit={key=o.field,raw=''}
    elseif k=='fold' then M.collapsed=not M.collapsed; visit()
    elseif k=='mark' then checkSaved=list.change(o.row,o.mark)
    elseif k=='reset' then checkSaved=list.change()
    elseif k=='immediate' then tune.immediate()
    elseif k=='count' then tune.choose(o.count)
    elseif M.page=='tune' and (k=='undo' or k=='defaults') then tune.commit(k)
    elseif k then action(k) end
    refresh()
end
local function updateDrag(mx,my)
    local d=drag
    local x,y=localPoint(mx,my)
    if not x or not d then return end
    if d.title then
        move(mx*screen-d.x*scale,(1-my)*1080-d.y*scale)
    elseif trial[d.track] then
        -- 只预览档位，避免拖动经过 0 秒就出怪，或者经过短工期就把墙造完。
        local row=trial[d.track]
        local i=clamp(math.floor((x-row.x)/row.gap+.5)+1,1,#row)
        if d.last~=i then d.last=i; refresh() end
    elseif d.track then
        local t=tracks[d.track]
        local f=t and clamp((x-t.x)/t.w,0,1) or clamp((x-303)/216,0,1)
        local v=d.track=='speed' and math.floor(f*3+.5)
            or d.track=='distance' and math.floor(low+f*(high-low)+.5)
            or math.floor(f*12+.5)*50
        if d.last~=v then d.last=v; action('preview',v) end
    elseif not d.moved and (not inside(d.hit,x,y) or math.abs(x-d.x)>8 or math.abs(y-d.y)>8) then
        d.moved=true
        buttonState(d.hit)
    end
end
function M.release()
    if not drag then return end
    consume()
    updateDrag(mouse())
    local d=drag
    drag,M.captured=nil,false
    finished=d.hit
    buttonState(d.hit)
    if trial[d.track] and d.last then tune.commit(d.track,d.last) end
    if d.title or d.track then action('commit')
    elseif not d.moved then activate(d.hit) end
end
function M.step(mx,my,ww,wh)
    local width=screen
    layout(ww,wh)
    if screen~=width then
        if drag then M.cancel() end
        refresh()
    end
    -- 数字键和建造菜单也能修改本页数据。同步高亮、数值、撤销及保存反馈。
    if M.page=='tune' and not M.collapsed and (shownPhase~=tune.phase() or shownCount~=tune.count()
        or shownWait~=tune.delay() or shownBuild~=tune.seconds()) then refresh() end
    if not drag then return end
    updateDrag(mx,my)
    -- 只在确实采样到按下后才使用轮询兜底，防止同步状态晚到一帧。
    if player.is_key_pressed then
        if player:is_key_pressed('LEFT') then drag.wasDown=true
        elseif drag.wasDown then M.release() end
    end
end
local function press(o)
    consume()
    if not M.open or drag then return end
    finished=nil
    if edit then edit=nil;refresh() end
    layout(window())
    local mx,my=mouse()
    local x,y=localPoint(mx,my)
    if not x then return end
    if not o then
        -- 如果只有底板收到按下，仍按当前页的可见热区命中滑轨或页签。
        for i=#nodes,1,-1 do
            local hot=nodes[i]
            if hot.hotspot and hot.visible and inside(hot,x,y) then o=hot; break end
        end
    end
    if not o or not o.visible or o.disabled then finished=o; return end
    drag={hit=o,track=o.track,title=o.titleDrag,x=x,y=y,left=left,top=top}
    M.captured=true
    buttonState(o)
    if o.track or o.titleDrag then
        action('begin',o.track or 'title')
        updateDrag(mx,my)
    end
end
local function bind(n,o)
    n:set_intercepts_operations(true)
    local event=n.add_local_event or n.add_fast_event
    event(n,'鼠标-移入',function() if M.open then hoverAt(o or bg) end end)
    event(n,'鼠标-移出',function() if hover==(o or bg) then hoverAt(nil) end end)
    event(n,'右键-按下',consume)
    event(n,'左键-按下',function() press(o) end)
    event(n,'左键-抬起',M.release)
    if o then
        -- 兼容只有原生点击的按钮。按下、抬起、轮询和点击按同一次操作去重，
        -- 不借用短暂的场景防穿透时限，否则按 Esc 后迟到的点击会执行已取消的命令。
        event(n,'左键-点击',function()
            if o.titleDrag or not M.open or not o.visible or o.disabled then return end
            if drag then
                if drag.hit==o then M.release(); finished=nil end
                return
            end
            if finished==o then finished=nil; return end
            if o.track then
                -- 只有点击事件、没有按下/抬起时，以当前实际坐标处理一次完整点选。
                local x,y=localPoint(mouse())
                if inside(o,x,y) then press(o); M.release(); finished=nil end
                return
            end
            consume()
            edit=nil
            activate(o)
        end)
    end
end
local function hit(page,x,y,w,h,key)
    -- 独立热区，底图、图标和文本不吞点。保留极低非零透明度供引擎拾取。
    local o=image(page,'button',x,y,w,h,8)
    o.n:set_image_color(255,255,255,1)
    o.key,o.hotspot=key,true
    bind(o.n,o)
    return o
end
local function button(page,key,str,x,y,w,h,size)
    local o=image(page,'button',x,y,w,h,3)
    o.key,o.name,o.button=key,str,true
    o.title=text(page,str,x,y+h/2,w,size or 16,nil,true)
    bind(o.n,o)
    return o
end
local function slider(key,x,y,w,d,fw)
    image('camera','track',x,y-5,w,10)
    local fill=image('camera','fill',x,y-5,w,10,3)
    local knob=image('camera','thumb',x-d/2,y-d/2,d,d,4)
    hit('camera',x-9,y-16,w+18,32).track=key
    image('camera','field',547-fw,y-16,fw,32)
    hit('camera',547-fw,y-16,fw,32).field=key
    tracks[key]={x=x,y=y,w=w,d=d,fill=fill,knob=knob,
        value=text('camera','',547-fw,y,fw,16,nil,true)}
end
local function buildCamera()
    for _,y in ipairs({112,165,234,286,338}) do image('camera','line',181,y,364,1) end
    text('camera','视距',181,86,75,17)
    text('camera','推边',181,139,130,17)
    speedLabel=text('camera','推边速度',181,193,108,17)
    text('camera','回中时间',181,260,90,17)
    text('camera','长按 F1 跟随',181,312,182,17)
    slider('distance',268,86,202,28,64)
    slider('center_ms',276,260,182,22,68)
    edge=image('camera','switch_on',484,125,54,28)
    follow=image('camera','switch_on',484,298,54,28)
    hit('camera',477,120,70,38,'edge')
    hit('camera',477,293,70,38,'follow')
    rail=image('camera','rail',303,187,216,4)
    for i,name in ipairs({'原生','慢','中','快'}) do
        local x=303+72*(i-1)
        ticks[i]={x=x,name=name,dot=image('camera','tick',x-7,182,14,14,4),
            title=text('camera',name,x-26,212,52,14,nil,true)}
    end
    speedHit=hit('camera',280,172,263,54)
    speedHit.track='speed'
    help=text('camera','',181,367,247,15,dim)
    button('camera','defaults','恢复默认',435,348,116,38)
end
local function buildChecklist()
    for i,item in ipairs(list.items) do
        local y=80+(i-1)*48
        text('list',item[2],181,y-10,221,15)
        text('list',item[3],181,y+10,221,14,dim)
        local a=button('list','mark','通过',406,y-17,64,34,14)
        local b=button('list','mark','未通过',475,y-17,78,34,14)
        a.row,a.mark,b.row,b.mark=i,'1',i,'2'
        rows[i]={a,b}
    end
    summary=text('list','',181,358,250,15)
    text('list','再点已选项即可撤回',181,380,247,14,dim)
    button('list','reset','重置结果',435,348,116,38)
end
local function buildTools()
    text('tools','镜头与窗口',181,81,340,18)
    diagnostic=text('tools','',181,115,365,16,dim)
    display=text('tools','',181,144,365,16,dim)
    button('tools','window','切换全屏',181,169,144,38)
    button('tools','defaults','恢复镜头默认',338,169,169,38)
    text('tools','试玩快捷键',181,244,340,18)
    text('tools','F7 验收清单    F8 数量与施工时长',181,274,365,16,dim)
    text('tools','双按 F1 回中，长按 0.4 秒跟随',181,302,365,16,dim)
    text('tools','鼠标中键拖动，小地图左键定位',181,330,365,16,dim)
    text('tools','Esc 取消编辑或关闭控制台',181,358,365,16,dim)
end
local function buildTrial()
    local function scaleRow(key,name,x,y,gap)
        local row={x=x,y=y,gap=gap}
        trial[key]=row
        text('tune',name,181,y-38,220,18)
        image('tune','field',467,y-54,80,32)
        row.value=text('tune','',467,y-38,80,17,cyan,true)
        local values=tune.scale(key)
        image('tune','rail',x,y-2,(#values-1)*gap,4)
        for i,v in ipairs(values) do
            local cx=x+gap*(i-1)
            row[i]={x=cx,dot=image('tune','tick',cx-7,y-7,14,14,4),
                title=text('tune',tostring(v),cx-gap/2,y+23,gap,15,dim,true)}
        end
        hit('tune',x-gap/2,y-17,gap*#values,51).track=key
    end
    text('tune','巨蝎数量',181,68,82,17)
    countLabel=text('tune','',181,90,82,15,cyan)
    for n=1,5 do
        local b=button('tune','count',tostring(n),265+(n-1)*56,58,50,40,18)
        b.count=n
        countButtons[n]=b
    end
    for _,y in ipairs({107,208,346}) do image('tune','line',181,y,364,1) end
    scaleRow('delay','来敌等待',200,170,41)
    scaleRow('seconds','施工时长',196,264,37)
    phaseLabel=text('tune','',181,322,236,16,dim)
    go=button('tune','immediate','立即来敌',423,303,124,38)
    text('tune','点选或拖动，松开生效',181,367,240,15,dim)
    button('tune','defaults','恢复默认',435,348,116,38)
end
function M.build(owner,dispatch,getMouse,getWindow)
    player,action,mouse,window=owner,dispatch,getMouse,getWindow
    bg=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_z_order(100)
    bind(bg)
    icon('header','settings',38,25)
    text('header','试玩控制台',72,25,137,24)
    iconSaved=icon('header','check',372,25)
    feedback=text('header','',386,25,66,16,dim)
    iconFold=icon('header','collapse',477,25)
    icon('header','close',529,25)
    hit('header',1,0,450,50).titleDrag=true
    hit('header',451,0,52,50,'fold')
    hit('header',503,0,60,50,'close')
    for _,v in ipairs({{'list','验收清单',78,54,58},{'camera','镜头调试',146,121,50},
        {'tools','通用工具',203,178,50},{'tune','试玩调试',258,235,66}}) do
        local page=v[1]
        tabs[page]=image('all','selected',5,v[4],156,v[5],1)
        icon('all',page=='tune' and 'settings' or page,36,v[3])
        text('all',v[2],64,page=='list' and 74 or v[3],96,18)
        hit('all',5,v[4],156,v[5]).tab=page
    end
    progress=text('all','',64,97,92,15,dim)
    text('all','F8 调施工时长',16,284,134,16,cyan,true)
    undoIcon=icon('all','undo',33,427)
    undoLabel=text('all','撤销',56,427,84,17,dim)
    undo=hit('all',12,407,108,40,'undo')
    button('all','window','切换全屏',297,408,116,38)
    button('all','restart','重开本局  R',424,408,128,38)
    buildCamera()
    buildChecklist()
    buildTools()
    buildTrial()
end
return M
