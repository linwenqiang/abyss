local jobs,events,shots,lights,effects,errors={},{},{},0,0,0
local clock=0
local function schedule(t,f) jobs[#jobs+1]={t+clock,f} end
local function noop() return nil end
local function obj(t) return setmetatable(t or {},{__index=function()return noop end}) end
local pos=obj{get_x=function()return 965 end,get_y=function()return 28 end}
local u=obj{get_point=function()return pos end,can_walk_to=function()return true end}
y3={config={log={}},player=function()return obj() end,unit={create_unit=function()return u end},
    game=obj{event=function(_,k,v,f) events[f and v or k]=f or v end},timer={wait=schedule,
    loop=function(dt,f) for i=1,700 do schedule(dt*i,f) end end,
    count_loop=function(dt,n,f) for i=1,n do schedule(dt*i,f) end end},
    point={create=function()return pos end},camera=obj{get_by_res_id=function()return obj() end},
    ui=obj{get_ui=function()return obj() end},light={create_point_light_at_point=function()
        lights=lights+1
        return obj{remove_light=function() lights=lights-1 end} end},
    particle={create=function() effects=effects+1;return obj{remove=function() effects=effects-1 end} end}}
GameAPI=obj{screenshot_func_for_lua=function(folder,name,w,h)
    assert(folder=='mcp_screenshots' and not shots[name])
    shots[name]={lights,effects,w,h}
end}
local done=false
log={info=function(s)
    if s:find('ERROR') then errors=errors+1;print(s) end
    if s:find('ARCHIVE_COMPLETE') then done=true end
end}
dofile(arg[1]..'/maps/EntryMap/script/main.lua')
events['游戏-初始化']()
while #jobs>0 do
    table.sort(jobs,function(a,b) return a[1]>b[1] end)
    local j=table.remove(jobs);clock=j[1];j[2]()
end
local n=0
for name,s in pairs(shots) do n=n+1 end
if arg[1]=='Art01' then
    assert(n==106 and done)
    for tag,m in pairs{A=0,B=2,C_low=5,C_high=5,D_low=6,D_high=6,live096=6,wide=6,pan=6,near=6,['return']=6} do
        assert(shots['aby_art01_286077_'..tag][1]==m,tag)
    end
else
    assert(n==0 and not done)
    for _,k in ipairs{2,1,3,4,4,2,1,4,1} do
        events['F'..k]()
        assert(lights==({0,2,5,6})[k] and effects==({0,0,3,6})[k])
    end
end
assert(errors==0)
print('MOCK OK',arg[1],n,lights,effects)
