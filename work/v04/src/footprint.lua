-- 50 cm 原生地表格与逻辑寻路共用一个占用表。只有最后一个占用者退出才清格。
local F={}
local counts,owners={},{}
local function key(x,y) return math.floor(x/50)*1000+math.floor(y/50) end
function F.occupied(p) return counts[key(p:get_x(),p:get_y())]~=nil end
function F.register(owner,p)
    local id=key(p:get_x(),p:get_y())
    local cells=owners[owner] or {}
    if cells[id] then return end
    if not counts[id] then assert(y3.ground.set_collision(p,true,true,false)~=false,'collision rejected') end
    counts[id]=(counts[id] or 0)+1
    cells[id]=p
    owners[owner]=cells
end
function F.remove(owner)
    for id,p in pairs(owners[owner] or {}) do
        if counts[id]==1 then
            y3.ground.set_collision(p,false,true,false)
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