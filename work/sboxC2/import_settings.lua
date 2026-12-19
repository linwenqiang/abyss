-- One-way, local-only migration. The source is opened for reading by the C1 codecs.
package.path='src/?.lua;'..package.path
local cfg=require 'sandbox'
local disk=require 'lab_store'
local camera=require 'camera_store'
assert(arg[1]~=arg[2] and arg[2]:find('SandboxC2',1,true))
script_path=arg[1]..'/?.lua'
local old=assert(disk.load(dofile('../sboxC1/src/sandbox.lua').spec),'no complete C1 record')
local cam=assert(camera.load())
assert(cam.seq>0)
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
local example={{id='tower2',values={cost=2,seconds=2,max=3},fields={{'cost','',0,99,1},{'seconds','',.5,12,.5},{'max','',1,30,1}}}}
local a,b=merge(example,{tower2={cost=6,seconds=-1}})
assert(a==1 and b==2 and example[1].values.cost==6 and example[1].values.seconds==2)
local count,missing=merge(cfg.spec,old)
script_path=arg[2]..'/?.lua'
local _,seq=disk.load(cfg.spec)
assert(seq==0 and camera.load().seq==0,'destination must be new')
assert(disk.save(cfg.spec,0))
assert(camera.save(cam,cam.width,cam.height,cam.actual_distance))
local check=assert(disk.load(cfg.spec))
assert(camera.load().distance==cam.distance)
for _,s in ipairs(cfg.spec) do for _,f in ipairs(s.fields) do assert(check[s.id][f[1]]==s.values[f[1]]) end end
print('PASS migration',count,missing,cam.distance,check.wall.seconds,check.wave.count)
