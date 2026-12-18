-- Advance native attack orders in a flat mock. This does not measure Y3 pathfinding.
local f=assert(io.open('independent/integrate.lua'))
local body=f:read('a'):match("^(.-)assert%(hero%(%) and #grove.nodes==3")
f:close()
assert(load(body..[[
local function distance(a,b) return ((a.x-b.x)^2+(a.y-b.y)^2)^.5 end
for _,kind in ipairs({1,2,3,4}) do
  cfg.wave.kind=kind
  cfg.wave.count=3
  key('R');advance(.3);key('SPACE')
  local contact={}
  for i=1,1400 do
    for _,u in ipairs({enemies()}) do
      if u.target==hero() then
        if distance(u.p,hero().p)>u.attrs['攻击范围']*100 then u.dest=hero().p
        else u.dest=nil;contact[u.uid]=true end
      end
    end
    advance(.01)
  end
  local n,min=0,1e9
  for _,u in ipairs({enemies()}) do
    if contact[u.uid] then n=n+1 end
    for _,v in ipairs({enemies()}) do if v~=u then min=math.min(min,distance(u.p,v.p)) end end
  end
  print('CHASE',kind,n,math.floor(min))
  assert(n==3 and min>64,'3 attackers unable to reach hero or severe crowding')
end
]]))()
