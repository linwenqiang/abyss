-- 50 cm 原生地表格与逻辑寻路共用一个占用表。只有最后一个占用者退出才清格。
local F={}
local counts,owners={},{}
local function key(x,y) return math.floor(x/50)*1000+math.floor(y/50) end
function F.occupied(p) return counts[key(p:get_x(),p:get_y())]~=nil end
-- SDK set_collision is void. Only an explicit result or matching readback is confirmed.
F.unconfirmed=0
local function set(p,on)
    local result=y3.ground.set_collision(p,on,true,false)
    assert(result~=false,'collision rejected')
    if result==true then return true end
    local actual=y3.ground.get_collision and y3.ground.get_collision(p)
    if tostring(actual)==(on and '1' or '0') then return true end
    F.unconfirmed=F.unconfirmed+1
    if F.unconfirmed==1 and log then log.info('[Footprint] unconfirmed ground write, retaining navigation mask') end
    return false
end
function F.register(owner,p)
    local id=key(p:get_x(),p:get_y())
    local cells=owners[owner] or {}
    if cells[id] then return end
    local verified=counts[id]==nil and set(p,true)
    counts[id]=(counts[id] or 0)+1
    cells[id]=p
    owners[owner]=cells
    return verified
end
function F.remove(owner)
    for id,p in pairs(owners[owner] or {}) do
        if counts[id]==1 then
            set(p,false)
            counts[id]=nil
        else counts[id]=counts[id]-1 end
    end
    owners[owner]=nil
end
function F.disk(x,y,radius,visit)
    for i=math.floor((x-radius)/50),math.floor((x+radius)/50) do
        for j=math.floor((y-radius)/50),math.floor((y+radius)/50) do
            local a,b=i*50+25,j*50+25
            if (a-x)^2+(b-y)^2<=radius^2 then visit(a,b) end
        end
    end
end
return F
