-- Execute the exact packaged module with native boundaries replaced by recorders.
local function noop() end
local slot={input={}}
local modules={
    players={primary=slot,bind=function() return slot end,each=function() return ipairs({slot}) end},
    wall={reserveResource=noop,releaseResource=noop,sources=noop,structures=function() return {} end,addWood=noop,wood=function() return 18 end},
    meme={}, structure_health={}, research={ore=0,yield=function() return 1 end,collect=noop},
    combat_sound={play=noop}, buildings=dofile('src/buildings.lua')
}
for k,m in pairs(modules) do package.loaded[k]=m end
y3={point={create=function(x,y)return {get_x=function() return x end,get_y=function() return y end} end},
    unit={create_unit=function()
        return setmetatable({handle=false,removed=false,replace_model=function(self,id) self.skin=id end,
            set_scale=function(self,s) assert(not rawget(self,'scale')); self.scale=s end,
            is_exist=function()return true end,remove=function(self)self.removed=true end},
            {__index=function()return noop end})
    end}}
log={info=noop}
local data=assert(io.open(arg[1],'rb')):read('a')
local grove=assert(load(data:gsub('return M%s*$','M.testCollect=collect;return M'), 'grove'))()
grove.reset({},nil,nil,{camp={{x=0,y=0}},groups={{index=2,name='ore',resources={{x=400,y=0}}}}})
local tree,mine=table.unpack(grove.nodes)
assert(tree.u.skin==134293102 and mine.u.skin==134293116)
for _,n in ipairs(grove.nodes) do
    local skin=n.u.skin
    for i=1,n.left-1 do
        assert(grove.devour(n.p,0,1) and n.u.skin==skin)
    end
    assert(grove.devour(n.p,1,1) and n.u.skin==134293117)
end
grove.step(15.9,{})
assert(tree.u.skin==134293117)
grove.step(16,{})
assert(tree.u.skin==134293102 and mine.u.skin==134293117)
for i=1,2 do
    local w=i==2 and {player_id=1} or nil
    assert(grove.testCollect(tree,i*20,18,w)==18 and tree.u.skin==134293117)
    grove.step(i*20+15,{})
    assert(tree.u.skin==134293102 and tree.u.scale==1)
end
grove.reset({},nil,nil,{camp={},groups={{index=2,name='ore',resources={{x=400,y=0}}}}})
local ore=grove.nodes[1]
assert(grove.testCollect(ore,60,36,nil)==36 and ore.u.skin==134293117 and ore.u.scale==1.42)
grove.closeMine(ore)
assert(ore.u.removed and #grove.nodes==0)
print('PASS depleted tree, ore, hand/automated collect, devour, 15s regeneration, removal, single scale write')
