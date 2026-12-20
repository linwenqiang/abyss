-- Resource boundary replay. Seed only the last piece in the tree.
local front,tree=point(375,125),point(-765,105)
local barrier,refuge=point(-525,125),point(-1125,125)
local n,empty
at(2.8,function()
    n=assert(grove.pick(tree))
    n.left=1
    buildAt('tower',front)
end)
at(6.5,function()
    assert(wall.at(front))
    if building then command('ESCAPE') end
    interact('RIGHT',tree)
end)
at(11,function()
    assert(n.left==0 and n.empty and wall.wood()==1)
    empty=n.empty
    interact('RIGHT',point(-965,125))
end)
at(11.8,function()
    buildAt('wall',barrier)
    assert(n.left==0 and wall.wood()==0 and stage=='prep')
    trace('DRY t=%.3f empty=%.3f wave=%d',now(),empty,waveIndex)
    shot('dry')
end)
at(15,function()
    if building then command('ESCAPE') end
    assert(stage=='fight' and wall.at(barrier))
    interact('RIGHT',point(-1190,225))
end)
at(19,function()
    assert(hero:get_point():get_x()<-1030 and wall.wood()==0 and n.left==0)
    trace('RETREAT x=%.2f wood=0',hero:get_point():get_x())
end)
local regrown
for i=1,80 do at(20+i*.1,function()
    if n.left>0 and not regrown then
        regrown=now()
        trace('GROW delta=%.3f left=%d',regrown-empty,n.left)
        assert(regrown-empty>=14.999 and regrown-empty<15.25 and n.left==5)
        interact('RIGHT',tree)
    end
end) end
at(29,function()
    assert(regrown and wall.wood()>=1)
    buildAt('wall',refuge)
end)
at(33,function()
    assert(wall.at(refuge) and wall.at(barrier))
    trace('REFUGE towers=%d walls=%d wood=%d',wall.count('tower'),wall.count('wall'),wall.wood())
    shot('refuge')
end)
at(33.8,function() trace('ISOLATED_COMPLETE regrow') end)
