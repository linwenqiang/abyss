-- 独立沙盒只存模板，绝不序列化单位、场上状态、回调或 UI。两份交替写入。
local S={}
local limit=65536

function S.valid(f,v)
    return type(v)=='number' and v>=f[3] and v<=f[4] and
        (f[5]%1~=0 or f[3]%1~=0 or f[4]%1~=0 or v%1==0)
end

function S.snapshot(specs)
    local out={}
    for _,s in ipairs(specs) do
        local t={}
        for _,f in ipairs(s.fields) do t[f[1]]=s.values[f[1]] end
        out[s.id]=t
    end
    return out
end

local function encode(specs,seq,values)
    local parts={}
    for _,s in ipairs(specs) do
        for _,f in ipairs(s.fields) do
            local v=values[s.id][f[1]]
            assert(S.valid(f,v),'invalid parameter '..s.id..'.'..f[1])
            parts[#parts+1]=('"%s.%s":%.12g'):format(s.id,f[1],v)
        end
    end
    return ('{"version":1,"seq":%d,"values":{%s}}'):format(seq,table.concat(parts,','))
end

local function decode(specs,data)
    if not data or #data>limit then return end
    local n,body=data:match('^{"version":1,"seq":(%d+),"values":{(.*)}}$')
    if not n or #n>9 or tonumber(n)<1 then return end
    local values={}
    for _,s in ipairs(specs) do values[s.id]={} end
    for id,key,v in body:gmatch('"([%w_-]+)%.([%w_-]+)":([%d.eE+%-]+)') do
        if not values[id] then return end
        values[id][key]=tonumber(v)
    end
    -- 以本版字段逐一验值，再逐字节复核。拒绝缺项、重复、越界、附加内容。
    local ok,canonical=pcall(encode,specs,tonumber(n),values)
    if ok and canonical==data then return {seq=tonumber(n),values=values} end
end

local function path(slot,index)
    local root=type(script_path)=='string' and script_path:match('^(.-)%?')
    assert(root and root~='','script_path')
    local prefix='/abyss_lab_c_'
    if index~=nil then
        assert(index==1 or index==2 or index==3,'bad preset index')
        prefix=('/abyss_lab_preset_%d_'):format(index)
    end
    return root:gsub('[/\\]+$','')..prefix..slot..'.json'
end
local function read(slot,index)
    local f,msg,code=io.open(path(slot,index),'rb')
    if not f and code==2 then return end
    assert(f,msg)
    local data,err=f:read(limit+1)
    assert(f:close())
    assert(not err,err)
    return data or ''
end
local function latest(specs,index)
    local a,b=read(1,index),read(2,index)
    local x,y=decode(specs,a),decode(specs,b)
    assert(not (x and y and x.seq==y.seq and a~=b),'conflicting sandbox settings')
    local damaged=(a and not x) or (b and not y)
    if y and (not x or y.seq>x.seq) then return y,2,damaged end
    return x,1,damaged
end

-- 读取失败或外部进程已另写一版时，保留现场参数并拒绝覆盖磁盘。
function S.load(specs,index)
    local ok,item,_,damaged=pcall(latest,specs,index)
    if not ok then return nil,nil,'读取失败 · 仅本局' end
    if item then return item.values,item.seq,damaged and '已读备用记录' or '已恢复设置' end
    return nil,0,damaged and '记录无效 · 用默认' or '自动保存'
end
local function write(specs,seq,index)
    local old,last=latest(specs,index)
    assert(seq==(old and old.seq or 0) and seq<999999999,'reload sandbox settings')
    local slot=old and 3-last or 1
    local data=encode(specs,seq+1,S.snapshot(specs))
    assert(decode(specs,data),'invalid sandbox settings')
    local file=assert(io.open(path(slot,index),'wb'))
    local ok,err=file:write(data)
    assert(file:close())
    assert(ok,err)
    assert(read(slot,index)==data,'sandbox readback failed')
    return seq+1
end
function S.save(specs,seq,index) return pcall(write,specs,seq,index) end
-- Occupied even if damaged. The UI must confirm before overwriting an existing file.
function S.exists(index)
    return read(1,index)~=nil or read(2,index)~=nil
end
return S
