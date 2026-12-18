-- 单人试玩时长。只在用户提交新档位时写入，和镜头、验收及旧版分开。
local T={}
local waits={0,3,5,10,15,20,30,45,60}
local builds={.5,1,1.5,2,2.5,3,3.5,4,4.5,5}
local function indexOf(values,value)
    for i,v in ipairs(values) do if v==value then return i end end
end
local defaultWait,defaultBuild=indexOf(waits,0),indexOf(builds,2)
local wait,build=defaultWait,defaultBuild
local history,phase,release={},'ready',nil
local choose,getCount
local seq,status,stored=nil,'自动保存',nil
local function trace(fmt,...)
    if log and log.info then log.info('[AbyssTune] '..fmt:format(...)) end
end
local schema='{"version":1,"seq":%d,"delay":%d,"build_ms":%d}'
local pattern='^'..schema:gsub('%%d',function() return '(%d+)' end)..'$'
local function encode(n,w,b)
    return schema:format(n,waits[w],builds[b]*1000)
end
local function decode(s,slot)
    if not s or #s>128 then return end
    local n,w,b=s:match(pattern)
    if not n or #n>9 or #w>2 or #b>4 then return end
    n,w,b=tonumber(n),indexOf(waits,tonumber(w)),indexOf(builds,tonumber(b)/1000)
    if n>=1 and w and b and encode(n,w,b)==s then
        return {seq=n,wait=w,build=b,slot=slot}
    end
end
local function path(slot)
    local root=type(script_path)=='string' and script_path:match('^(.-)%?')
    assert(root and root~='','script_path')
    return root:gsub('[/\\]+$','')..'/abyss_tune_0333_'..slot..'.json'
end
local function read(slot)
    local f,err,code=io.open(path(slot),'rb')
    if not f and code==2 then return end
    assert(f,err)
    local s,msg=f:read(129)
    assert(f:close())
    assert(not msg,msg)
    return s or ''
end
local function latest()
    local a,b=read(1),read(2)
    local first,second=decode(a,1),decode(b,2)
    if first and second and first.seq==second.seq and a~=b then error('conflicting trial settings') end
    local damaged=(a and not first) or (b and not second)
    if second and (not first or first.seq<second.seq) then return second,damaged end
    return first,damaged
end
local function save()
    local old=latest()
    assert(seq==(old and old.seq or 0) and seq<999999999,'reload trial settings')
    local slot=old and 3-old.slot or 1
    local data=encode(seq+1,wait,build)
    assert(decode(data,slot),'invalid trial settings')
    local f=assert(io.open(path(slot),'wb'))
    local ok,err=f:write(data)
    assert(f:close())
    assert(ok,err)
    assert(read(slot)==data,'trial settings mismatch')
    seq=seq+1
end
function T.init()
    history,phase,release,stored={},'ready',nil,nil
    choose,getCount=nil,nil
    wait,build,seq=defaultWait,defaultBuild,nil
    if not y3.sync.isSingleMode() then return end
    local ok,old,damaged=pcall(latest)
    if not ok then
        trace('LOAD unavailable %s',tostring(old))
        status,stored='读取失败 · 仅本局生效',false
        return
    end
    seq=old and old.seq or 0
    if old then wait,build=old.wait,old.build end
    status=damaged and (old and '已恢复有效设置' or '记录损坏 · 已用默认')
        or old and '已恢复设置' or '自动保存'
    trace('LOAD seq=%d delay=%d build_ms=%d',seq,waits[wait],builds[build]*1000)
end
function T.delay() return waits[wait] end
function T.seconds() return builds[build] end
function T.bind(onRelease,onSelect,selected)
    release,choose,getCount=onRelease,onSelect,selected
end
function T.stage(name) phase=name end
function T.phase() return phase end
local function preparing() return phase=='ready' or phase=='prep' end
function T.canRelease() return preparing() and release~=nil end
function T.immediate()
    if T.canRelease() then
        trace('IMMEDIATE phase=%s',phase)
        release()
    end
end
-- 数量由本局持有，热键和其他面板都会改它。这里不保留副本或写入时长存档。
function T.count() return getCount and getCount() end
function T.canChoose() return preparing() and choose~=nil and getCount~=nil end
function T.choose(n)
    if T.canChoose() and type(n)=='number' and n%1==0 and n>=1 and n<=5 then
        choose(n)
        trace('CHOOSE requested=%d actual=%s phase=%s',n,tostring(T.count()),phase)
    end
end
function T.feedback() return status,stored end
function T.canUndo() return #history>0 end
function T.scale(key)
    if key=='delay' then return waits,wait end
    if key=='seconds' then return builds,build end
end
function T.commit(key,index)
    local w,b=wait,build
    if key=='undo' then
        local v=table.remove(history)
        if not v then return end
        w,b=v.wait,v.build
    elseif key=='defaults' then w,b=defaultWait,defaultBuild
    elseif key=='delay' and waits[index] then w=index
    elseif key=='seconds' and builds[index] then b=index
    else return end
    if w==wait and b==build then return end
    if key~='undo' then
        if #history>=48 then table.remove(history,1) end
        history[#history+1]={wait=wait,build=build}
    end
    wait,build=w,b
    local ok,err=pcall(save)
    status,stored=ok and '已保存' or '仅本局生效',ok
    trace('CHANGE key=%s delay=%d build_ms=%d saved=%s seq=%s%s',key,waits[wait],builds[build]*1000,
        tostring(ok),tostring(seq),ok and '' or ' '..tostring(err))
end
function T.stepSeconds(step)
    if step==1 or step==-1 then
        T.commit('seconds',math.max(1,math.min(#builds,build+step)))
    end
    return T.seconds()
end
return T
