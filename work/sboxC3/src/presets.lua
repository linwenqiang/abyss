-- 方案槽与自动保存使用同一格式、独立序号，只接收沙盒模板。
local store=require 'lab_store'
local P={}
local function valid(index)
    return index==1 or index==2 or index==3
end
function P.exists(index)
    if not valid(index) then return false end
    local ok,occupied=pcall(store.exists,index)
    -- 无法读取时保留覆盖提示，save 仍会拒绝写入。
    return not ok or occupied
end
function P.load(specs,index)
    if not valid(index) then return nil,'方案编号无效' end
    local values,seq,status=store.load(specs,index)
    if values then return values,status end
    if not seq then return nil,'方案读取失败' end
    return nil,P.exists(index) and '方案损坏' or '空方案'
end
function P.save(specs,index)
    if not valid(index) then return false,'方案编号无效' end
    local _,seq=store.load(specs,index)
    if not seq then return false,'方案读取失败' end
    if store.save(specs,seq,index) then return true,'方案已保存' end
    return false,'方案保存失败'
end
return P
