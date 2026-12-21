-- 单人试玩时长。仅在进程内保留，忽略旧版建造与等待存档。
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
local seq,status,stored=nil,'仅本局生效',nil
local function trace(fmt,...)
    if log and log.info then log.info('[AbyssTune] '..fmt:format(...)) end
end
function T.init() wait,build=defaultWait,defaultBuild;history={} end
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
    status,stored='仅本局生效',false
end
function T.stepSeconds(step)
    if step==1 or step==-1 then
        T.commit('seconds',math.max(1,math.min(#builds,build+step)))
    end
    return T.seconds()
end
return T
