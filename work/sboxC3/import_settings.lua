-- 在 work/sboxC3 运行。参数为本机 C2 和全新 C3 的 script 目录。
assert(arg[1]~=arg[2] and arg[1]:find('SandboxC2',1,true) and arg[2]:find('SandboxC3',1,true))
local base=package.path
package.path='../sboxC2/src/?.lua;'..base
script_path=arg[1]..'/?.lua'
local old=assert(require('lab_store').load(require('sandbox').spec),'no complete C2 record')
local cam=require('camera_store').load()
-- 两版各自按原字段定义解析，避免 require 缓存跨版本复用建筑表。
for _,id in ipairs({'buildings','sandbox','lab_store','camera_store'}) do package.loaded[id]=nil end
package.path='src/?.lua;'..base
local cfg=require 'sandbox'
local disk=require 'lab_store'
local camera=require 'camera_store'
local function merge(specs,previous)
    local count,defaulted=0,0
    for _,s in ipairs(specs) do
        for _,f in ipairs(s.fields) do
            local v=previous[s.id] and previous[s.id][f[1]]
            if disk.valid(f,v) then s.values[f[1]]=v;count=count+1
            else defaulted=defaulted+1 end
        end
    end
    return count,defaulted
end
local count,missing=merge(cfg.spec,old)
script_path=arg[2]..'/?.lua'
assert(not disk.exists(),'destination has lab settings')
for i=1,3 do assert(not disk.exists(i),'destination has presets') end
for i=1,2 do
    local file,msg,code=io.open(arg[2]..'/abyss_camera_'..i..'.json','rb')
    if file then file:close();error('destination has camera settings') end
    assert(code==2,msg)
end
assert(disk.save(cfg.spec,0))
if cam.seq>0 then
    assert(camera.save(cam,cam.width,cam.height,cam.actual_distance))
    local restored=camera.load()
    for key,v in pairs(cam) do assert(key=='seq' or restored[key]==v,key) end
end
local check=assert(disk.load(cfg.spec))
for _,s in ipairs(cfg.spec) do for _,f in ipairs(s.fields) do assert(check[s.id][f[1]]==s.values[f[1]]) end end
print('PASS migration',count,missing,cam.distance,check.wall.seconds,check.wave.count)
return merge
