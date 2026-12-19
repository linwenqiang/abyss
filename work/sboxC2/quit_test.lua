local quit=dofile(arg[1])
local token=arg[3]
script_path=arg[2]..'/?.lua'
local single=true
y3={sync={isSingleMode=function() return single end}}
GameAPI={lua_get_start_args=function() return {lua_abyss_quit=token} end}
for _,bad in ipairs({'','../',string.rep('x',32),string.rep('a',31)}) do
    token=bad
    assert(not pcall(quit.request))
end
token=arg[3]
single=false
assert(not pcall(quit.request))
single=true
quit.request()
