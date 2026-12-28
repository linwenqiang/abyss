package.path='src/?.lua;'..package.path
local E=require 'ecology'
local cells={}
for _,name in ipairs{'scenery_cells','shelf_cells'} do
    require(name)(function(x,y) cells[#cells+1]={x,y} end,function() end)
end
local function check(p,r)
    for _,v in ipairs(cells) do
        assert(math.abs(p.x-v[1])>r+25 or math.abs(p.y-v[2])>r+25)
    end
end
local quadrants,layouts={},{}
for seed=1,100 do
    local world=E.generate(seed)
    local used,keys={},{}
    local disks={}
    local function add(p)
        assert(p.mine and p.parent and not p.parent.mine)
        assert((p.x-world.groups[1].x)^2+(p.y-world.groups[1].y)^2>=300^2)
        require('footprint').disk(p.x,p.y,68,function(x,y) disks[#disks+1]={x,y} end)
    end
    for _,q in ipairs(world.camp) do add(q) end
    for _,g in ipairs(world.groups) do for _,q in ipairs(g.resources) do add(q) end end
    local function route(q)
        while q.parent do
            local a=q.mine and .765 or 0
            local x,y=q.x+(q.parent.x-q.x)*a,q.y+(q.parent.y-q.y)*a
            for _,v in ipairs(disks) do
                assert(v[1]<math.min(x,q.parent.x)-90 or v[1]>math.max(x,q.parent.x)+90
                    or v[2]<math.min(y,q.parent.y)-90 or v[2]>math.max(y,q.parent.y)+90)
            end
            assert(not q.parent.mine)
            q=q.parent
        end
    end
    for _,q in ipairs(world.camp) do route(q) end
    assert(#world.camp>=4 and #world.groups==7)
    for _,p in ipairs(world.camp) do check(p,75);assert(p.d<700^2) end
    for _,g in ipairs(world.groups) do
        assert(#g.resources>=2 and #g.units>=1)
        for _,p in ipairs(g.points) do
            assert(not used[p] and p.d>1050^2)
            route(p)
            used[p]=true
            check(p,p.id=='boss' and 145 or 85)
            keys[#keys+1]=p.x..','..p.y
            while p.parent do
                assert(math.abs(p.x-p.parent.x)+math.abs(p.y-p.parent.y)==200)
                check({x=(p.x+p.parent.x)/2,y=(p.y+p.parent.y)/2},65)
                p=p.parent
            end
            assert(p.d==0)
        end
    end
    local b=world.groups[1].units[1]
    assert(b.id=='boss' and b.d>4320^2)
    quadrants[(b.x>0 and 1 or 0)+(b.y>0 and 2 or 0)]=true
    local fingerprint=table.concat(keys,';')
    assert(not layouts[fingerprint]);layouts[fingerprint]=true
end
for i=0,3 do assert(quadrants[i],i) end
print('PASS 100 seeds · 100 layouts · 4 boss quadrants · connected · safe')
