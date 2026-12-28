-- 6612 folderinfo_editor_resource 的本地音效分类。只控制本次播放，不碰全局混音。
local M={}
local bank={
    fin={112951,39,.20}, ram={112978,56,.32}, bell={100198,38,.27},
    charge={129149,36,.9}, burst={100005,61,.42}, blast={100021,48,.32},
    hurt={100219,22,.23}, death={100350,35,.26}, snap={100008,38,.3},
    expose={100013,49,.5}
}
local owner,ready,seen=nil,{},{}
local cooldown={wood=.36,build=.25,shot=.115,line=0,fan=0,warning=0,cut=.16,slot=.08,insert=.07,ore=.65,fuse=.32,overload=.14,breakwall=.25,wave=1,win=1,lose=1,eel=.22,injury=.25,cancel=0,hurt=.10}
local stream
function M.setup(player)
    owner,ready=player,{}
    if stream then stream:close();stream=nil end
    if not player or not script_path then return end
    local args=require 'y3.develop.arg'
    M.silent=args and args.lua_abyss_silent~=nil
    local token=args and args.lua_abyss_quit
    if type(token)=='string' and #token==32 and token:match('^[a-f0-9]+$') then
        local root=script_path:match('^(.-)%?')
        if root then stream=io.open(root:gsub('[/\\]+$','')..'/abyss_mix_'..token..'.txt','ab') end
        if stream then stream:write('camp\n');stream:flush() end
    end
end
-- Gameplay time only. The area object is unique to one cast.
function M.warn(area,t)
    if area and not area.audioStarted then
        area.audioStarted=true
        M.play(area.shape=='line' and 'line' or area.shape=='fan' and 'fan' or 'warning',nil,t)
    end
end
function M.cancel(area)
    if area and area.audioStarted then
        area.audioStarted=nil
        if stream then stream:write('cancel\n');stream:flush() end
    end
end
function M.play(key,p,t)
    local spec=bank[key]
    local gap=cooldown[key] or spec and spec[3]
    if not owner or not gap or t<(ready[key] or 0) then return end
    ready[key]=t+gap
    if stream then
        stream:write(key,'\n')
        stream:flush()
        return
    end
    if M.silent or not spec or not GameAPI or not GameAPI.play_3d_sound_for_player then return end
    local id,volume=spec[1],spec[2]
    local h,mode
    if key~='expose' then
        h=GameAPI.play_3d_sound_for_player(owner.handle,id,p.handle,65,0,.04,true,false,volume)
        mode='3d'
    else
        h=GameAPI.play_sound_for_player(owner.handle,id,false,0,.04,volume)
        mode='2d'
    end
    if not seen[key] or not seen[key].ok and h then
        seen[key]={ok=h~=nil and h~=false}
        log.info(('[CombatSound] %s id=%d mode=%s handle=%s'):format(key,id,mode,tostring(h)))
    end
end
return M
