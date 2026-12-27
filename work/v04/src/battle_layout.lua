local data=require 'ui_v4'
local M={}

function M.scale(w,h)
    return math.min(1080/data.canvas[2],w*1080/h/(data.canvas[1]+1))
end

-- Master top-left to the existing HUD's axis-relative bottom-left offsets.
function M.rect(x,y,w,h,right)
    local width,height=table.unpack(data.canvas)
    return right and width-x-w or x-width/2,height-y-h,w,h,right and 'right' or 'center'
end

local function inside(x,y,polygon)
    local odd=false
    local a=polygon[#polygon]
    for _,b in ipairs(polygon) do
        local dx,dy=b[1]-a[1],b[2]-a[2]
        local cross=(x-a[1])*dy-(y-a[2])*dx
        if math.abs(cross)<1e-6 and (x-a[1])*(x-b[1])<=1e-6 and (y-a[2])*(y-b[2])<=1e-6 then return true end
        if (a[2]>y)~=(b[2]>y) and cross/dy<0 then odd=not odd end
        a=b
    end
    return odd
end

function M.hit(x,y,width)
    y=data.canvas[2]-y
    local right=x-width+data.canvas[1]
    for _,s in ipairs(data.sockets) do
        if inside(right,y,s.polygon) then return true,s.v4_index end
    end
    x=x-width/2+data.canvas[1]/2
    for index,group in ipairs({data.actions,data.inventory}) do
        for i,r in ipairs(group) do
            if x>=r[1] and x<r[1]+r[3] and y>=r[2] and y<r[2]+r[4] then return true,nil,index,i end
        end
    end
    local frame=data.atlas.hud_bottom_frame
    local row=data.solid[math.floor(y-frame.y)+1]
    if row then
        x=x-frame.x
        for i=1,#row,2 do
            if x>=row[i] and x<row[i+1] then return true end
        end
    end
    return false
end

return M
