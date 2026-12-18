local base=arg[0]:match('^(.*[/\\])') or './'
script_path=assert(arg[1])..'/?.lua'
local s,slot=dofile(base..'src/camera_store.lua').load()
if slot==0 then print('No valid local setting');return end
print('last saved',slot,s.seq,s.width,s.height)
for _,k in ipairs{'distance','edge','speed','center_ms','follow'} do print(k,s[k]) end
