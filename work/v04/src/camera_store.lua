-- 只接受本模块生成的固定 JSON 格式。更换格式时另升版本。
-- v2 只写当前设置，v1 只读最后一次采用值。
local M = {}
function M.default()
    return {distance=4200, edge=1, speed=3, smooth=1, mode="hidden", category="对局", display=1, resolution=1, center_ms=0, follow=1, seq=0}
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
local function decodeOld(s)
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
-- 旧档只读取，写入使用 V0.4 自己的双槽。分类名不作为 Lua 或 JSON 执行。
local function encodeNew(v)
    return ('{"version":3,"camera":%s,"smooth":%d,"mode":"%s","category":"%s","display":%d,"resolution":%d}'):format(
        record(v),v.smooth,v.mode,v.category,v.display,v.resolution)
end
function M.decode(s)
    if type(s)~='string' or #s>1024 then return end
    local core,smooth,mode,category,display,resolution=s:match(
        '^{"version":3,"camera":(.-),"smooth":([01]),"mode":"(%a+)","category":"([^"%c]+)","display":([123]),"resolution":([1234])}$')
    local p=decodeOld(core or s)
    if not p then return end
    if core then
        if mode~='fold' and mode~='open' and mode~='hidden' then return end
        if #category>96 or category:find('\\',1,true) then return end
        p.smooth,p.mode,p.category,p.display,p.resolution=tonumber(smooth),mode,category,tonumber(display),tonumber(resolution)
    else
        for k,v in pairs(M.default()) do if p[k]==nil then p[k]=v end end
    end
    return p
end
local function path(slot,legacyFile)
    local root=type(script_path)=='string' and script_path:match('^(.-)%?')
    assert(root and root~='', 'script_path')
    if legacyFile=='sibling' then
        -- 只在已安装的试玩目录中读取同级 6612 的镜头档，测试副本与压缩包不携带个人数据。
        local outputs=root:gsub('\\','/'):match('^(.-)/V0%.4/Y3%-Abyss%-V04/Native%-%d+/AbyssV04_%d+/maps/EntryMap/script/$')
        if not outputs then return end
        root=outputs..'/V0.3/Y3-Abyss-V03/Native-6612/AbyssV03_6612/maps/EntryMap/script/'
    end
    return root:gsub('[/\\]+$','')..(legacyFile and '/abyss_v03_camera_' or '/abyss_v04_camera_')..slot..'.json'
end

local function read(slot,old)
    local file=path(slot,old)
    if not file then return end
    local f,message,code=io.open(file,'rb')
    if not f and code==2 then return end
    assert(f,message or 'camera file unreadable')
    local s,err=f:read(1025)
    assert(f:close())
    assert(not err,err)
    return M.decode(s)
end

local function latest(strict,old)
    local sa,a=pcall(read,1,old)
    local sb,b=pcall(read,2,old)
    -- 权限错误时无法判定哪一份最新。允许读取另一份，但不覆盖任意一份。
    if strict then assert(sa and sb,'camera file unreadable') end
    if not sa then a=nil end
    if not sb then b=nil end
    if a and (not b or a.seq>=b.seq) then return a,1 end
    if b then return b,2 end
    if not old then return latest(strict,true) end
    if old==true then return latest(false,'sibling') end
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
    local s=encodeNew(v)
    assert(M.decode(s),'invalid camera data')
    local f=assert(io.open(path(nextSlot),'wb'))
    local ok,err=f:write(s)
    assert(f:close())
    assert(ok,err)
    local r=assert(read(nextSlot),'camera readback')
    assert(encodeNew(r)==s,'camera mismatch')
    return r.seq
end

function M.save(a,w,h,d)
    return pcall(write,a,w,h,d)
end
return M
