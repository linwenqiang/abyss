-- HUD 逻辑像素。把文字、图标和进度条作为整体，按最近空行分配。
local M={}
local function clamp(v,lo,hi) return math.max(lo,math.min(v,hi)) end
function M.new(width,height)
    local boxes={}
    local firstLabel
    local function reserve(x,y,w,h)
        boxes[#boxes+1]={l=x-2,b=y-2,r=x+w+2,t=y+h+2}
    end
    local function overlap(x,y,w,h)
        local total=0
        -- 固定 HUD 另有提示框安全区，只统计实际排入的头顶信息和飘字。
        for i=firstLabel or #boxes+1,#boxes do
            local q=boxes[i]
            local dx=math.min(x+w,q.r)-math.max(x,q.l)
            if dx>0 then
                local dy=math.min(y+h,q.t)-math.max(y,q.b)
                if dy>0 then total=total+dx*dy end
            end
        end
        return total
    end
    local function place(x,y,w,h,maxOffset)
        local best,X,Y=maxOffset
        local function column(left)
            left=clamp(left,4,width-w-4)
            local dx=math.abs(left-x)
            if best and dx>=best then return end
            local function row(bottom)
                if bottom<4 or bottom+h>height-4 then return end
                local cost=dx+math.abs(bottom-y)
                if best and cost>=best then return end
                for _,q in ipairs(boxes) do
                    if left<q.r and left+w>q.l and bottom<q.t and bottom+h>q.b then return end
                end
                X,Y,best=left,bottom,cost
            end
            row(clamp(y,4,height-h-4))
            if best==0 then return end
            for _,p in ipairs(boxes) do
                if left<p.r and left+w>p.l then row(p.t);row(p.b-h) end
            end
        end
        column(x)
        for i=1,math.ceil(width/(w+4)) do
            if best and i*(w+4)>=best then break end
            column(x+i*(w+4))
            column(x-i*(w+4))
        end
        if X then
            firstLabel=firstLabel or #boxes+1
            reserve(X,Y,w,h)
        end
        return X,Y
    end
    return {reserve=reserve,place=place,overlap=overlap}
end
return M
