-- Only a single-player session started by this build's launcher can request closure.
local M={}
local sent=false
function M.request()
    assert(y3.sync.isSingleMode(),'single player only')
    if sent then return end
    local args=GameAPI.lua_get_start_args()
    local token=args and args.lua_abyss_quit
    assert(type(token)=='string' and #token==32 and token:match('^[a-f0-9]+$'),'no Play.cmd session')
    local root=type(script_path)=='string' and script_path:match('^(.-)%?')
    assert(root and root~='','no script path')
    local path=root:gsub('[/\\]+$','')..'/abyss_quit_'..token..'.txt'
    local f=assert(io.open(path,'wb'))
    local written,err=f:write(token)
    local closed,msg=f:close()
    assert(written,err)
    assert(closed,msg)
    sent=true
end
return M
