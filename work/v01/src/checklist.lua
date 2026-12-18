-- 03.3.0 反馈与面板分离。只保存玩家主动做出的判定。
local M={}
local items={
    {'start','Esc 收起，1 或 3，空格','30 秒后从东侧来敌'},
    {'build','B → Q，左键点绿色格','走近施工，完工才扣 1 木'},
    {'axis','R 重开，首节按 T 换向','接两端，比较绕路与首伤'},
    {'target','选 3 开局，右键点指定怪','三只主动追，死一只继续'},
    {'fight','战中 B 建造，右键取消','施工时仍受击，取消不扣木'},
    {'reset','连按 R 后再空格开始','满血 5 木，无旧墙旧怪'},
}
local marks,evidence,diagnose={},{},nil
M.items,M.marks,M.status=items,marks,'本机保存'
local function now() return y3.game.current_game_run_time() end

local function path(slot)
    local root=type(script_path)=='string' and script_path:match('^(.+)%?')
    return assert(root):gsub('[/\\]+$','')..'/abyss_checklist_0330_'..slot..'.txt'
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
    local seq,flags,p=raw:match('^ABYSS0330 ([1-9]%d*) ([012]+)\n()')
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
    local parts={'ABYSS0330 '..seq..' '..table.concat(marks)}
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
