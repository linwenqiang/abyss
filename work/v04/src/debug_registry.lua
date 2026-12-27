-- 注册表只持有操作契约。当前值、覆盖和恢复均由实际玩法系统负责。
local R,items,fault={},{},{}
local ranks={['对局']=1,['英雄']=2,['怪物']=3,['建筑']=4,['镜头与窗口']=5}
local kinds={number=true,slider=true,toggle=true,choice=true,action=true,text=true}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function valid(d,x)
    if d.kind=='number' or d.kind=='slider' then
        if not finite(x) or x<d.min or x>d.max then return false end
        local steps=(x-d.min)/d.step
        return math.abs(steps-math.floor(steps+.5))<1e-6
    elseif d.kind=='toggle' then return type(x)=='boolean'
    elseif d.kind=='choice' then
        for _,v in ipairs(d.options) do if v==x then return true end end
        return false
    end
    return d.kind=='action'
end
function R.register(d)
    if type(d)~='table' then return false,'缺少声明' end
    for _,k in ipairs({'id','category','label'}) do
        if type(d[k])~='string' or d[k]=='' then return false,'缺少 '..k end
    end
    if items[d.id] then return false,'重复编号 '..d.id end
    if not kinds[d.kind] then return false,'未知控件' end
    for _,key in ipairs{'unit','group','description','when','scope','defaultSource'} do
        if d[key]~=nil and type(d[key])~='string' then return false,'无效字段 '..key end
    end
    for _,key in ipairs{'enabled','pending','timing','reset','get','set','run'} do
        if d[key]~=nil and type(d[key])~='function' then return false,'无效回调 '..key end
    end
    if d.kind=='action' then
        if type(d.run)~='function' then return false,'缺少执行方法' end
    elseif type(d.get)~='function' then return false,'缺少回读'
    elseif d.kind~='text' and (type(d.set)~='function' or type(d.reset)~='function') then
        return false,'缺少写入或恢复方法'
    end
    if d.kind=='number' or d.kind=='slider' then
        d.step=d.step or 1
        if not (finite(d.min) and finite(d.max) and finite(d.step) and d.min<=d.max and d.step>0) then return false,'无效范围' end
    elseif d.kind=='choice' then
        if type(d.options)~='table' or #d.options==0 then return false,'缺少选项' end
        local seen,count={},0
        for i,v in pairs(d.options) do
            if not finite(i) or i%1~=0 or i<1 or i>#d.options or type(v)~='string' or v=='' or seen[v] then
                return false,'无效选项'
            end
            seen[v],count=true,count+1
        end
        if count~=#d.options then return false,'选项不连续' end
    end
    d.order=d.order or 0
    if not finite(d.order) then return false,'无效顺序' end
    d.group=d.group or d.category
    d.description=d.description or d.label
    d.scope=d.scope or '本局'
    d.when=d.when or '即时'
    items[d.id]=d
    return true
end
-- 声明错误不能中止其余系统。保留首个同名项，日志记录拒绝原因。
function R.install(d)
    local ok,why=R.register(d)
    if not ok and log and log.warn then
        log.warn('[F8] '..tostring(type(d)=='table' and d.id)..' '..tostring(why))
    end
    return ok,why
end
function R.unregister(id)
    if not items[id] then return false end
    items[id],fault[id]=nil,nil
    return true
end
function R.categories()
    local names,seen={},{}
    for _,d in pairs(items) do
        if not seen[d.category] then
            names[#names+1]=d.category
            seen[d.category]=true
        end
    end
    table.sort(names,function(a,b)
        local x,y=ranks[a] or 6,ranks[b] or 6
        return x<y or (x==y and a<b)
    end)
    return names
end
function R.list(category)
    local out={}
    for _,d in pairs(items) do
        if not category or category==d.category then out[#out+1]=d end
    end
    table.sort(out,function(a,b) return a.order<b.order or (a.order==b.order and a.id<b.id) end)
    return out
end
local function call(id,fn,...)
    local ok,v,why=pcall(fn,...)
    if ok then return true,v,why end
    fault[id]='该项运行失败'
    if log and log.error then log.error('[F8] '..id..' '..tostring(v)) end
    return false,nil,fault[id]
end
function R.enabled(id)
    local d=items[id]
    if not d or fault[id] then return false,fault[id] or '未注册' end
    if not d.enabled then return true end
    local ok,v,why=call(id,d.enabled)
    if ok and v then return true end
    return false,why or '暂不可用'
end
local function fetch(id,key)
    local d=items[id]
    if not d or fault[id] then return nil,fault[id] or '未注册' end
    if not d[key] then return nil end
    local _,v,why=call(id,d[key])
    return v,why
end
function R.read(id) return fetch(id,'get') end
function R.pending(id) return fetch(id,'pending') end
function R.apply(id,v)
    local active,why=R.enabled(id)
    if not active then return false,why end
    local d=items[id]
    if d.kind=='text' then return false,'只读' end
    if not valid(d,v) then return false,'数值或步长不符' end
    local ok,result,msg=call(id,d.run or d.set,v)
    if not ok or result==false then return false,msg or '操作失败' end
    if d.kind=='action' then return true,msg or result end
    local value,err=R.read(id)
    if err and value==nil then return false,err end
    return true,value
end
function R.reset(id,batch)
    local d=items[id]
    if not d or not d.reset then return false,'无法恢复' end
    local ok,v,msg=call(id,d.reset,batch)
    if not ok or v==false then return false,msg or '恢复失败' end
    fault[id]=nil
    return true
end
local function restore(category,gameplay)
    local failed={}
    for _,d in ipairs(R.list(category)) do
        if d.reset and not (gameplay and d.category=='镜头与窗口') then
            if not R.reset(d.id,true) then failed[#failed+1]=d.label end
        end
    end
    if #failed>0 then return false,'未恢复 '..table.concat(failed,'、') end
    return true,'已恢复'
end
function R.resetCategory(category) return restore(category,false) end
function R.resetGameplay() return restore(nil,true) end
return R
