package.path='src/?.lua;'..package.path
script_path=arg[1]..'/?.lua'
local S=require 'camera_store'
local p=S.load()
assert(p.speed==3 and p.distance==5500 and p.smooth==1)
local old='{"version":2,"seq":9,"settings":{"distance":4200,"edge":1,"speed":0,"center_ms":0,"follow":1},"width":2560,"height":1369,"actual_distance":4200}'
local f=assert(io.open(arg[1]..'/abyss_v03_camera_1.json','wb'));f:write(old);f:close()
p=S.load()
assert(p.distance==4200 and p.speed==0 and p.seq==9 and p.smooth==1)
p.mode='open';p.category='建筑';p.smooth=0;p.display=2;p.resolution=3
assert(S.save(p,1672,941,4200))
p=S.load()
assert(p.mode=='open' and p.category=='建筑' and p.smooth==0 and p.display==2 and p.resolution==3 and p.seq==10)
assert(S.save(p,1280,720,4200))
assert(S.load().seq==11)
print('PASS camera preferences')
if arg[2] then
    script_path=arg[2]..'/?.lua'
    local migrated=S.load()
    assert(migrated.speed==0 and migrated.seq==9)
    migrated.speed=2
    assert(S.save(migrated,1672,941,4200))
    assert(S.load().speed==2)
    print('PASS separate Native-6612 directory -> V0.4')
end
