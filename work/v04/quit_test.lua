local quit=dofile(arg[1])
local token=arg[3]
script_path=arg[2]..'/?.lua'
local single=true
y3={sync={isSingleMode=function() return single end}}
package.loaded['y3.develop.arg']=setmetatable({},{__index=function() return token end})
for _,bad in ipairs({'','../',string.rep('x',32),string.rep('a',31)}) do
    token=bad
    assert(not pcall(quit.request))
end
token=arg[3]
single=false
assert(not pcall(quit.request))
single=true
local open=io.open
for _,bad in ipairs({'open','write','close'}) do
    io.open=function()
        if bad=='open' then return nil,'no access' end
        return {write=function() return bad~='write','write error' end,
                close=function() return bad~='close','close error' end}
    end
    assert(not pcall(quit.request))
end
io.open=open
quit.request()
io.open=function() error('duplicate signal') end
quit.request()
