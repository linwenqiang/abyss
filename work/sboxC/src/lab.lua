-- 沙盒对象控制台。复用 04 的分层、命中坐标及本地事件，单体改动不进入模板。
local M={open=false}
local store=require 'lab_store'
local images=require 'ui_images'
local owner,specs,changed,action,defaults,seq,current
local groups,byId,individual={},{},{}
local groupNames={'全局','英雄','怪物','建筑','资源','波次','镜头'}
local scope,page,paused='all',1,false
local edit,pressed,last,hover,drag,displayed,undo
local overPanel,downSeen,pressTarget
local message,saved,blockedUntil='',nil,-1
local bg,screen,scale,left,top
local ui,nodes,rows,tabs,modes={},{},{},{},{}
local bright,dim,cyan,green,amber={242,246,250},{189,202,211},{125,231,232},{166,236,128},{255,196,130}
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
    groups[s.group].last=s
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
    top=clamp(y,60*scale,1080-272-456*scale)
    bg:set_pos(left,1080-top-456*scale)
end
local function layout()
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    local width=w and h and w>0 and h>0 and w*1080/h or screen or 1920
    if width==screen then return end
    local x,y=left and left/scale or 16,top and top/scale or 80
    screen,scale=width,math.min(1.385,width/596)
    bg:set_ui_size(564*scale,456*scale)
    move(x*scale,y*scale)
    for _,o in ipairs(nodes) do
        o.n:set_ui_size(o.w*scale,o.h*scale)
        o.n:set_pos((o.x+o.w/2)*scale,(456-o.y-o.h/2)*scale)
        if o.size then o.n:set_font_size(math.floor(o.size*scale+.5)) end
    end
end
local function inside(o)
    local x,y=mouse()
    if not x then return hover==o end
    x,y=(x-left)/scale,(y-top)/scale
    return x>=o.x and x<=o.x+o.w and y>=o.y and y<=o.y+o.h
end
function M.blocked()
    if pressed or now()<=blockedUntil then return true end
    if not M.open then return false end
    layout()
    local x,y=mouse()
    if not x then return overPanel or hover~=nil end
    return x>=left and x<=left+564*scale and y>=top and y<=top+456*scale
end
function M.typing() return edit~=nil end
function M.close()
    if not M.open then return end
    M.open,edit,pressed,drag,hover,overPanel=false,nil,nil,nil,nil,false
    bg:set_visible(false)
    consume()
end
function M.escape()
    if not M.open then return false end
    if drag or pressed or edit then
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
        o.shadow.n:set_text(str)
        o.str=str
    end
    color=color or bright
    if o.color~=color then
        o.n:set_text_color(color[1],color[2],color[3],255)
        o.color=color
    end
end
local function show(o,on)
    on=not not on
    if o.visible~=on then o.n:set_visible(on); o.visible=on end
    if o.caption then show(o.caption,on) end
    if o.shadow then show(o.shadow,on) end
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
    local o=node('文本',x,y-size/2-4,w,size+8,5)
    local shadow=node('文本',x+1,y-size/2-3,w,size+8,4)
    shadow.n:set_text_color(0,0,0,183)
    shadow.n:set_text_alignment(center and '中' or '左','中')
    o.shadow,shadow.size=shadow,size
    o.n:set_text_alignment(center and '中' or '左','中')
    o.size=size
    label(o,str,color)
    return o
end
local function highlight(o)
    if not o or not o.standard then return end
    texture(o,pressed==o and 'button_down' or hover==o and 'button_hover' or 'button')
end
local function release()
    local o=pressed
    if not o then return end
    local moving=drag
    consume()
    last,pressed,drag=o,nil,nil
    highlight(o)
    if M.open and o.visible and not moving and inside(o) then
        edit=nil
        if o.field and pressTarget~=values() then note('对象已变化 · 取消操作',false)
        else o.run() end
        refresh()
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
        if o==ui.drag then
            local x,y=mouse()
            if x then drag={x=x,y=y,left=left,top=top} end
        end
    end)
    event(n,'左键-抬起',release)
    event(n,'左键-点击',function()
        if not M.open or not o.visible or o==ui.drag then return end
        if pressed then
            if pressed==o then release(); last=nil end
        elseif last==o then last=nil
        else
            consume()
            edit=nil
            o.run()
            refresh()
        end
    end)
    return o
end
local function hot(x,y,w,h,run)
    local o=image('button',x,y,w,h,8)
    o.n:set_image_color(255,255,255,1)
    return bind(o,run)
end
local function button(str,x,y,w,h,run,size)
    local o=image('button',x,y,w,h,3)
    o.standard=true
    o.caption=text(str,x,y+h/2,w,size or 15,bright,true)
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
        local v,t=tonumber(raw),edit.t
        if not store.valid(f,v) then edit.invalid=true
        else edit=nil; update(t,{[f[1]]=v},true) end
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
    if f then
        local range=fmt(f[3])..' ~ '..fmt(f[4])..(f[6] or '')
        if edit then
            return (edit.invalid and '超出范围或格式错误  ' or '回车确认 · Esc 取消  ')..range,edit.invalid and amber or cyan
        end
        return range..'  '..(f[7] or '点数值输入'),dim
    end
    if scope=='single' then return '仅改选中对象 · 不保存到模板',amber end
    if scope=='future' then return '仅影响之后生成的同类对象',cyan end
    return '点数值精确输入 · 拖动标题移位',dim
end
refresh=function()
    if not M.open then return end
    local s=current
    local t=values()
    displayed=t
    if edit and t~=edit.t then edit=nil; note('对象已变化 · 取消输入',false) end
    label(ui.status,message,saved==true and green or saved==false and amber or dim)
    for group,tab in pairs(tabs) do
        local active=group==s.group
        show(tab.bg,active)
        label(tab.title,group,active and cyan or bright)
    end
    local group=groups[s.group]
    local many=#group>1
    show(ui.back,many)
    show(ui.forward,many)
    label(ui.object,s.name,cyan)
    local pages=math.max(1,math.ceil(#fields(s)/5))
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
    local count=0
    for i,r in ipairs(rows) do
        local f=fields(s)[(page-1)*5+i]
        local v=f and t and t[f[1]]
        local allow=f and v~=nil and (scope~='single' or f[8]~=false)
        local toggle=allow and f[3]==0 and f[4]==1 and f[5]==1
        r.f=allow and f or nil
        show(r.name,allow)
        show(r.line,allow)
        show(r.switch,toggle)
        for _,o in ipairs({r.minus,r.plus,r.box,r.value,r.unit}) do show(o,allow and not toggle) end
        if allow then
            count=count+1
            label(r.name,f[2])
            if toggle then texture(r.switch,v==1 and 'switch_on' or 'switch_off')
            else
                local active=edit and edit.f==f
                label(r.value,active and (edit.raw..'|') or display(s,f[1],v),active and cyan or bright)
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
    image('icon_settings',22,9,32,32)
    text('沙盒调参  F8',68,25,195,23)
    ui.status=text('',261,25,232,16,dim,true)
    ui.drag=hot(2,0,497,49,function() end)
    image('icon_close',513,9,32,32)
    hot(501,0,61,49,M.close)
    for i,name in ipairs(groupNames) do
        local y=56+(i-1)*48
        local tab={bg=image('selected',5,y,156,46),title=text(name,65,y+23,91,18)}
        tabs[name]=tab
        image(name=='镜头' and 'icon_camera' or 'tick',name=='镜头' and 20 or 29,
            y+(name=='镜头' and 7 or 16),name=='镜头' and 32 or 14,name=='镜头' and 32 or 14)
        hot(5,y,156,46,function()
            if name=='镜头' then M.close(); action('camera',current.id); return end
            local g=groups[name]
            if g then selectSpec(g.last or g[1]) end
        end)
    end
    local function cycle(delta)
        local g=groups[current.group]
        for i,s in ipairs(g) do
            if s==current then selectSpec(g[(i-1+delta)%#g+1]); return end
        end
    end
    ui.back=button('<',179,57,34,32,function() cycle(-1) end,18)
    ui.object=text('',214,73,153,18,cyan,true)
    ui.forward=button('>',367,57,34,32,function() cycle(1) end,18)
    local function turn(delta)
        page=(page-1+delta)%math.ceil(#fields(current)/5)+1
    end
    ui.prev=button('<',410,57,34,32,function() turn(-1) end,18)
    ui.pages=text('',444,73,68,15,dim,true)
    ui.next=button('>',513,57,34,32,function() turn(1) end,18)
    ui.desc=text('修改后即时应用并自动保存',181,111,364,15,dim)
    for i,v in ipairs({{'all','同类全部'},{'single','选中个体'},{'future','仅新生成'}}) do
        local b=button(v[2],179+124*(i-1),95,119,32,function() page=1; setScope(v[1]) end)
        b.name=v[2]
        modes[v[1]]=b
    end
    for i=1,5 do
        local y=150+(i-1)*40
        local r={}
        rows[i]=r
        r.name=text('',181,y,125,16)
        r.line=image('line',181,y+19,364,1)
        r.minus=button('−',310,y-16,36,32,function() fieldChange(r,-1) end,19)
        r.plus=button('+',458,y-16,36,32,function() fieldChange(r,1) end,19)
        r.box=bind(image('field',350,y-16,104,32),function()
            if r.f then edit={f=r.f,t=displayed,raw=''} end
        end)
        r.value=text('',350,y,104,15,bright,true)
        r.unit=text('',499,y,54,14,dim)
        r.switch=bind(image('switch_off',482,y-14,54,28),function() fieldChange(r,0) end)
        r.minus.field,r.plus.field,r.box.field,r.switch.field=true,true,true,true
    end
    ui.help=text('',179,341,372,14,dim)
    ui.empty=text('',179,218,369,17,amber,true)
    button('生成1只',177,355,72,36,quick('one'),14)
    button('生成一批',252,355,75,36,quick('spawn'),14)
    button('清怪',330,355,52,36,quick('clear'),14)
    button('+10 木',385,355,73,36,quick('wood'),14)
    ui.pause=button('',461,355,88,36,quick('pause'),14)
    ui.undo=button('撤销上次',13,407,129,38,function()
        local old=undo
        undo=nil
        if old then update(old.target,old.before,false) end
    end)
    ui.save=button('保存',175,407,65,38,save)
    ui.load=button('重读全部',243,407,94,38,function() load(false) end)
    ui.defaults=button('本项默认',340,407,100,38,function()
        update(displayed,defaults[current.id],true)
    end)
    ui.defaults.field=true
    button('重开本局',443,407,107,38,quick('reset'))
end
function M.toggle(id)
    if M.open and (not id or id==current.id) then M.close(); return end
    if not bg then build() end
    local target=id and byId[id]
    if target then
        local single=scoped(target) and #individual[target]>0 and target.single and target.single()
        selectSpec(target,single and 'single' or 'all')
    end
    M.open=true
    layout()
    refresh()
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
    current=specs[1]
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
