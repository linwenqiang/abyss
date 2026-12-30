package.path='src/?.lua;'..package.path
local Layout=require 'tag_layout'
local memory,key={},{}
local last
for i=1,80 do
    local l=Layout.new(1920,1080,memory)
    l.reserve(0,0,1920,160)
    l.reserve(0,160,211,54)
    local x=213+(-1)^i*.1
    local a,b=l.place(x,170,74,23,70,key)
    assert(a and b and (not last or math.abs(b-last)<=4),'HUD edge jump')
    last=b
end
for i=1,80 do
    local l=Layout.new(1920,1080,memory)
    l.place(500,500,86,28)
    local a,b=l.place(500,500+(-1)^i*.1,86,28,nil,memory)
    assert(a and b and (i==1 or math.abs(b-last)<=4),'crowd jump')
    last=b
end
local edge={}
for _,x in ipairs{213.1,212.1,211.9,211.9,212.1,213.1} do
    local l=Layout.new(1920,1080,memory)
    l.reserve(0,0,1920,160)
    l.reserve(0,160,211,54)
    local a,b=l.place(x,170,74,23,70,edge)
    assert(a and b and math.abs(a-x)<=4 and b==170,'reverse crossing lost label')
end
print('PASS stable positions across HUD and crowd boundaries')
