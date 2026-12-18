local jobs,events,shots,lights,effects,errors={},{},{},0,0,0
local clock=0
local function schedule(t,f) jobs[#jobs+1]={t+clock,f} end
local function noop() return nil end
local function obj(t) return setmetatable(t or {},{__index=function()return noop end}) end
local pos=obj{get_x=function()return 965 end,get_y=function()return 28 end}
local u=obj{get_point=function()return pos end,can_walk_to=function()return true end}
local count=0
local function create()
    count=count+1
    local gone=false
    return obj{get_point=u.get_point,can_walk_to=u.can_walk_to,remove=function() assert(not gone);gone=true;count=count-1 end}
end
y3={config={log={}},player=function()return obj() end,unit={create_unit=create},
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
    assert(lights==0 and effects==0 and w==1920 and h==1080); shots[name]=count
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


if arg[1]=='Art02B' then
    assert(n==22 and done and not events.F1)
    for name,number in pairs(shots) do
        local k=name:match('cut9_([a-z]+)')
        assert(({base=1,wall=19,test=5,flat=68,cut=68,floor=80,other=80,raw=68,mineral=68})[k]==number,name..' '..number)
    end
else
    assert(not done and n==0)
    for _,v in ipairs{1,2,3,4,5,6,7,3,1,4,1} do events['F'..v]();assert(count==({1,19,68,68,80,80,68})[v]) end
    events.F10();assert(count==68);events.F8();events.F9();events.SPACE()
end
assert(lights==0 and effects==0 and errors==0)
print(arg[1],n,'MOCK PASS',lights,effects)
