-- Usage: run from work/demo03 with a local copy's script folder as argument.
local dir = assert(arg[1])
script_path = dir .. '/?.lua'
local store = dofile('src/camera_store.lua')
local data,slot=store.load()
if slot==0 then print('NO_VALID_LOCAL_PROFILE'); return end
print(('slot=%d seq=%d selected=A window=%dx%d distance_readback=%d'):format(slot,data.seq,data.width,data.height,data.actual_distance))
for _,k in ipairs({'distance','edge','speed','center_ms','follow'}) do
    print(k, data.A[k], 'previous',data.B[k])
end
