-- 03.2.1 只记录玩家明确选择的结果。未测、通过、未通过分开保存。
local M={open=false}
local items={
    {'bottom','鼠标推到屏幕下沿','窗口不挡，鼠标不跑出'},
    {'pan','上下推边，再反向','到边有提示，反向能走'},
    {'marker','右键连续点地','只显示最后一个落点'},
    {'wall','B → Q，按 T 转墙','预览和完工位置一致'},
    {'core','B → E，放怪后受伤','靠近核心能回血'},
    {'restart','F8 点「重开本局」','清场回满，设置保留'},
}
local player,bg,title,status,summary,hover,diagnose
local rows,marks,evidence={},{},{}
local x,y,w,h=nil,305,420,690
local blockedUntil=-1
local function now() return y3.game.current_game_run_time() end

local function path(slot)
    local root=type(script_path)=='string' and script_path:match('^(.+)%?')
    return assert(root):gsub('[/\\]+$','')..'/abyss_checklist_0321_'..slot..'.txt'
end
local function read(slot)
    local f,err,code=io.open(path(slot),'rb')
    if not f and code==2 then return end
    assert(f,err)
    local data,msg=f:read(5201)
    assert(f:close())
    assert(not msg,msg)
    return data or ''
end
local function parse(raw,slot)
    if not raw or #raw>5200 then return end
    local seq,flags,p=raw:match('^ABYSS0321 ([1-9]%d*) ([012]+)\n()')
    if not seq or #seq>9 or #flags~=#items then return end
    local record={slot=slot,seq=tonumber(seq),flags=flags,details={}}
    for i,item in ipairs(items) do
        local line,after=raw:match('^'..i..' '..item[1]..' ([^\n]+)\n()',p)
        if not line or #line>800 or not line:match('^[ -~]+$') or not line:find('%S') then return end
        if flags:sub(i,i)=='2' then
            if line:match('^ *%- *$') then return end
        elseif line~='-' then return end
        record.details[i],p=line,after
    end
    if raw:sub(p)=='END '..seq..'\n' then return record end
end
local function latest()
    local a,b=read(1),read(2)
    local e,f=parse(a,1),parse(b,2)
    if e and f and e.seq==f.seq and a~=b then error('conflicting feedback records') end
    local damaged=(a and not e) or (b and not f)
    if f and (not e or f.seq>e.seq) then return f,damaged end
    return e,damaged
end
local loadedSeq
local function save()
    local old=latest()
    -- 不让同时打开的旧客户端覆盖另一个窗口刚刚做出的反馈。
    local n=old and old.seq or 0
    assert(loadedSeq==n and n<999999999,'reload checklist')
    local seq=n+1
    local slot=old and 3-old.slot or 1
    local parts={'ABYSS0321 '..seq..' '..table.concat(marks)}
    for i,item in ipairs(items) do parts[#parts+1]=i..' '..item[1]..' '..evidence[i] end
    local data=table.concat(parts,'\n')..'\nEND '..seq..'\n'
    assert(parse(data,slot))
    local f=assert(io.open(path(slot),'wb'))
    local ok,err=f:write(data)
    assert(f:close())
    assert(ok,err)
    assert(read(slot)==data)
    loadedSeq=seq
end
local function paint(message)
    local pass,fail=0,0
    for i,row in ipairs(rows) do
        local yes,no=marks[i]=='1',marks[i]=='2'
        if yes then pass=pass+1 elseif no then fail=fail+1 end
        for _,v in ipairs({row.yes,row.no}) do
            local selected=v==row.yes and yes or v==row.no and no
            if selected and yes then v.bg:set_image_color(73,196,132,255)
            elseif selected then v.bg:set_image_color(228,97,84,255)
            else v.bg:set_image_color(104,135,155,255) end
            v.label:set_text((selected and '●' or '')..v.name)
            if selected then v.label:set_text_color(255,255,255,255)
            else v.label:set_text_color(201,217,226,255) end
        end
    end
    title:set_text(('03.2.1 验收 %d/%d'):format(pass+fail,#items))
    summary:set_text(('通过 %d    未通过 %d    待测 %d'):format(pass,fail,#items-pass-fail))
    status:set_text(message)
end
local function change(i,value)
    if i then
        marks[i]=marks[i]==value and '0' or value
        evidence[i]='-'
        if marks[i]=='2' then
            local ok,d=pcall(diagnose,i)
            evidence[i]=ok and type(d)=='string' and #d<=800 and d:match('^[ -~]+$') and d
                or ('t=%.2f capture=unavailable'):format(now())
        end
    else
        for j=1,#items do marks[j],evidence[j]='0','-' end
    end
    local stored=pcall(save)
    paint(stored and '已保存 · 重开保留' or '未保存 · 仅本局有效')
end

local function layout()
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local width=ww and wh and ww>0 and wh>0 and ww*1080/wh or 1920
    local left=width-w-30
    if left~=x then x=left; bg:set_pos(x,y) end
    return width
end
function M.close()
    M.open,hover=false,nil
    if bg then bg:set_visible(false) end
end
function M.toggle()
    if not bg then return end
    if M.open then return M.close() end
    layout()
    M.open=true
    bg:set_visible(true)
end
local function number(v)
    if type(v)=='number' then return v end
    if v and y3.helper and y3.helper.tonumber then
        local ok,n=pcall(y3.helper.tonumber,v)
        if ok and type(n)=='number' then return n end
    end
end
function M.blocked()
    if now()<=blockedUntil then return true end
    if not M.open then return false end
    if hover then return true end
    local mx,my
    if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
        mx,my=number(GameAPI.get_local_role_ui_x_per()),number(GameAPI.get_local_role_ui_y_per())
    end
    if (not mx or not my) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
        mx,my=player:get_mouse_ui_x_percent(),player:get_mouse_ui_y_percent()
    end
    if type(mx)~='number' or type(my)~='number' then return false end
    if mx>2 or my>2 then mx,my=mx/100,my/100 end
    local px,py=mx*layout(),my*1080
    return px>=x and px<=x+w and py>=y and py<=y+h
end
local function bind(n,action)
    n:set_intercepts_operations(true)
    local event=n.add_local_event or n.add_fast_event
    event(n,'鼠标-移入',function() if M.open then hover=n end end)
    event(n,'鼠标-移出',function() if n==hover then hover=nil end end)
    local function consume() blockedUntil=now()+.09 end
    event(n,'右键-按下',consume)
    event(n,'左键-按下',function()
        consume()
        if M.open and action then action() end
    end)
end
local function child(parent,kind,cx,cy,width,height,z)
    local n=parent:create_child(kind)
    n:set_anchor(.5,.5)
    n:set_pos(cx,cy)
    n:set_ui_size(width,height)
    n:set_z_order(z)
    n:set_visible(true)
    return n
end
local function text(parent,str,cx,cy,width,size,r,g,b,align)
    local n=child(parent,'文本',cx,cy,width,size+8,2)
    n:set_intercepts_operations(false)
    n:set_font_size(size)
    n:set_text_alignment(align or '中','中')
    n:set_text_color(r or 237,g or 246,b or 251,255)
    n:set_text(str)
    return n
end
local function button(cx,cy,width,height,action)
    local n=child(bg,'图片',cx,cy,width,height,1)
    n:set_image(134228775)
    n:set_image_color(155,197,216,255)
    bind(n,action)
    return n
end
function M.init(owner,getContext)
    if bg or not y3.sync.isSingleMode() then return end
    player,diagnose=owner,getContext
    bg=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_ui_size(w,h)
    bg:set_z_order(100)
    bg:set_image(134223882)
    bg:set_image_color(105,140,165,255)
    bind(bg)
    title=text(bg,'',134,649,242,23,255,218,143)
    text(button(332,649,130,44,M.close),'F7 收起',65,22,124,21)
    summary=text(bg,'',210,603,390,18,217,232,240)
    for i,item in ipairs(items) do
        local cy=545-(i-1)*82
        text(bg,item[2],132,cy+14,218,19,nil,nil,nil,'左')
        text(bg,item[3],132,cy-13,218,17,191,213,225,'左')
        local function choice(cx,bw,label,value)
            local btn=button(cx,cy,bw,54,function() change(i,value) end)
            return {bg=btn,name=label,label=text(btn,label,bw/2,27,bw-2,18)}
        end
        rows[i]={yes=choice(282,68,'通过','1'),no=choice(364,84,'未通过','2')}
    end
    text(bg,'点选即记录，再点已选项可撤销',210,87,388,17,193,219,236)
    status=text(bg,'',124,43,226,18)
    text(button(326,43,148,44,function() change() end),'重置结果',74,22,140,19)
    local ok,record,damaged=pcall(latest)
    if not ok then record=nil end
    loadedSeq=ok and (record and record.seq or 0) or nil
    for i=1,#items do
        marks[i]=record and record.flags:sub(i,i) or '0'
        evidence[i]=record and record.details[i] or '-'
    end
    paint(not ok and '读取失败 · 仅本局有效'
        or damaged and (record and '已恢复有效记录' or '记录损坏 · 已忽略')
        or record and '已读取 · 重开保留' or '本机保存 · 重开保留')
    M.toggle()
end
return M
