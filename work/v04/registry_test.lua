package.path='src/?.lua;'..package.path
local R=require 'debug_registry'
local n=3
local item={id='probe.a',category='独立测试',group='实验',label='数量',kind='number',min=1,max=9,step=2,
 get=function() return n end,set=function(v)n=v end,reset=function()n=3 end}
assert(R.register(item))
assert(not R.register(item))
assert(#R.list('独立测试')==1 and R.categories()[1]=='独立测试')
for _,x in ipairs({0,2,10,0/0,'3',math.huge}) do assert(not R.apply(item.id,x) and n==3) end
assert(R.apply(item.id,7) and R.read(item.id)==7)
assert(R.register{id='probe.b',label='故障',group='实验',category='独立测试',kind='action',run=function()error('broken')end})
assert(not R.apply('probe.b') and not R.enabled('probe.b'))
assert(R.apply(item.id,5))
assert(R.resetGameplay() and n==3)
assert(R.unregister(item.id) and R.unregister('probe.b') and #R.categories()==0)
assert(R.register(item) and R.read(item.id)==3)
print('PASS registry')
assert(not R.install(item) and not R.install({id='bad'}))
assert(R.apply('probe.a',5) and n==5)
