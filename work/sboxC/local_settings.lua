-- 仅初始化此独立副本，不更改旧版。通用压缩包不带本地设置。
package.path=arg[1]..'/?.lua;'..package.path
script_path=arg[1]..'/?.lua'
local settings=require 'sandbox'
local B=require 'buildings'
local store=require 'lab_store'
local camera=require 'camera_store'
local hand=assert(tonumber(arg[2]))
local wait=assert(tonumber(arg[3]))
B.wall.seconds,B.core.seconds=hand,hand
settings.wave.delay=wait
local ok,seq=store.save(settings.spec,0)
assert(ok,seq)
local read=store.load(settings.spec)
assert(read.wall.seconds==hand and read.core.seconds==hand and read.wave.delay==wait)
local old=camera.load()
assert(old and old.seq>0)
print('PASS local settings',old.distance,old.speed,read.core.seconds,read.wave.delay)
