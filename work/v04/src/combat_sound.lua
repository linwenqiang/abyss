-- 6612 folderinfo_editor_resource 的本地音效分类。只控制本次播放，不碰全局混音。
local M={}
local bank={
    fin={112951,39,.20}, ram={112978,56,.32}, bell={100198,38,.27},
    charge={129149,36,.9}, burst={100005,61,.42}, blast={100021,48,.32},
    hurt={100219,22,.23}, death={100350,35,.26}, snap={100008,38,.3},
    expose={100013,49,.5}
}
local owner,ready,seen=nil,{},{}
function M.setup(player) owner,ready=player,{} end
function M.play(key,p,t)
    local spec=bank[key]
    if not owner or not GameAPI or not GameAPI.play_3d_sound_for_player or not spec or t<(ready[key] or 0) then return end
    ready[key]=t+spec[3]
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
