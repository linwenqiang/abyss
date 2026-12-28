-- Conservative rotating envelope. Movement is swept, including diagonal approaches.
local M={radius=330,hero=50,block=108}
function M.distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
function M.move(a,dx,dy,solids)
    local n=math.max(1,math.ceil(math.sqrt(dx*dx+dy*dy)/5))
    for i=1,n do
        local next={x=a.x+dx/n,y=a.y+dy/n}
        for _,b in ipairs(solids) do
            if b~=a and M.distance(next,b)<a.r+b.r then return b end
        end
        a.x,a.y=next.x,next.y
    end
end
function M.cardinal(i)
    local v=({{1,0},{0,1},{-1,0},{0,-1}})[i+1]
    return v[1],v[2],90*i
end
function M.aim(a,wall)
    local d=M.distance(a,wall)
    local x,y=(wall.x-a.x)/d,(wall.y-a.y)/d
    return x,y,math.deg(math.atan(y,x))
end
function M.inCone(a,b,dx,dy)
    local x,y=b.x-a.x,b.y-a.y
    local along=x*dx+y*dy
    return along>0 and along<=1150 and math.abs(x*dy-y*dx)<=165
end
return M
