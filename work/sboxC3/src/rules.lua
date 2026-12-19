-- One owner for live parameters, persisted templates and reversible edits.
local store=require 'lab_store'
local baseline
local M={}
local list,defaults,change,action,seq,history
local function note(msg,ok) M.status,M.ok=msg,ok end
local function save()
    if M.temporary then note('仅本次试玩');return end
    local ok,id=store.save(list,seq)
    if ok then seq=id end
    note(ok and '已保存' or '保存失败 · 仅本次',ok)
    return ok
end
function M.init(specs,fn,dispatch)
    list,change,action,history=specs,fn,dispatch,{}
    defaults=store.snapshot(list)
    local data,id,msg=store.load(list)
    seq=id
    for _,s in ipairs(list) do
        if data then for k,v in pairs(data[s.id]) do s.values[k]=v end end
    end
    note(msg)
end
function M.default(s,f) return defaults[s.id][f[1]] end
function M.saveTemplate() save() end
function M.history() return #history end
-- A group change records the old value of each live instance, even if
-- an earlier single-target edit had made it different from its template.
local function apply(op,log)
    local s,key,value,scope,target=op.s,op.key,op.value,op.scope,op.target
    local instances=scope=='all' and action('instances',s.id) or nil
    local old=target[key]
    local dirty=old~=value
    local previous={}
    for _,t in ipairs(instances or {}) do
        if t[key]~=nil then
            previous[t]=t[key]
            if t[key]~=value then dirty=true end
        end
    end
    if not dirty then return end
    log[#log+1]={s=s,key=key,value=old,scope=scope,target=target,previous=previous}
    target[key]=value
    change(s.id,key,value,old,scope,target)
end
local function commit(ops)
    local step={}
    for _,op in ipairs(ops) do apply(op,step) end
    if #step==0 then note('数值未变化');return end
    history[#history+1]=step
    if #history>24 then table.remove(history,1) end
    if step[1].scope=='single' then note('仅当前个体生效') else save() end
end
function M.undo()
    local step=table.remove(history)
    if not step then note('暂无修改');return end
    local touched=false
    for i=#step,1,-1 do
        local op=step[i]
        local s,k,t=op.s,op.key,op.target
        local live=action('instances',s.id) or {}
        if op.scope~='single' then
            local old=t[k];t[k]=op.value
            change(s.id,k,op.value,old,op.scope,t)
            touched=true
        end
        for _,u in ipairs(live) do
            local v=op.previous[u]
            if op.scope=='single' and t==u then v=op.value end
            if v~=nil then
                local old=u[k];u[k]=v
                change(s.id,k,v,old,'single',u)
                touched=true
            end
        end
    end
    if not touched then note('对象已离场',false)
    elseif step[1].scope=='single' then note('已撤销个体修改')
    else save() end
end
function M.edit(rows,reset)
    local ops={}
    for _,r in ipairs(rows) do
        local k=r.f[1]
        if r.scope=='single' and r.s.single()~=r.t then note('目标变化 · 已取消',false);return end
        local v=reset and M.default(r.s,r.f) or r.new
        if not store.valid(r.f,v) then note('数值超出范围',false);return end
        ops[#ops+1]={s=r.s,key=k,value=v,scope=r.scope,target=r.t}
    end
    commit(ops)
end
function M.restore(data)
    local ops={}
    for _,s in ipairs(list) do
        for _,f in ipairs(s.fields) do
            local v=data[s.id] and data[s.id][f[1]]
            if not store.valid(f,v) then note('方案不完整',false);return end
            ops[#ops+1]={s=s,key=f[1],value=v,scope='all',target=s.values}
        end
    end
    commit(ops)
end
function M.mode(keep)
    if not M.temporary then
        if keep then return end
        baseline={history=history,values=store.snapshot(list),live={}}
        for _,s in ipairs(list) do
            for _,t in ipairs(action('instances',s.id) or {}) do
                local copy={}
                for _,f in ipairs(s.fields) do copy[f[1]]=t[f[1]] end
                baseline.live[t]=copy
            end
        end
        history={};M.temporary=true;note('仅本次试玩')
        return
    end
    if keep then
        M.temporary=false
        if not save() then M.temporary=true;return end
        for _,step in ipairs(history) do table.insert(baseline.history,step) end
        while #baseline.history>24 do table.remove(baseline.history,1) end
    else
        for _,s in ipairs(list) do
            local old=baseline.values[s.id]
            for _,f in ipairs(s.fields) do
                local k=f[1]
                local current=s.values[k]
                if old[k]~=current then
                    s.values[k]=old[k]
                    change(s.id,k,old[k],current,'future',s.values)
                end
            end
            for _,t in ipairs(action('instances',s.id) or {}) do
                local snapshot=baseline.live[t] or old
                for _,f in ipairs(s.fields) do
                    local k=f[1]
                    if f[8]~=false and t[k] and snapshot[k] and snapshot[k]~=t[k] then
                        local current=t[k];t[k]=snapshot[k]
                        change(s.id,k,t[k],current,'single',t)
                    end
                end
            end
        end
        M.temporary=false;note('临时修改已放弃')
    end
    history=baseline.history;baseline=nil
end
function M.preset(index,write)
    local slots=require 'presets'
    if write then
        local ok=slots.save(list,index)
        note(ok and ('已存入方案 '..index) or '保存方案失败',ok)
    else
        local data=slots.load(list,index)
        if not data then note('方案为空或损坏',false);return end
        M.restore(data)
    end
end
function M.note(msg,ok) note(msg,ok) end
return M
