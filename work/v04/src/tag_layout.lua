-- HUD 逻辑像素。把文字、图标和进度条作为整体，按最近空行分配。
local M={}
local function clamp(v,lo,hi) return math.max(lo,math.min(v,hi)) end
function M.new(width,height,memory)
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
    local function place(x,y,w,h,maxOffset,key)
        -- Cache displacement relative to the moving anchor, never absolute screen XY.
        local old=memory and key and memory[key]
        -- A teleport / viewport reset has no intermediate frames to animate.
        if old and (math.abs(x-old.x)>width/4 or math.abs(y-old.y)>height/4) then old=nil end
        local function free(l,b,pad)
            if l<4 or b<4 or l+w>width-4 or b+h>height-4 then return false end
            for _,q in ipairs(boxes) do
                if l<q.r+pad and l+w>q.l-pad and b<q.t+pad and b+h>q.b-pad then return false end
            end
            return true
        end
        local function accept(l,b)
            firstLabel=firstLabel or #boxes+1
            reserve(l,b,w,h)
            if memory and key then
                old=old or {}
                old.x,old.y,old.dx,old.dy=x,y,l-x,b-y
                memory[key]=old
            end
            return l,b
        end
        if old then
            local l,b=x+old.dx,y+old.dy
            -- One pixel of the two-pixel gutter absorbs rounding at contact.
            if free(l,b,-1) then
                if old.dx==0 and old.dy==0 or not free(x,y,6) then return accept(l,b) end
                local f=math.min(1,4/math.max(.01,math.abs(old.dx)+math.abs(old.dy)))
                local a,c=l-old.dx*f,b-old.dy*f
                if free(a,c,-1) then return accept(a,c) end
                return accept(l,b)
            end
            -- Crossing the corner of a reservation often needs only a small
            -- lateral correction, not a trip through the obstructed row.
            for _,q in ipairs(boxes) do
                if l<q.r and l+w>q.l and b<q.t and b+h>q.b then
                    if q.r-l<=4 and free(q.r,b,-1) then return accept(q.r,b) end
                    if l+w-q.l<=4 and free(q.l-w,b,-1) then return accept(q.l-w,b) end
                    if q.t-b<=4 and free(l,q.t,-1) then return accept(l,q.t) end
                    if b+h-q.b<=4 and free(l,q.b-h,-1) then return accept(l,q.b-h) end
                    break
                end
            end
        end
        if maxOffset and maxOffset<=1 then
            if free(x,y,0) then return accept(x,y) end
            return
        end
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
        if not X then return end
        if old then
            local l,b=x+old.dx,y+old.dy
            local cost=math.abs(X-l)+math.abs(Y-b)
            if cost>4 then
                X,Y=l+4*(X-l)/cost,b+4*(Y-b)/cost
                -- Never draw through HUD or another card while changing rows.
                if not free(X,Y,-1) then old.dx,old.dy=X-x,Y-y;return end
            end
        end
        return accept(X,Y)
    end
    -- A fixed bar is an obstacle for captions, never a placement request.
    local function pin(x,y,w,h)
        firstLabel=firstLabel or #boxes+1
        reserve(x,y,w,h)
    end
    return {reserve=reserve,pin=pin,place=place,overlap=overlap}
end
return M
