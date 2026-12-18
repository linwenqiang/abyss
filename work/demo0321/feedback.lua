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

