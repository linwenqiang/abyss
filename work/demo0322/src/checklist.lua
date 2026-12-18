-- 03.2.2 反馈与面板分离。只保存玩家主动做出的判定。
local M={}
local items={
    {'bottom','鼠标推到屏幕下沿','窗口不挡，鼠标不跑出'},
    {'pan','上下推边，再反向','到边有提示，反向能走'},
    {'console_drag','F8 拖视距再关推边','即时移镜，速度变灰且不误走'},
    {'console_switch','F7 判定后切回 F8','反馈保留，两个页面共用面板'},
    {'hud_live','受击后点头像','血量同步，选回英雄不误走'},
    {'hud_layout','看技能格再按 B','格子留空，建造仍能操作'},
}
local marks,evidence,diagnose={},{},nil
M.items,M.marks,M.status=items,marks,'本机保存'
local function now() return y3.game.current_game_run_time() end

local function path(slot)
    local root=type(script_path)=='string' and script_path:match('^(.+)%?')
    return assert(root):gsub('[/\\]+$','')..'/abyss_checklist_0322_'..slot..'.txt'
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
    local seq,flags,p=raw:match('^ABYSS0322 ([1-9]%d*) ([012]+)\n()')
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
    local parts={'ABYSS0322 '..seq..' '..table.concat(marks)}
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
function M.change(i,value)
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
    M.status=stored and '已保存' or '仅本局生效'
    return stored
end

function M.init(owner,getContext)
    diagnose=getContext
    local ok,record,damaged=pcall(latest)
    if not ok then record=nil end
    loadedSeq=ok and (record and record.seq or 0) or nil
    for i=1,#items do
        marks[i]=record and record.flags:sub(i,i) or '0'
        evidence[i]=record and record.details[i] or '-'
    end
    M.status=(not ok and '读取失败 · 仅本局有效'
        or damaged and (record and '已恢复有效记录' or '记录损坏 · 已忽略')
        or record and '已读取 · 重开保留' or '本机保存 · 重开保留')
end
return M
