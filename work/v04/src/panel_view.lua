-- #81 样板的设计像素。绘制和点击共用一张表，只有全行可见才创建控件。
local R=require 'debug_registry'
local notes=require 'release_notes'
local V={}
local ink,mint,muted,bad=0xf6f9ef,0x73ffd4,0xc3d3c8,0xffab83
local stages={prep='准备中',ready='准备中',rest='休整中',fight='战斗中',win='胜利',lose='失败'}
local function fmt(v)
    if type(v)=='boolean' then return v and '开启' or '关闭' end
    if type(v)=='number' then return ('%.8g'):format(v) end
    return tostring(v or '—')
end
V.fmt=fmt
local function wrap(str,limit)
    local lines,line,len={},'',0
    for c in str:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        local n=#c==1 and .58 or 1
        if len+n>limit or c=='\n' then
            lines[#lines+1]=line
            line,len='',0
        end
        if c~='\n' then line,len=line..c,len+n end
    end
    lines[#lines+1]=line
    return lines
end
function V.rows(category)
    local rows={}
    for _,d in ipairs(R.list(category)) do
        if not d.quick then rows[#rows+1]=d end
    end
    return rows
end
local function content(view)
    local items={}
    local function add(h,t,d) items[#items+1]={h=h,t=t,d=d} end
    if view.guide then
        for i,t in ipairs(notes) do
            local heading=i==1 or #t<=24
            for _,line in ipairs(wrap(t,27)) do add(heading and 43 or 32,line) end
        end
    else
        local group
        for _,d in ipairs(V.rows(view.category)) do
            if d.group~=group then add(43,d.group);group=d.group end
            add(d.kind=='slider' and 78 or 56,nil,d)
            if view.choice==d.id then
                for _,opt in ipairs(d.options) do add(42,opt,d) end
            end
        end
    end
    local first,h=#items+1,0
    while first>1 and h+items[first-1].h<=365 do
        first=first-1
        h=h+items[first].h
    end
    view.max=first
    view.first=math.min(first,math.max(1,view.first))
    return items
end

function V.draw(view)
    local layers,hits={},{}
    view.detail=nil
    local height=view.fold and 114 or view.guide and 541 or 590
    local function layer(x,y,w,h,color,a,str,size,align)
        local l={x=x,y=y,w=w,h=h,color=color,alpha=a or 255,str=str,size=size,align=align}
        layers[#layers+1]=l
        return l
    end
    local function text(x,y,w,h,str,color,size,align)
        if str=='' then return end
        size=size or 17
        str=fmt(str)
        while size>12 and #wrap(str,w/size)>1 do size=size-1 end
        local lines=wrap(str,w/size)
        if #lines>1 then str=wrap(str,w/size-1)[1]..'…' end
        layer(x,y,w,h,color or ink,255,str,size,align or '中')
    end
    local function hit(l,key,d,v,off)
        l.key,l.d,l.v,l.off=key,d,v,off
        l.id=key..':'..(d and d.id or '')..':'..tostring(v)
        hits[#hits+1]=l
        return l.id==view.hover
    end
    local function button(x,y,w,t,key,d,v,off,active)
        local focus=key=='input' and view.edit and view.edit.d.id==d.id
        local border=focus and (view.err and bad or mint) or active and mint or 0xffffff
        local l=layer(x,y,w,38,border,focus and 255 or active and 106 or 32)
        local hot=hit(l,key,d,v,off)
        local edge=focus and 2 or 1
        local primary=key=='game.now'
        local color=primary and 0x0db58a or key=='input' and 0x071c1a or active and 0x156856 or 0x223533
        layer(x+edge,y+edge,w-2*edge,38-2*edge,color,primary and 255 or 222)
        if hot and not off then layer(x,y,w,38,view.down and 0 or 0xffffff,view.down and 75 or 24) end
        if focus and view.edit.selected then layer(x+6,y+6,w-12,26,0x356e84) end
        text(x+2,y,w-4,38,t,off and 0x859891 or active and mint or ink)
    end
    -- 圆角切成水平色带，以免引入新版贴图号。透色区域不叠底。
    local function band(y,h,c,a,top,bottom)
        local function strip(d,n,i)
            layer(d,y+(top and i or h-i-n),534-2*d,n,c,a)
        end
        if top or bottom then
            strip(11,1,0);strip(8,2,1);strip(5,2,3);strip(3,2,5);strip(2,2,7);strip(1,3,9)
        end
        layer(0,y+(top and 12 or 0),534,h-((top or bottom) and 12 or 0),c,a)
    end
    band(0,54,0x1e3430,255,true)
    band(54,60,0x253b34,255,false,view.fold)
    local moving=hit(layer(12,5,332,44,0x73ffd4,0),'title')
    for i=0,2 do layer(20,20+i*6,18,2,moving and mint or ink) end
    text(51,0,114,54,'F8 调试',ink,20,'左')
    text(165,0,178,54,moving and '按住拖动' or R.read('game.first') and ('首波 '..fmt(R.pending('game.first') or R.read('game.first'))..' 只') or '生态探索',muted,15)
    button(350,8,108,view.guide and '返回调试' or '本版更新','guide')
    button(468,8,48,view.fold and '﹀' or '︿','fold')
    local s=_G.AbyssV01Debug and _G.AbyssV01Debug.state() or {}
    local phase=s.spawnPaused and (s.stage=='prep' or s.stage=='rest' or s.stage=='ready') and '已暂停' or stages[s.stage] or '准备中'
    local eta=(s.stage=='prep' or s.stage=='rest') and ('　'..math.ceil(s.eta or 0)..' 秒') or ''
    text(176,54,182,56,'●　'..phase..eta,mint,15)
    button(18,63,155,'重开本局','game.restart')
    button(361,63,155,view.confirmQuit and '确认关闭' or '关闭游戏','quit')
    if view.fold then return layers,hits,height end
    band(114,height-114,0x0c1f1f,186,false,true)
    local y=view.guide and 114 or 163
    if not view.guide then
        local names=view.names
        local x=17
        local count=math.min(5,#names)
        local more=#names>5
        local start=1
        if more then
            start=math.min(view.tab,#names-4)
            button(17,119,26,'‹','prev')
            button(491,119,26,'›','next')
            x=43
        end
        for i=start,start+count-1 do
            local name=names[i]
            local w=more and 89 or count==5 and (i==5 and 140 or 90) or math.floor(500/count)
            local active=name==view.category
            local box=layer(x,114,w,49,0x17c79c,active and 24 or 0)
            if hit(box,'tab',nil,name) then box.alpha=40 end
            if active then layer(x,160,w,3,0x50d7ab) end
            text(x+2,114,w-4,46,name,active and mint or ink)
            x=x+w
        end
    end
    local function row(d,opt)
        if d.unit~=nil and type(d.unit)~='string' then error('单位必须是文字') end
        if opt then
            button(238,y+2,276,opt,'option',d,opt)
            return
        end
        local v,err=R.read(d.id)
        local pending=R.pending(d.id)
        local actual=v
        if pending~=nil then v=pending end
        local ok,reason=R.enabled(d.id)
        local off=err or not ok and (reason or '不可用')
        local k=d.kind
        local num=k=='number' or k=='slider'
        local when=d.when or '即时'
        local info=off or (num and (when..' · '..fmt(d.min)..'–'..fmt(d.max)..(d.unit or ''))) or when
        if pending~=nil and not off then info='实值 '..fmt(actual)..' · '..info end
        if d.timing and not off then when=d.timing();info=when end
        local hint=d.scope and (d.scope..' · '..when) or when
        if d.description and d.description~=d.label then hint=d.description..' · '..hint end
        if view.hover and view.hover:find(':'..d.id..':',1,true) then view.detail=off or hint end
        local width=num and 214 or k=='text' and 170 or 245
        text(20,y+3,width,info and 27 or 49,d.label,off and muted or ink,17,'左')
        if info then text(20,y+29,width,22,info,off and bad or muted,14,'左') end
        local b=y+9
        if num then
            local editing=view.edit and view.edit.d.id==d.id
            local shown=editing and (view.edit.raw..(view.edit.selected and '' or '|')) or fmt(v)
            if view.slider and view.slider.d.id==d.id then shown=fmt(view.slider.value) end
            button(240,b,42,'−','dec',d,nil,off)
            button(292,b,75,shown,'input',d,nil,off)
            button(377,b,44,'＋','inc',d,nil,off)
            text(424,b,38,38,d.unit or '',muted,15)
            if k=='slider' then
                local f=((tonumber(shown) or tonumber(v) or d.min)-d.min)/math.max(d.step,d.max-d.min)
                local w=math.max(0,math.min(482,482*f))
                hit(layer(20,y+55,494,17,0xffffff,12),'slider',d,nil,off)
                layer(26,y+62,482,3,muted,100)
                if w>0 then layer(26,y+62,w,3,mint) end
                layer(20+w,y+56,12,15,mint)
            end
        elseif k=='toggle' then
            button(344,b,112,v and '●　开启' or '○　关闭','toggle',d,nil,off,v)
        elseif k=='choice' then button(273,b,183,fmt(v)..'　▼','choice',d,nil,off)
        elseif k=='action' then button(344,b,112,'执行','action',d,nil,off)
        else text(196,b,318,38,v,muted,15,'右') end
        if d.reset and k~='action' and k~='text' then button(466,b,48,'恢复','reset',d,nil,off) end
        layer(20,y+(k=='slider' and 77 or 55),494,1,0xffffff,20)
    end
    local items=content(view)
    local bottom=y+365
    for i=view.first,#items do
        local item=items[i]
        if y+item.h>bottom then break end
        if item.d then
            local before,targets=#layers,#hits
            local ok,why=pcall(row,item.d,item.t)
            if not ok then
                for j=#layers,before+1,-1 do layers[j]=nil end
                for j=#hits,targets+1,-1 do hits[j]=nil end
                local reason=tostring(why):match(':%d+: (.*)') or tostring(why)
                text(20,y+5,494,32,item.d.id..' 显示失败 · '..reason,bad,14,'左')
            end
        elseif item.h==43 then text(20,y+10,494,32,item.t,0x80e5c6,15,'左')
        else text(20,y,494,32,item.t,ink,17,'左') end
        y=y+item.h
    end
    if view.max>1 then
        local h=math.max(30,math.floor(365*5/math.max(6,#items)))
        hit(layer(520,bottom-365,11,365,0xffffff,10),'scroll',nil,365-h)
        layer(523,bottom-365+(365-h)*(view.first-1)/(view.max-1),5,h,0x98c5af,150)
    end
    layer(0,bottom,534,1,0xffffff,50)
    text(18,bottom+1,view.guide and 498 or 382,61,view.hint or view.detail or (view.max>1 and '滚轮浏览更多' or '仅限单人试玩'),view.err and bad or muted,15,'左')
    if not view.guide then button(408,bottom+12,108,'恢复本类','resetAll') end
    return layers,hits,height
end
return V
