-- Single F8 surface. Layout coordinates are shared by drawing and hit testing.
local M={open=false,folded=false}
local cfg=require 'sandbox'
local B=require 'buildings'
local store=require 'lab_store'
local rules=require 'rules'
local camera=require 'camera02'
local images=require 'ui_images'
local owner,action
local byId,objects={},{}
local ui,nodes={},{}
local bg,screen,scale,left,top,layoutH
local body=566
local phase,paused,blockedUntil='准备中',false,-1
local edit,pressed,drag,slide,last,hover,overPanel,downSeen
local refresh,focus,confirm,menu,tab,sub,scope,offset
local building='wall'
local slotInfo,menuPage={},0
local bright,dim,cyan,green,amber={246,250,248},{196,218,210},{104,255,210},{170,245,148},{255,197,122}
local function now() return y3.game.current_game_run_time() end
local function consume() blockedUntil=now()+.09 end
local function clamp(v,a,b) return math.max(a,math.min(v,b)) end
local function fmt(v) return ('%.7g'):format(v) end
local function selected()
    local s=cfg.selected
    if s and s.valid() then return s end
end
local function navigate(t,id)
    local pick=selected()
    if id=='slots' then slotInfo={} end
    tab,sub,scope,offset,menu,confirm=t,id,'all',0,nil,nil
    if t==2 then
        focus=pick
        local s=byId[id]
        if pick and pick.id==id and s.hasIndividual then scope='single' end
    end
end
local function choose(t)
    local defaults={'home',(selected() or {}).id or 'hero','camera','world'}
    navigate(t,defaults[t])
end
local function apply(r,v)
    if r.camera then
        local ok,saved=camera.setOption(r.f[1],v)
        rules.note(not ok and '不支持该设置' or saved and '镜头已保存' or '仅本次镜头',ok and saved)
    elseif r.visual then cfg[r.f[1]]=v==1;rules.note('仅本次显示')
    else r.new=v;rules.edit({r}) end
end
function M.phase(v) phase=v end
function M.captured() return pressed~=nil or menu~=nil end
function M.saveTemplate() rules.saveTemplate() end
function M.quantity(n)
    local s=byId.wave
    rules.edit({{s=s,t=s.values,f=s.keys.count,new=n,scope='all'}})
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
function M.resume()
    if M.frozen then
        local ok=pcall(GameAPI.api_soft_resume_game)
        if not ok then rules.note('恢复失败，请重试',false);return false end
        M.frozen=false
    end
    return true
end
function M.close()
    if not M.open or not M.resume() then return end
    camera.setPanelDrag(false)
    menu,confirm=nil,nil
    M.open,edit,pressed,drag,hover,overPanel,last=false,nil,nil,nil,nil,false,nil
    slide=nil
    bg:set_visible(false)
    consume()
end
function M.escape()
    if not M.open then return false end
    if drag or pressed or edit or slide then
        camera.setPanelDrag(false)
        slide=nil
        if drag then move(drag.left,drag.top) end
        last,pressed,edit,drag=pressed,nil,nil,nil
        consume()
        refresh()
    elseif scope=='expired' then M.close()
    elseif menu or confirm then menu,confirm=nil,nil;refresh()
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
    on=not not on
    if o.visible~=on then o.n:set_visible(on);o.visible=on end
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
local function activate(o)
    if confirm and o.confirmId~=confirm then confirm=nil end
    if edit and not o.cancel then
        local v=tonumber(edit.raw)
        if not store.valid(edit.r.f,v) then edit.invalid=true;refresh();return end
        local r=edit.r
        if r.camera and r.f[1]=='center_ms' and v%50~=0 then edit.invalid=true;refresh();return end
        edit=nil
        apply(r,v)
    end
    edit=nil
    if o.run then o.run() end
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
    if slide or moving then camera.setPanelDrag(false) end
    highlight(o)
    if slide then
        slideValue()
        local s=slide
        slide=nil
        if s.value then apply(s.row,s.value) end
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
        last,pressed,downSeen=nil,o,false
        highlight(o)
        if o.slider and o.slider.f then
            edit,confirm=nil,nil
            slide={row=o.slider,f=o.slider.f}
            camera.setPanelDrag(true,M.escape)
            slideValue()
        elseif o==ui.drag then
            local x,y=mouse()
            if x then camera.setPanelDrag(true,M.escape);drag={x=x,y=y,left=left,top=top} end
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
    o.caption=text(str,x,y+h/2,w,size or 17,bright,true)
    return bind(o,run)
end
local function keypress(key)
    if not edit then return end
    local raw,f=edit.raw,edit.r.f
    if key=='ENTER' or key=='NUM_ENTER' then
        activate({})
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
-- Reuse by logical slot. No nodes are created per unit, per frame or per preset.
local pool,stamp={},0
local function draw(key,str,x,y,w,size,color,align)
    local o=pool[key]
    if not o then
        o=text('',x,y,w,size,color,true)
        pool[key]=o
        o.n:set_text_alignment(align or '中','中')
        place(o)
    end
    o.stamp=stamp
    show(o,true);label(o,str,color)
    return o
end
local function pic(key,id,x,y,w,h,z)
    local o=pool[key]
    if not o then
        o=image(id,x,y,w,h,z)
        pool[key]=o
        place(o)
    else texture(o,id) end
    if o.x~=x or o.y~=y or o.w~=w or o.h~=h then
        o.x,o.y,o.w,o.h=x,y,w,h;place(o)
    end
    o.stamp=stamp;show(o,true)
    return o
end
local function zone(key,x,y,w,h,fn,slider)
    local o=pool[key]
    if not o then
        o=hot(x,y,w,h,fn);pool[key]=o;place(o)
    elseif o.x~=x or o.y~=y or o.w~=w or o.h~=h then
        o.x,o.y,o.w,o.h=x,y,w,h;place(o)
    end
    o.stamp,o.run,o.slider=stamp,fn,slider
    show(o,true)
    return o
end
local function option(key,str,x,y,w,active,fn)
    local o=zone(key,x,y-19,w,38,fn)
    o.confirmId=key
    local a=active or pressed==o
    if key:find('^quick') or key:find('^select') or key=='freeze' or key:find('^存入') or key:find('^载入') then
        local id=pressed==o and 'button_down' or hover==o and 'button_hover' or 'button'
        local surface=pic(key..'surface',id,x+6,y-20,w-12,40,2)
        if surface.tint~=id then surface.n:set_image_color(199,243,219,195);surface.tint=id end
    end
    if a or hover==o then
        local line=pic(key..'bg','fill',x+5,y+17,w-10,3,3)
        if line.lit~=active then line.n:set_image_color(65,255,181,active and 255 or 120);line.lit=active end
    end
    draw(key..'txt',str,x,y,w,19,a and cyan or hover==o and bright or dim)
    return o
end
local function runOnce(id,fn)
    if confirm==id then confirm=nil;fn()
    else confirm=id end
end
local function row(s,f,mode)
    return {s=s,f=f,scope=mode or 'all',t=mode=='single' and s.single() or s.values}
end
local function fields()
    local rows={}
    local function add(id,key)
        local s=byId[id];rows[#rows+1]=row(s,s.keys[key])
    end
    if sub=='home' then
        add('wave','count');add('wave','delay');add(building,'seconds')
    elseif tab==3 then
        local a=camera.snapshot()
        local lo,hi=camera.limits()
        local set=sub=='camera' and {
            {'distance','镜头视距',lo,hi,1,''},{'edge','边缘移动',0,1,1,''},{'speed','移动速度',0,3,1,''}
        } or {{'follow','长按 F1 跟随',0,1,1,''},{'center_ms','回中时间',0,600,50,' ms'}}
        for _,f in ipairs(set) do rows[#rows+1]={t=a,f=f,camera=true} end
        if sub=='display' then
            local values={showRange=cfg.showRange==false and 0 or 1,guides=cfg.guides and 1 or 0,route=cfg.route and 1 or 0}
            for _,item in ipairs({{'showRange','选中敌人攻击范围'},{'guides','占地与怪物间距'},{'route','移动引导线'}}) do
                rows[#rows+1]={t=values,f={item[1],item[2],0,1,1,''},visual=true}
            end
        end
    elseif byId[sub] then
        local s=byId[sub]
        if scope=='single' and not s.single() then return rows end
        for _,f in ipairs(s.fields) do
            if scope~='single' or f[8]~=false then rows[#rows+1]=row(s,f,scope) end
        end
    end
    return rows
end
local function scroll(d)
    if edit or pressed or menu or M.folded or sub=='quick' or sub=='slots' then return end
    offset=clamp(offset+d,0,math.max(0,#fields()-3));refresh()
end
local enums={kind={'巨蝎','疾行虫','酸液虫','混合'},dir={'东侧','北侧','交替'}}
local function tinted(key,id,x,y,w,h,z,r,g,b,a)
    assert(a and z<=6,'missing tint or z')
    local o=pic(key,id,x,y,w,h,z)
    if not o.tinted then o.n:set_image_color(r,g,b,a);o.tinted=true end
end
local function renderRow(i,r)
    local f,t=r.f,r.t
    local key=f[1]
    local unit=f[6] or ''
    local k='row'..i
    local y=190+(i-1)*88
    local value=t[key]
    local active=edit and edit.r.f[1]==key and edit.r.s==r.s
    local v=slide and slide.f[1]==key and slide.value or value
    local name=f[2]
    if sub=='home' and i==1 then name=cfg.names[cfg.types[cfg.wave.kind]]..'数量'
    elseif key=='delay' then name='来敌等待' end
    draw(k..'name',name,32,y,236,21,bright,'左')
    if sub=='home' and i==3 then
        pic('buildExpand','icon_expand',268,y-10,21,21)
        option('construction',byId[building].name,149,y,142,true,function() menu='building';menuPage=0 end)
    end
    local choices=enums[key]
    if r.camera and key=='speed' then
        if t.edge~=1 then draw(k..'off','先开启边缘移动',270,y,260,18,dim,'右');return end
        choices={'原生','慢','中','快'}
    end
    if choices then
        for j,title in ipairs(choices) do
            local n=j+f[3]-1
            option(k..'enum'..#choices..j,title,24+(j-1)*516/#choices,y+39,516/#choices,v==n,function() apply(r,n) end)
        end
        return
    end
    local base=r.s and rules.default(r.s,f)
    if f[3]==0 and f[4]==1 and f[5]==1 then
        pic(k..'switch',v==1 and 'switch_on' or 'switch_off',463,y-14,63,32)
        zone(k..'toggle',423,y-19,113,38,function() apply(r,1-value) end)
        draw(k..'flag',v==1 and '已启用' or '已关闭',310,y,132,18,v==1 and cyan or dim)
        pic(k..'line','line',30,y+44,500,2)
    else
        local valueText=active and edit.raw..'|' or fmt(v)..unit
        draw(k..'value',valueText,348,y,180,21,active and (edit.invalid and amber or cyan) or bright,'右')
        zone(k..'input',348,y-18,188,36,function() edit={r=r,raw=''} end)
        local ratio=clamp((v-f[3])/math.max(.0001,f[4]-f[3]),0,1)
        tinted(k..'track','fill',40,y+27,484,3,2,208,252,233,168)
        tinted(k..'fill','fill',40,y+25,math.max(1,ratio*484),7,3,51,255,195,255)
        tinted(k..'knob','thumb',30+ratio*484,y+18,21,21,4,113,255,226,255)
        zone(k..'slide',24,y+18,516,25,nil,r)
        draw(k..'low',fmt(f[3]),34,y+50,90,16,dim,'左')
        draw(k..'high',fmt(f[4]),430,y+50,98,16,dim,'右')
    end
    if base and math.abs(base-value)>1e-6 then
        local str='还原 '..fmt(base)
        local reset=zone(k..'reset',142,y+36,275,28,function() rules.edit({r},true) end)
        draw(k..'restore',str,142,y+50,275,16,hover==reset and bright or cyan)
    end
end
local function pickMenu()
    local isBuild=menu=='building'
    draw('choose',isBuild and '选择施工时长对应的建筑' or '选择调试对象',25,137,405,20,bright,'左')
    option('dismiss','返回',448,136,90,true,function() if scope=='expired' then M.close() else menu=nil end end).cancel=true
    local choices={}
    for _,s in ipairs(objects) do
        if not isBuild or s.group=='建筑' then choices[#choices+1]=s end
    end
    local pages=math.ceil(#choices/12)
    if pages>1 then
        option('moreTargets',('更多 %d/%d'):format(menuPage+1,pages),193,475,178,true,function()
            menuPage=(menuPage+1)%pages
        end)
    end
    for idx=0,11 do
        local s=choices[1+12*menuPage+idx]
        if not s then break end
        local x,y=23+idx%3*173,198+math.floor(idx/3)*65
        option('select'..idx,s.name,x,y,166,s.id==(isBuild and building or sub),function()
            if isBuild then building=s.id;menu=nil else navigate(2,s.id) end
        end)
    end
end
local function tools()
    if sub=='quick' then
        for i,item in ipairs({{'wood','木材 +10'},{'heal','恢复生命'},{'pause',paused and '恢复出怪' or '暂停出怪'},{'clear','清除怪物'}}) do
            local id=item[1]
            option('quick'..i,confirm=='quick'..i and '确认清除' or item[2],28+(i-1)%2*254,226+math.floor((i-1)/2)*87,248,false,function()
                if id=='clear' then runOnce('quick'..i,function() action(id) end)
                else confirm=nil;local res=action(id);if id=='pause' then paused=res end end
            end)
        end
        option('freeze',M.frozen and '继续游戏' or '暂停游戏',143,384,278,M.frozen,function()
            if M.frozen then M.resume()
            elseif y3.sync.isSingleMode() and pcall(GameAPI.api_soft_pause_game,false) then M.frozen=true
            else rules.note('暂停不可用',false) end
        end)
        draw('quickHelp','暂停出怪只停计时，关闭面板会解除游戏暂停',18,446,528,17,dim)
    else
        draw('storage','当前规则',30,199,139,20,bright,'左')
        option('keep',confirm=='keep' and '确认保存' or rules.temporary and '保存到本机' or '自动保存',171,199,174,not rules.temporary,function()
            if rules.temporary then runOnce('keep',function() rules.mode(true) end) end
        end)
        option('temp','仅本次试玩',351,199,174,rules.temporary,function() if not rules.temporary then rules.mode(false) end end)
        for i=1,3 do
            local y=270+(i-1)*64
            if not slotInfo[i] then
                local data,reason=require('presets').load(cfg.spec,i)
                slotInfo[i]=data and (cfg.names[cfg.types[data.wave.kind]]..' × '..data.wave.count) or reason
            end
            draw('slot'..i,'方案 '..i,30,y-10,142,19,bright,'左')
            draw('summary'..i,slotInfo[i],30,y+13,142,16,dim,'左')
            for j,title in ipairs({'存入','载入'}) do
                local id=title..i
                option(id,confirm==id and '确认'..title or title,171+(j-1)*180,y,174,confirm==id,function()
                    runOnce(id,function() rules.preset(i,j==1);slotInfo[i]=nil end)
                end)
            end
        end
        draw('slotsHelp','载入会应用到同类个体，镜头独立保存',20,440,524,17,dim)
        if rules.temporary then
            option('discard',confirm=='discard' and '确认恢复' or '放弃临时参数',14,479,196,false,function()
                runOnce('discard',function() rules.mode(false) end)
            end)
        end
    end
end
local names={'试玩控制','对象调试','场景调试','通用工具'}
local sections={
    {{'home','常用'},{'wave','波次设置'},{'quick','快捷操作'}},
    {},
    {{'camera','视距与推边'},{'display','跟随与显示'}},
    {{'world','沙盒规则'},{'slots','方案管理'}}
}
local function contents()
    if scope=='expired' then menu='target' end
    if menu then pickMenu();return end
    if tab==2 then
        local s=byId[sub]
        local pick=selected()
        local specific=pick and pick.id==sub and s.hasIndividual
        local title=specific and pick.label or s.name
        pic('objectExpand','icon_expand',166,121,21,21)
        option('target',title,16,131,171,true,function() menu='target';menuPage=0 end)
        if s.group=='建筑' or s.group=='怪物' then
            for j,mode in ipairs({'single','all','future'}) do
                local title=({'当前个体','同类全部','仅新生成'})[j]
                if j~=1 or specific then
                    option('scope'..j,title,193+(j-1)*117,131,115,mode==scope,function() scope=mode;offset=0 end)
                end
            end
        else
            draw('singleGroup',s.id=='wood' and '全部活木' or '当前英雄',208,131,301,18,dim,'右')
        end
    else
        local section=sections[tab]
        for i,item in ipairs(section) do
            option('sub'..tab..i,item[2],18+(i-1)*528/#section,131,528/#section,item[1]==sub,function() navigate(tab,item[1]) end)
        end
    end
    if sub=='slots' or sub=='quick' then tools();return end
    local all=fields()
    offset=clamp(offset,0,math.max(0,#all-3))
    for i=1,3 do if all[offset+i] then renderRow(i,all[offset+i]) end end
    if #all>3 then
        option('up','↑',527,194,35,offset>0,function() scroll(-1) end)
        option('down','↓',527,402,35,offset+3<#all,function() scroll(1) end)
        tinted('scrollbar','fill',543,222+offset*117/(#all-3),4,40,2,113,255,226,255)
    end
    local desc=''
    if tab==2 then
        desc=scope=='future' and '仅影响之后生成的同类' or action('readout',sub)
        if desc=='' then
            desc=scope=='single' and '仅修改当前个体' or sub=='wood' and '储量在再生或重开时更新' or '建造费用和工时从下一笔订单生效'
            if cfg.names[sub] then desc=scope=='single' and '仅修改当前个体' or '修改该类怪物和后续生成模板' end
        end
    elseif tab==3 then desc='镜头偏好独立保存'
    elseif sub=='wave' then desc='场上最多 24 只'
    elseif sub=='home' and B.instant then desc='瞬间施工开启，时长暂不生效' end
    if not edit and hover then
        for i=1,3 do
            local r=all[offset+i]
            if r and r.s and (hover==pool['row'..i..'input'] or hover==pool['row'..i..'slide']) then
                local base=rules.default(r.s,r.f)
                desc=('初始 %s   模板 %s   当前 %s'):format(fmt(base),fmt(r.s.values[r.f[1]]),fmt(r.t[r.f[1]]))
            end
        end
    end
    if edit then
        local f=edit.r.f
        desc=(edit.invalid and '输入无效  ' or '回车确认  Esc 取消  ')..fmt(f[3])..' ~ '..fmt(f[4])
    elseif slide then desc='松开应用   Esc 取消' end
    if #all>3 then desc=desc..'   '..(offset+1)..'–'..(offset+3)..' / '..#all end
    draw('description',desc,6,445,552,17,edit and edit.invalid and amber or dim)
    if tab==3 then
        option('window','切换窗口模式',15,479,200,false,function() action('window') end)
    else
        option('undo','撤销修改'..(rules.history()>0 and '  '..rules.history() or ''),18,479,174,rules.history()>0,rules.undo)
        option('reset',confirm=='reset' and '确认还原' or (tab==2 and '还原对象参数' or '还原本组参数'),335,479,213,false,function()
            runOnce('reset',function() rules.edit(all,true) end)
        end)
    end
end
refresh=function()
    if not M.open then return end
    local w=cfg.wave
    if tab==2 and selected()~=focus and not pressed and not menu then
        local s=selected()
        if s then navigate(2,s.id)
        elseif scope=='single' then
            focus=nil;menu='target';menuPage=0;confirm=nil;scope='expired';rules.note('对象已离场，请重选',false)
        else focus=nil;offset=0;confirm=nil end
        if edit then edit=nil;rules.note('目标变化 · 已取消',false) end
    end
    label(ui.phase,M.frozen and '游戏暂停' or paused and '出怪暂停' or phase,(M.frozen or paused) and amber or cyan)
    label(ui.summary,('%s %d只   等待 %g秒   %s %g秒'):format(cfg.names[cfg.types[w.kind]],w.count,w.delay,B[building].name,B.instant and 0 or B[building].seconds))
    if M.folded then return end
    stamp=stamp+1
    local status=confirm and '再次点击确认' or rules.status or ''
    if rules.temporary and status~='仅本次试玩' then status='临时 · '..status end
    label(ui.status,status,confirm and amber or rules.ok==false and amber or rules.ok and green or dim)
    for i,name in ipairs(names) do
        local x=9+(i-1)*137
        local o=zone('tab'..i,x,51,137,50,function() choose(i) end)
        draw('name'..i,name,x+26,76,107,20,tab==i and cyan or hover==o and bright or dim)
    end
    tinted('active','fill',12+(tab-1)*137,98,131,4,2,77,255,195,255)
    contents()
    for _,o in pairs(pool) do if o.stamp~=stamp then show(o,false) end end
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
        if (edit or confirm) and not pressed then edit,confirm=nil,nil;refresh() end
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
    hot(449,0,52,49,function() M.fold(not M.folded) end)
    image('icon_close',513,9,32,32)
    local close=hot(501,0,61,49,M.close);close.cancel=true

    for _,o in ipairs(nodes) do if o~=ui.status and o~=ui.title then o.shared=true end end
    for i,id in ipairs({'icon_settings','icon_list','icon_camera','icon_tools'}) do image(id,14+137*(i-1),63,24,24) end
    image('line',18,104,528,1)
    image('line',18,507,528,1)
    local start=#nodes
    button('重开本局',15,518,156,40,function() action('reset') end,19)
    ui.phase=text('',174,538,205,19,cyan,true)
    local go=button('立即来敌',381,518,168,40,function() if M.resume() then action('immediate') end end,19)
    go.n:set_image_color(80,255,178,255)
    go.caption.n:set_text_color(139,255,220,255)
    for i=start+1,#nodes do nodes[i].shared=true;nodes[i].footer=true end
    ui.fixed=#nodes
end
function M.fold(flag)
    if not bg or not M.resume() then return end
    M.folded=not not flag
    body=M.folded and 112 or 566
    menu,confirm=nil,nil
    texture(ui.fold,M.folded and 'icon_expand' or 'icon_collapse')
    bg:set_image(M.folded and images.header or images.panel)
    layout()
    for i,o in ipairs(nodes) do
        show(o,i<=ui.fixed and (M.folded and o.shared or not M.folded and not o.compact))
    end
    refresh()
end
function M.toggle(id)
    if M.open then M.close();return end
    if not bg then build() end
    if id=='camera' then navigate(3,'camera')
    elseif id=='world' then navigate(4,'world')
    elseif id=='wave' or not byId[id] then navigate(1,id=='wave' and id or 'home')
    else navigate(2,id) end
    M.open=true;M.fold(false);bg:set_visible(true)
end
function M.init(player,list,change,dispatch)
    if owner then return end
    owner,action=player,dispatch
    if not y3.sync.isSingleMode() then return end
    rules.init(list,change,action)
    for _,s in ipairs(list) do
        byId[s.id]=s;s.keys={}
        for _,f in ipairs(s.fields) do
            s.keys[f[1]]=f
            if (s.group=='怪物' or s.group=='建筑') and f[8]~=false then s.hasIndividual=true end
        end
        if s.id~='wave' and s.id~='world' then objects[#objects+1]=s end
    end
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
    for _,sign in ipairs({-1,1}) do
        y3.game:event(prefix..'鼠标-滚轮',sign<0 and 0xF3 or 0xF4,function(_,d)
            if mine(d) and M.open and M.blocked() then scroll(sign) end
        end)
    end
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
