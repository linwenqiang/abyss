-- 沙盒对象控制台。10A/10B 首页直接引用实际规则，单体改动不进入模板。
local M={open=false,folded=false}
local cfg=require 'sandbox'
local B=require 'buildings'
local slide,body,layoutH=nil,566,nil
local phase='准备中'
local store=require 'lab_store'
local images=require 'ui_images'
local owner,specs,changed,action,defaults,seq,current
local groups,byId,individual={},{},{}
local groupNames={'试玩调试 F8','镜头调试','对象规则','通用工具'}
local home={id='home',group='首页',fields={},values={}}
local objectList,buildingIndex={},1
local function section(s)
    return s==home and 1 or s.id=='world' and 4 or 3
end
-- 首页只引用已有字段，模板仅在原始对象下保存一次。
local function linkHome()
    local b=byId[cfg.kinds[buildingIndex]]
    home.build=b
    home.fields={}
    for _,pair in ipairs({{byId.wave,'count'},{byId.wave,'delay'},{b,'seconds'}}) do
        for _,f in ipairs(pair[1].fields) do
            if f[1]==pair[2] then table.insert(home.fields,f);break end
        end
    end
    assert(#home.fields==3)
    home.values=setmetatable({},{__index=function(_,k)
        return (k=='seconds' and b.values or cfg.wave)[k]
    end})
end
local scope,page,paused='all',1,false
local edit,pressed,last,hover,drag,displayed,undo
local overPanel,downSeen,pressTarget
local message,saved,blockedUntil='',nil,-1
local bg,screen,scale,left,top
local ui,nodes,rows,tabs,modes={},{},{},{},{}
local bright,dim,cyan,green,amber={242,246,250},{217,229,237},{125,231,232},{166,236,128},{255,196,130}
local refresh
local function now() return y3.game.current_game_run_time() end
local function consume() blockedUntil=now()+.09 end
local function clamp(n,a,b) return math.max(a,math.min(n,b)) end
local function fmt(n) return ('%.10g'):format(n) end
local function scoped(s) return s.group=='怪物' or s.group=='建筑' end
local function fields(s)
    return scope=='single' and individual[s] or s.fields
end
local waveNames={kind={'巨蝎','疾行虫','酸液虫','混合'},dir={'东侧','北侧','交替'}}
local function display(s,key,v)
    local names=s.id=='wave' and waveNames[key]
    if names and names[v] then return fmt(v)..' '..names[v] end
    return fmt(v)
end
local function values()
    if scope~='single' then return current.values end
    if current.single then return current.single() end
end
local function setScope(nextScope)
    scope=nextScope
    action('scope',scope)
end
local function note(str,ok) message,saved=str,ok end
local function save()
    local ok,result=store.save(specs,seq)
    if ok then seq=result else
        if log and log.info then log.info('[Lab] SAVE '..tostring(result)) end
    end
    note(ok and '模板已保存' or '保存失败 · 仅本局',ok)
end
function M.saveTemplate()
    if owner then save() end
end
local function put(s,t,k,v,mode)
    if s==home then
        s=k=='seconds' and home.build or byId.wave
        t=s.values
    end
    local old=t[k]
    if old==v then return end
    t[k]=v
    changed(s.id,k,v,old,mode)
    return true
end
local function update(t,patch,remember)
    if not t or t~=values() then note('请重新选中对象',false); return end
    local before={}
    for _,f in ipairs(current.fields) do
        local k=f[1]
        if t[k]~=nil and patch[k]~=nil and store.valid(f,patch[k])
            and (scope~='single' or f[8]~=false) then
            local old=t[k]
            if put(current,t,k,patch[k],scope) then before[k]=old end
        end
    end
    if not next(before) then note('数值未变化'); return end
    if remember then undo={target=t,before=before,spec=current,scope=scope} end
    if scope=='single' then note('仅此个体生效') else save() end
end
local function load(initial)
    local data,n,status=store.load(specs)
    if not initial and not data then
        note(status=='自动保存' and '暂无模板记录' or '读取失败 · 保留现值',false)
        return
    end
    seq=n
    if data then
        if not initial then undo=nil; page=1; setScope('all') end
        for _,s in ipairs(specs) do
            for _,f in ipairs(s.fields) do
                local k=f[1]
                if initial then s.values[k]=data[s.id][k]
                else put(s,s.values,k,data[s.id][k],'all') end
            end
        end
    end
    note(status)
end
local function selectSpec(s,mode)
    current,page,edit=s,1,nil
    if s~=home then groups[s.group].last=s end
    setScope(mode or 'all')
end
local function number(n)
    if type(n)=='number' then return n end
    if n and y3.helper then return y3.helper.tonumber(n) end
end
local function mouse()
    local x,y
    if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
        x,y=number(GameAPI.get_local_role_ui_x_per()),number(GameAPI.get_local_role_ui_y_per())
    end
    if (not x or not y) and owner.get_mouse_ui_x_percent and y3.config.sync.mouse then
        x,y=owner:get_mouse_ui_x_percent(),owner:get_mouse_ui_y_percent()
    end
    if x and y then return x*screen,(1-y)*1080 end
end
local function move(x,y)
    left=clamp(x,0,screen-564*scale)
    top=clamp(y,76,1080-310-body*scale)
    bg:set_pos(left,1080-top-body*scale)
end
local function place(o)
    local y=o.footer and o.y+body-566 or o.y
    o.n:set_ui_size(o.w*scale,o.h*scale)
    o.n:set_pos((o.x+o.w/2)*scale,(body-y-o.h/2)*scale)
    if o.size then o.n:set_font_size(math.floor(o.size*scale+.5)) end
end
local function layout()
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local width=w and h and w>0 and h>0 and w*1080/h or screen or 1920
    if width==screen and layoutH==body then return end
    local inset=left and (screen-left)/scale or 574
    screen,scale,layoutH=width,math.min(1.08,width/596),body
    bg:set_ui_size(564*scale,body*scale)
    move(width-inset*scale,top or 94)
    for _,o in ipairs(nodes) do place(o) end
end
local function inside(o)
    local x,y=mouse()
    if not x then return hover==o end
    x,y=(x-left)/scale,(y-top)/scale
    if o.footer then y=y+566-body end
    return x>=o.x and x<=o.x+o.w and y>=o.y and y<=o.y+o.h
end
function M.blocked()
    if pressed or now()<=blockedUntil then return true end
    if not M.open then return false end
    layout()
    local x,y=mouse()
    if not x then return overPanel or hover~=nil end
    return x>=left and x<=left+564*scale and y>=top and y<=top+body*scale
end
function M.typing() return edit~=nil end
function M.close()
    if not M.open then return end
    M.open,edit,pressed,drag,hover,overPanel,last=false,nil,nil,nil,nil,false,nil
    slide=nil
    bg:set_visible(false)
    consume()
end
function M.escape()
    if not M.open then return false end
    if drag or pressed or edit or slide then
        slide=nil
        if drag then move(drag.left,drag.top) end
        last,pressed,edit,drag=pressed,nil,nil,nil
        consume()
        refresh()
    else M.close() end
    return true
end
function M.paused(flag)
    paused=flag
    if M.open then refresh() end
end
local function texture(o,name)
    if name~=o.image then o.n:set_image(assert(images[name],name)); o.image=name end
end
local function label(o,str,color)
    if o.str~=str then
        o.n:set_text(str)
        o.str=str
    end
    color=color or bright
    if o.color~=color then
        o.n:set_text_color(color[1],color[2],color[3],255)
        o.color=color
    end
end
local function show(o,on)
    on=not not (on and (not M.folded or o.shared or o.compact) and (not o.compact or M.folded))
    if o.visible~=on then o.n:set_visible(on); o.visible=on end
    if o.caption then show(o.caption,on) end
end
local function node(kind,x,y,w,h,z)
    local n=bg:create_child(kind)
    n:set_anchor(.5,.5)
    n:set_z_order(z)
    n:set_intercepts_operations(false)
    n:set_visible(true)
    local o={n=n,x=x,y=y,w=w,h=h,visible=true}
    nodes[#nodes+1]=o
    return o
end
local function image(id,x,y,w,h,z)
    local o=node('图片',x,y,w,h,z or 2)
    texture(o,id)
    return o
end
local function text(str,x,y,w,size,color,center)
    -- 主字始终在按钮和命中层上方。单层文字避免小窗口缩放后黑色副本压字。
    local o=node('文本',x,y-size/2-5,w,size+10,6)
    o.n:set_text_alignment(center and '中' or '左','中')
    o.size=size
    label(o,str,color)
    return o
end
local function highlight(o)
    if not o or not o.standard then return end
    texture(o,pressed==o and 'button_down' or hover==o and 'button_hover' or 'button')
end
local function commitEdit()
    if not edit then return true end
    local f,t,v=edit.f,edit.t,tonumber(edit.raw)
    if not store.valid(f,v) then edit.invalid=true; refresh(); return false end
    edit=nil
    if t~=values() then note('对象已变化 · 请重新输入',false);refresh();return false end
    update(t,{[f[1]]=v},true)
    return true
end
local function activate(o)
    if o.commit and not commitEdit() then return end
    edit=nil
    if o.field and pressTarget~=values() then note('对象已变化 · 取消操作',false)
    else o.run() end
    refresh()
end
local function slideValue()
    local x=mouse()
    if not x then return end
    local f=slide.f
    local part=clamp(((x-left)/scale-40)/484,0,1)
    local steps=math.floor(part*(f[4]-f[3])/f[5]+.5)
    local v=part==1 and f[4] or clamp(f[3]+steps*f[5],f[3],f[4])
    if v~=slide.value then slide.value=tonumber(fmt(v));refresh() end
end
local function release()
    local o=pressed
    if not o then return end
    local moving=drag
    consume()
    last,pressed,drag=o,nil,nil
    highlight(o)
    if slide then
        slideValue()
        local s=slide
        slide=nil
        if s.value and s.t==values() and s.row.f==s.f then update(s.t,{[s.f[1]]=s.value},true) end
        refresh()
    elseif M.open and o.visible and not moving and inside(o) then
        activate(o)
    end
end
local function bind(o,run)
    o.run=run
    local n=o.n
    n:set_intercepts_operations(true)
    local event=n.add_local_event or n.add_fast_event
    event(n,'鼠标-移入',function()
        if M.open then hover=o; highlight(o) end
    end)
    event(n,'鼠标-移出',function()
        if hover==o then hover=nil; highlight(o) end
    end)
    event(n,'右键-按下',consume)
    event(n,'左键-按下',function()
        if not M.open or not o.visible then return end
        consume()
        last,pressed,downSeen,pressTarget=nil,o,false,displayed
        highlight(o)
        if o.slider and o.slider.f then
            edit=nil
            slide={row=o.slider,f=o.slider.f,t=displayed}
            slideValue()
        elseif o==ui.drag then
            local x,y=mouse()
            if x then drag={x=x,y=y,left=left,top=top} end
        end
    end)
    event(n,'左键-抬起',release)
    event(n,'左键-点击',function()
        if not M.open or not o.visible or o==ui.drag or o.slider then return end
        if pressed then
            if pressed==o then release(); last=nil end
        elseif last==o then last=nil
        else
            consume()
            pressTarget=displayed
            activate(o)
        end
    end)
    return o
end
local function hot(x,y,w,h,run)
    local o=image('button',x,y,w,h,1)
    o.n:set_image_color(255,255,255,1)
    return bind(o,run)
end
local function button(str,x,y,w,h,run,size)
    local o=image('button',x,y,w,h,3)
    o.standard=true
    o.commit=str=='出一批' or str=='出 1 只' or str=='保存' or str=='重开本局'
    o.caption=text(str,x,y+h/2,w,size or 17,bright,true)
    return bind(o,run)
end
local function fieldChange(row,d)
    local t,f=displayed,row.f
    if not t or not f or not t[f[1]] then return end
    local v=t[f[1]]
    v=d==0 and 1-v or clamp(v+d*f[5],f[3],f[4])
    update(t,{[f[1]]=tonumber(fmt(v))},true)
end
local function keypress(key)
    if not edit then return end
    local raw,f=edit.raw,edit.f
    if key=='ENTER' or key=='NUM_ENTER' then
        commitEdit()
    elseif key=='BACKSPACE' then edit.raw=raw:sub(1,-2); edit.invalid=false
    elseif #raw<10 then
        local digit=key:match('_(%d)$')
        if digit then edit.raw=raw..digit
        elseif key=='PERIOD' or key=='NUM_PERIOD' then
            if not raw:find('.',1,true) then
                edit.raw=(raw=='' and '0' or raw=='-' and '-0' or raw)..'.'
            end
        elseif raw=='' and f[3]<0 and (key=='MINUS' or key=='NUM_MINUS') then edit.raw='-' end
        edit.invalid=false
    end
    refresh()
end
local function help()
    local f
    for _,r in ipairs(rows) do
        if hover and (hover==r.minus or hover==r.plus or hover==r.box or hover==r.switch) then f=r.f end
    end
    if edit then f=edit.f end
    if slide then return '松开应用 · Esc 取消',cyan end
    if f then
        if not edit and f[3]==0 and f[4]==1 then return '点击开关 · 立即生效',cyan end
        if not edit and f[1]=='kind' then return '1 巨蝎   2 疾行虫   3 酸液虫   4 混合',dim end
        if not edit and f[1]=='dir' then return '1 东侧   2 北侧   3 交替',dim end
        local range=fmt(f[3])..' ~ '..fmt(f[4])..(f[6] or '')
        if edit then
            return (edit.invalid and '输入无效  ' or '回车确认  Esc 取消  ')..range,edit.invalid and amber or cyan
        end
        return range..'  '..(f[7] or '点数值输入'),dim
    end
    if scope=='single' then return '仅改选中对象 · 不保存到模板',amber end
    if scope=='future' then return '仅影响之后生成的同类对象',cyan end
    return '拖动滑轨或点数值输入',dim
end
refresh=function()
    if not M.open then return end
    local wave=cfg.wave
    label(ui.phase,paused and '出怪暂停' or phase,paused and amber or cyan)
    label(ui.summary,('%s %d只   等待 %g秒   %s %g秒'):format(cfg.names[cfg.types[wave.kind]],wave.count,wave.delay,home.build.name,B.instant and 0 or home.build.values.seconds))
    if M.folded then return end
    local s=current
    local t=values()
    displayed=t
    if edit and t~=edit.t then edit=nil; note('对象已变化 · 取消输入',false) end
    label(ui.status,message,saved==true and green or saved==false and amber or dim)
    for group,tab in pairs(tabs) do
        local active=group==groupNames[section(s)]
        show(tab.bg,active)
        label(tab.title,group,active and cyan or bright)
    end
    if ui.onHome~=(s==home) then
        ui.onHome=s==home
        for _,o in ipairs(nodes) do
            if o.home then show(o,s==home) elseif o.advanced then show(o,s~=home) end
        end
    end
    if s==home then
        local names={cfg.names[cfg.types[wave.kind]]..'数量','来敌等待','施工时长'}
        for i,r in ipairs(ui.simple) do
            local f=s.fields[i]
            r.f=f
            local v=slide and slide.row==r and slide.value or t[f[1]]
            local active=edit and edit.f==f
            label(r.name,names[i],bright)
            if i==3 then label(r.target,home.build.name,cyan) end
            label(r.value,active and edit.raw..'|' or (i==1 and fmt(v) or ('%.1f'):format(v))..f[6],active and (edit.invalid and amber or cyan) or bright)
            label(r.min,fmt(f[3]),dim); label(r.max,fmt(f[4]),dim)
            local part=(v-f[3])/(f[4]-f[3])
            if part~=r.part then
                r.part=part;r.fill.w=math.max(1,484*part);r.knob.x=30+484*part
                place(r.fill);place(r.knob)
            end
        end
        local canUndo=undo and undo.spec==s and undo.target==t
        label(ui.backstep,'撤销上次修改',canUndo and bright or dim)
        if edit or slide then label(ui.status,edit and (edit.invalid and '输入无效' or '回车确认 · Esc 取消') or '松开应用 · Esc 取消',edit and edit.invalid and amber or cyan)
        elseif B.instant then label(ui.status,'瞬间施工已开启',amber) end
        return
    end
    local group=s.id=='world' and groups[s.group] or objectList
    local many=#group>1
    show(ui.back,many)
    show(ui.forward,many)
    label(ui.object,s.id=='world' and '本局设置' or s.name,cyan)
    local pages=math.max(1,math.ceil(#fields(s)/3))
    for _,o in ipairs({ui.prev,ui.next,ui.pages}) do show(o,pages>1) end
    label(ui.pages,page..' / '..pages)
    for mode,o in pairs(modes) do
        show(o,scoped(s) and (mode~='single' or #individual[s]>0))
        local active=scope==mode
        if o.active~=active then
            o.active=active
            if active then o.n:set_image_color(113,236,237,255)
            else o.n:set_image_color(255,255,255,255) end
        end
        label(o.caption,o.name,active and cyan or bright)
    end
    show(ui.desc,not scoped(s))
    label(ui.desc,s.id=='wave' and '波次 · 场上最多 24 只' or s.id=='world' and '调整后自动保存' or '调整当前模板',dim)
    local count=0
    for i,r in ipairs(rows) do
        local f=fields(s)[(page-1)*3+i]
        local v=f and t and t[f[1]]
        local allow=f and v~=nil and (scope~='single' or f[8]~=false)
        local toggle=allow and f[3]==0 and f[4]==1 and f[5]==1
        r.f=allow and f or nil
        show(r.name,allow)
        show(r.line,allow and toggle)
        show(r.switch,toggle)
        for _,o in ipairs({r.minus,r.plus,r.box,r.value,r.unit,r.rail,r.fill,r.knob,r.hit,r.min,r.max}) do show(o,allow and not toggle) end
        if allow then
            count=count+1
            label(r.name,f[2])
            if toggle then texture(r.switch,v==1 and 'switch_on' or 'switch_off')
            else
                if slide and slide.row==r then v=slide.value or v end
                local part=clamp((v-f[3])/(f[4]-f[3]),0,1)
                if part~=r.part then
                    r.part=part
                    r.fill.w=math.max(1,484*part)
                    r.knob.x=30+484*part
                    place(r.fill);place(r.knob)
                end
                label(r.min,fmt(f[3]))
                label(r.max,fmt(f[4]))
                local active=edit and edit.f==f
                local value=active and (edit.raw..'|') or display(s,f[1],v)
                -- 最长十位输入外加光标。仅长数字缩小，中文枚举保持原字号。
                local size=#value>8 and not value:find(' ') and 15 or 18
                if r.value.size~=size then
                    r.value.size=size
                    r.value.n:set_font_size(math.floor(size*scale+.5))
                end
                label(r.value,value,active and (edit.invalid and amber or cyan) or bright)
                label(r.unit,f[6] or '',dim)
            end
        end
    end
    show(ui.empty,count==0)
    label(ui.empty,not t and ('请先在场上选中'..s.name) or '此页没有可调参数',amber)
    label(ui.help,help())
    label(ui.pause.caption,paused and '恢复出怪' or '暂停出怪',paused and cyan or bright)
    show(ui.undo,undo and undo.spec==s and undo.scope==scope and undo.target==t)
    show(ui.defaults,count>0)
    show(ui.save,scope~='single')
    show(ui.load,scope~='single')
end
local function quick(k)
    return function()
        local state=action(k,current.id)
        if k=='pause' and type(state)=='boolean' then paused=state end
    end
end
local function build()
    bg=y3.ui.get_ui(owner,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_z_order(110)
    bg:set_image(images.panel)
    bg:set_image_color(207,255,211,174)
    bg:set_intercepts_operations(true)
    local event=bg.add_local_event or bg.add_fast_event
    event(bg,'鼠标-移入',function() overPanel=true end)
    event(bg,'鼠标-移出',function() overPanel=false end)
    event(bg,'左键-按下',function()
        consume()
        if edit and not pressed then edit=nil; refresh() end
    end)
    event(bg,'右键-按下',consume)
    event(bg,'左键-抬起',release)
    image('icon_settings',21,10,31,31)
    ui.title=text('试玩控制台',65,26,140,25)
    ui.status=text('',206,25,240,18,dim,true)
    ui.summary=text('',59,25,390,18,bright,true)
    ui.summary.compact=true
    ui.drag=hot(2,0,446,49,function() end)
    ui.fold=image('icon_collapse',459,9,32,32)
    local foldHit=hot(449,0,52,49,function() M.fold(not M.folded) end)
    foldHit.commit=true
    image('icon_close',513,9,32,32)
    hot(501,0,61,49,M.close)
    for _,o in ipairs(nodes) do if o~=ui.status and o~=ui.title then o.shared=true end end
    local icons={'icon_settings','icon_camera','icon_list','icon_tools'}
    for i,name in ipairs(groupNames) do
        local x=9+(i-1)*137
        image(icons[i],x+3,64,23,23)
        local tab={bg=image('fill',x+3,97,130,4),title=text(name,x+27,75,107,19,bright,true)}
        tab.bg.n:set_image_color(66,255,191,255)
        tabs[name]=tab
        hot(x,51,137,50,function()
            if i==2 then M.close();action('camera',current.id)
            elseif i==1 then selectSpec(home)
            elseif i==4 then selectSpec(byId.world)
            else
                local selected=cfg.selected
                local target=selected and selected.valid() and byId[selected.id] or byId.hero
                selectSpec(target,scoped(target) and #individual[target]>0 and target.single() and 'single' or 'all')
            end
        end)
    end
    image('line',18,102,528,1)
    image('line',18,509,528,1)
    local start=#nodes
    ui.simple={}
    for i=1,3 do
        local y=140+(i-1)*109
        local r={}
        ui.simple[i]=r
        r.name=text('',36,y,345,22)
        r.value=text('',370,y,160,22,bright,true)
        r.value.n:set_text_alignment('右','中')
        r.box=hot(370,y-19,172,38,function() edit={f=r.f,t=displayed,raw=''} end)
        r.box.field=true
        r.rail=image('fill',40,y+33,484,3)
        r.rail.n:set_image_color(230,255,244,162)
        r.fill=image('fill',40,y+31,484,7,3)
        r.knob=image('thumb',30,y+24,20,20,4)
        r.fill.n:set_image_color(76,255,192,255)
        r.knob.n:set_image_color(96,255,213,255)
        r.hit=hot(27,y+18,510,34,function() end)
        r.hit.slider=r
        r.min=text('',37,y+61,68,17,dim)
        r.max=text('',456,y+61,70,17,dim)
        r.max.n:set_text_alignment('右','中')
        if i==3 then
            r.target=text('',166,y,110,20,cyan,true)
            for _,d in ipairs({-1,1}) do
                local x=d<0 and 130 or 276
                text(d<0 and '‹' or '›',x,y,36,25,cyan,true)
                hot(x,y-18,36,36,function()
                    buildingIndex=(buildingIndex-1+d)%#cfg.kinds+1
                    linkHome()
                end)
            end
        end
    end
    image('icon_undo',30,461,25,25)
    ui.backstep=text('',63,474,208,20)
    hot(18,448,248,49,function()
        if undo and undo.spec==home and undo.target==displayed then
            local old=undo;undo=nil;update(old.target,old.before,false)
        else note('暂无可撤销修改') end
    end)
    text('恢复本页默认',361,474,176,20,bright,true)
    hot(348,448,202,49,function()
        update(displayed,{count=defaults.wave.count,delay=defaults.wave.delay,seconds=defaults[home.build.id].seconds},true)
    end)
    for i=start+1,#nodes do nodes[i].home=true end
    start=#nodes
    local function cycle(delta)
        local g=objectList
        for i,s in ipairs(g) do
            if s==current then selectSpec(g[(i-1+delta)%#g+1]); return end
        end
    end
    ui.back=button('<',19,100,38,32,function() cycle(-1) end,18)
    ui.object=text('',65,116,265,21,cyan)
    ui.forward=button('>',341,100,38,32,function() cycle(1) end,18)
    local function turn(delta)
        page=(page-1+delta)%math.ceil(#fields(current)/3)+1
    end
    ui.prev=button('<',406,100,38,32,function() turn(-1) end,18)
    ui.pages=text('',444,116,62,18,dim,true)
    ui.next=button('>',506,100,38,32,function() turn(1) end,18)
    ui.desc=text('调整后自动保存',25,153,514,17,dim,true)
    for i,v in ipairs({{'all','同类全部'},{'single','选中个体'},{'future','仅新生成'}}) do
        local b=button(v[2],13+181*(i-1),137,174,32,function() page=1; setScope(v[1]) end,18)
        b.name=v[2]
        modes[v[1]]=b
    end
    for i=1,3 do
        local y=190+(i-1)*78
        local r={}
        rows[i]=r
        r.name=text('',30,y,260,20)
        r.line=image('line',30,y+27,504,1)
        r.minus=button('−',310,y-16,36,32,function() fieldChange(r,-1) end,19)
        r.plus=button('+',458,y-16,36,32,function() fieldChange(r,1) end,19)
        r.box=bind(image('field',350,y-16,104,32),function()
            if r.f then edit={f=r.f,t=displayed,raw=''} end
        end)
        r.value=text('',350,y,104,18,bright,true)
        r.unit=text('',497,y,65,15,dim,true)
        r.switch=bind(image('switch_off',470,y-12,60,31),function() fieldChange(r,0) end)
        r.rail=image('track',40,y+22,484,6)
        r.fill=image('fill',40,y+22,484,6,3)
        r.knob=image('thumb',30,y+15,20,20,4)
        r.fill.n:set_image_color(72,255,197,255)
        r.knob.n:set_image_color(90,255,211,255)
        r.hit=hot(29,y+14,506,27,function() end)
        r.hit.slider=r
        r.min=text('',12,y+44,55,15,dim,true)
        r.max=text('',484,y+44,72,15,dim,true)
        r.minus.field,r.plus.field,r.box.field,r.switch.field=true,true,true,true
    end
    ui.help=text('',14,411,536,16,dim,true)
    ui.empty=text('',30,285,504,18,amber,true)
    button('出 1 只',9,429,87,36,quick('one'),17)
    button('出一批',101,429,94,36,quick('spawn'),17)
    button('清怪',200,429,88,36,quick('clear'),17)
    button('+10 木',293,429,102,36,quick('wood'),17)
    ui.pause=button('',400,429,155,36,quick('pause'),17)
    ui.undo=button('撤销上次',10,473,135,36,function()
        local old=undo
        undo=nil
        if old then update(old.target,old.before,false) end
    end)
    ui.save=button('保存',150,473,120,36,save)
    ui.load=button('重读全部',275,473,131,36,function() load(false) end)
    ui.defaults=button('本项默认',411,473,144,36,function()
        update(displayed,defaults[current.id],true)
    end)
    ui.defaults.field=true
    for i=start+1,#nodes do nodes[i].advanced=true end
    local base=#nodes
    button('重开本局',15,518,156,40,quick('reset'),19)
    ui.phase=text('',174,538,205,19,cyan,true)
    local go=button('立即来敌',381,518,168,40,quick('immediate'),19)
    go.commit=true
    go.n:set_image_color(75,255,188,255)
    go.caption.n:set_text_color(143,255,216,255)
    for i=base+1,#nodes do nodes[i].shared=true;nodes[i].footer=true end
end
function M.phase(name) phase=name end
function M.fold(flag)
    if not bg then return end
    M.folded=not not flag
    body=M.folded and 112 or 566
    texture(ui.fold,M.folded and 'icon_expand' or 'icon_collapse')
    bg:set_image(M.folded and images.header or images.panel)
    layout()
    ui.onHome=nil
    for _,o in ipairs(nodes) do show(o,true) end
    refresh()
end
function M.toggle(id)
    if M.open and (not id or id==current.id) then M.close(); return end
    if not bg then build() end
    local target=byId[id] or home
    if target and M.open then M.close() end
    if target then
        local single=scoped(target) and #individual[target]>0 and target.single and target.single()
        selectSpec(target,single and 'single' or 'all')
    end
    M.open=true
    M.fold(false)
    bg:set_visible(true)
end
function M.init(player,list,change,dispatch)
    if owner then return end
    owner,specs,changed,action=player,list,change,dispatch
    for _,s in ipairs(specs) do
        local list={}
        individual[s]=list
        for _,f in ipairs(s.fields) do
            if f[8]~=false then list[#list+1]=f end
        end
        local g=groups[s.group] or {}
        g[#g+1]=s
        groups[s.group],byId[s.id]=g,s
    end
    for _,s in ipairs(specs) do if s.id~='world' then table.insert(objectList,s) end end
    linkHome()
    current=home
    defaults=store.snapshot(specs)
    load(true)
    local function mine(d) return d.player and d.player:get_id()==owner:get_id() end
    local function key(k)
        y3.game:event('键盘-按下',k,function(_,d)
            if edit and mine(d) then keypress(k) end
        end)
    end
    for i=0,9 do key('KEY_'..i); key('NUM_'..i) end
    for _,k in ipairs({'ENTER','NUM_ENTER','BACKSPACE','MINUS','NUM_MINUS','PERIOD','NUM_PERIOD'}) do key(k) end
    local prefix=y3.sync.isSingleMode() and GameAPI.get_local_player_camera_focus and '本地-' or ''
    y3.game:event(prefix..'鼠标-抬起','LEFT',function(_,d)
        if pressed and mine(d) then release() end
    end)
    local tick=0
    y3.timer.loop(.032,function()
        if not M.open then return end
        layout()
        if slide then slideValue() end
        if drag then
            local x,y=mouse()
            if x then move(drag.left+x-drag.x,drag.top+y-drag.y) end
        end
        if pressed and owner.is_key_pressed then
            if owner:is_key_pressed('LEFT') then downSeen=true
            elseif downSeen then release() end
        end
        tick=tick+1
        if tick%5==0 then refresh() end
    end,'Sandbox panel')
end
return M
