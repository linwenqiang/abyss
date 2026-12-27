-- 每位开拓者一个稳定槽位。地图、波次、敌军与寻路共用，本版仅创建主位的操控器。
local materials=require 'materials'
local B=require 'buildings'
local M={primary_id=1,enemy_id=31}
local byId,ordered={},{}
function M.each() return ipairs(ordered) end

local function clearInput(state)
    if state.barrierTimer then state.barrierTimer:remove() end
    for key in pairs(state) do state[key]=nil end
    state.pending,state.selected,state.order={},'hero','idle'
    state.category,state.building,state.grid,state.bounds='defense',false,false,false
    state.hunting,state.hits,state.counters,state.aim=false,0,0,false
    state.allow_auto,state.nextOrder,state.last_moving=0,0,0
end

function M.get(player_id)
    assert(type(player_id)=='number' and player_id%1==0 and player_id>=1 and player_id<M.enemy_id,
        '无效开拓者编号')
    if not byId[player_id] then
        local slot={player_id=player_id,account=materials(B.initialWood),input={}}
        clearInput(slot.input)
        byId[player_id]=slot
        ordered[#ordered+1]=slot
        table.sort(ordered,function(a,b) return a.player_id<b.player_id end)
    end
    return byId[player_id]
end
M.primary=M.get(M.primary_id)

function M.bind(player)
    local slot=M.get(player:get_id())
    slot.player=player
    return slot
end
function M.accepts(slot,player)
    return player~=nil and slot.player_id==player:get_id()
end

-- 先由建造系统取消预扣订单、清空在场构筑，再替换账本。保留槽位及玩家绑定。
function M.resetAccounts()
    for _,slot in pairs(byId) do slot.account=materials(B.initialWood) end
end
function M.resetExplorers()
    for _,slot in pairs(byId) do
        clearInput(slot.input)
        slot.hero=nil
        if slot.inventory then slot.inventory.reset() end
    end
end
return M
