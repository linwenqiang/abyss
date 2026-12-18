-- 只接受本模块生成的固定 JSON 格式。更换格式时另升版本。
-- v2 只写当前设置，v1 只读最后一次采用值。
local M = {}
function M.default()
    return {distance=2700, edge=1, speed=0, center_ms=0, follow=1, seq=0}
end

function M.copy(t)
    local c={}
    for k,v in pairs(t) do c[k]=v end
    return c
end

local preset = '{"distance":%d,"edge":%d,"speed":%d,"center_ms":%d,"follow":%d}'
local schema = '{"version":1,"seq":%d,"selected":"A","A":' .. preset ..
    ',"B":' .. preset .. ',"width":%d,"height":%d,"actual_distance":%d}'
local pattern = '^' .. schema:gsub('%%d',function() return '(%d+)' end) .. '$'

local function encode(r)
    local a,b = r.A,r.B
    return schema:format(r.seq,a.distance,a.edge,a.speed,a.center_ms,a.follow,
        b.distance,b.edge,b.speed,b.center_ms,b.follow,r.width,r.height,r.actual_distance)
end

local function parse(t,i)
    if t[i]<100 or t[i]>4200 or t[i+1]>1 or t[i+2]>3
        or t[i+3]>600 or t[i+3]%50~=0 or t[i+4]>1 then return end
    return {distance=t[i],edge=t[i+1],speed=t[i+2],center_ms=t[i+3],follow=t[i+4]}
end

local function legacy(s)
    if type(s)~='string' or #s>1024 then return end
    local t={s:match(pattern)}
    if #t~=14 then return end
    for i,v in ipairs(t) do
        if #v>9 then return end
        t[i]=tonumber(v)
    end
    if t[1]<1 or t[12]>65535 or t[13]>65535 or t[14]>1000000 then return end
    local r={seq=t[1],A=parse(t,2),B=parse(t,7),width=t[12],height=t[13],actual_distance=t[14]}
    if r.A and r.B and encode(r)==s then return r end
end

local current='{"version":2,"seq":%d,"settings":'..preset..',"width":%d,"height":%d,"actual_distance":%d}'
local currentPattern='^'..current:gsub('%%d',function() return '(%d+)' end)..'$'
local function record(v)
    return current:format(v.seq,v.distance,v.edge,v.speed,v.center_ms,v.follow,
        v.width,v.height,v.actual_distance)
end
function M.decode(s)
    if type(s)~='string' or #s>1024 then return end
    local old=legacy(s)
    if old then
        local p=old.A
        p.seq,p.width,p.height,p.actual_distance=old.seq,old.width,old.height,old.actual_distance
        return p
    end
    local t={s:match(currentPattern)}
    if #t~=9 then return end
    for i,v in ipairs(t) do
        if #v>9 then return end
        t[i]=tonumber(v)
    end
    if t[1]<1 or t[7]>65535 or t[8]>65535 or t[9]>1000000 then return end
    local p=parse(t,2)
    if not p then return end
    p.seq,p.width,p.height,p.actual_distance=t[1],t[7],t[8],t[9]
    if record(p)==s then return p end
end
local function path(slot)
    local root=type(script_path)=='string' and script_path:match('^(.-)%?')
    assert(root and root~='', 'script_path')
    return root:gsub('[/\\]+$','')..'/abyss_camera_'..slot..'.json'
end

local function read(slot)
    local f,message,code=io.open(path(slot),'rb')
    if not f and code==2 then return end
    assert(f,message or 'camera file unreadable')
    local s,err=f:read(1025)
    assert(f:close())
    assert(not err,err)
    return M.decode(s)
end

local function latest(strict)
    local sa,a=pcall(read,1)
    local sb,b=pcall(read,2)
    -- 权限错误时无法判定哪一份最新。允许读取另一份，但不覆盖任意一份。
    if strict then assert(sa and sb,'camera file unreadable') end
    if not sa then a=nil end
    if not sb then b=nil end
    if a and (not b or a.seq>=b.seq) then return a,1 end
    if b then return b,2 end
    return M.default(),0
end

function M.load()
    return latest(false)
end

local function write(a,w,h,d)
    local old,slot=latest(true)
    local nextSlot=slot==1 and 2 or 1
    local v=M.copy(a)
    v.seq,v.width,v.height,v.actual_distance=old.seq+1,w,h,d
    local s=record(v)
    assert(M.decode(s),'invalid camera data')
    local f=assert(io.open(path(nextSlot),'wb'))
    local ok,err=f:write(s)
    assert(f:close())
    assert(ok,err)
    local r=assert(read(nextSlot),'camera readback')
    assert(record(r)==s,'camera mismatch')
    return r.seq
end

function M.save(a,w,h,d)
    return pcall(write,a,w,h,d)
end
return M
