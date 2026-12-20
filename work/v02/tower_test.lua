local T=require 'tower'
local function key(k) fireEvent('键盘-按下:'..k,{player=playerObj});step(.1) end
local h
for _,u in pairs(units) do if u._key==520010 and u:is_alive() then h=u end end
local images=require 'ui_images'
local panel=require 'camera_panel'
local function visibleImage(id)
    assert(id)
    for _,n in pairs(uiPool) do
        if n._vis and n._img==id then return n end
    end
    error('missing visible image '..id)
end
local function expectText(parent,text)
    for _,n in ipairs(parent._children) do
        if parent._vis and n._vis and n._text==text then return n end
    end
    error('missing visible text '..text..' under '..parent._name)
end
local function openTune()
    key('F8')
    assert(panel.open and panel.page=='tune')
    return visibleImage(images[require('ui29').pages.tune.layers[1].key])
end
local function tuneClick(root,x,y)
    local s=math.min(ww/1672,wh/941)
    mouseUi.x,mouseUi.y=1-(1672-x)*s/ww,1-y*s/wh
    step(.05)
    root._events['左键-按下']()
    assert(panel.captured)
    root._events['左键-抬起']()
    mouseUi.x,mouseUi.y=.5,.5
    step(.12)
end
assert(h:get_attr('物理攻击')==48)
assert(_G.AbyssV01Debug.state().power==48)
local deck=visibleImage(images.deck)._parent
local attackRow=expectText(deck,'48')
expectText(openTune(),'主角攻击 48')
key('F8')
local site=makePt(225,125)
mousePos.x,mousePos.y=225,125
key('KEY_3')
wall.setWood(1)
key('Q')
local w,r,why,ghost=T.circle()
assert(w and r==600 and why and ghost and #w.cells==9)
assert(not wall.place(site,function()end) and wall.wood()==1)
key('ESCAPE')
assert(not T.circle())
wall.setWood(2)
key('Q')
assert(wall.kind()=='tower' and wall.place(site,function()end))
assert(wall.wood()==0)
key('ESCAPE');wall.cancel()
assert(wall.wood()==2)
key('Q')
local ok=false
assert(wall.place(site,function(done) ok=done end))
step(3.5)
assert(ok and wall.wood()==0 and wall.count('tower')==1,'tower not built')
local part=assert(wall.towerAt(site))
assert(part.mast._radius==0 and part.bow._radius==0 and not part.spec.blocks)
assert(wall.lineClear(makePt(0,125),makePt(500,125)))
T.select(part)
assert(T.circle()==part)
wall.addWood(2)
assert(wall.begin(playerObj,h,'tower'))
local other,_,reason=T.circle()
assert(other~=part and reason and not wall.place(site,function()end))
wall.cancel()
assert(T.circle()==part and wall.wood()==2)
local a=makeUnit({},520020,makePt(824,125),0)
local b=makeUnit({},520020,makePt(826,125),0)
local allUnits=units
local units={a,b}
assert(T.nearest(part,units)==a)
a:set_point(makePt(825,125))
assert(T.nearest(part,units)==a)
T.tick({part},units,0,true)
assert(a:get_hp()==145)
T.tick({part},units,.999,true)
assert(a:get_hp()==145)
T.tick({part},units,1,true)
assert(a:get_hp()==130)
b:set_point(makePt(320,125))
T.tick({part},units,1.5,true)
assert(b:get_hp()==160)
T.tick({part},units,2,true)
assert(b:get_hp()==145)
b._alive=false
a:set_point(makePt(826,125))
assert(not T.nearest(part,units))
T.tick({part},units,3,true)
assert(a:get_hp()==130)
local tune=openTune()
tuneClick(tune,1216,351)
tuneClick(tune,1216,445)
expectText(tune,'射程 650')
key('F8')
assert(B.tower.radius==650 and B.tower.damage==20)
T.select(part)
assert(wall.begin(playerObj,h,'tower'))
local ghost650,r650,_,preview650=T.circle()
assert(ghost650~=part and preview650 and r650==650)
wall.cancel()
assert(T.circle()==part and select(2,T.circle())==650)
a:set_point(makePt(part.x+651,part.y))
T.tick({part},units,3,true)
assert(a:get_hp()==130 and not T.nearest(part,units))
a:set_point(makePt(part.x+650,part.y))
T.tick({part},units,3.01,true)
assert(a:get_hp()==110)
resetHook()
step(1.2)
assert(not part.bow:is_exist() and not part.mast:is_exist() and not T.circle() and wall.count('tower')==0)
assert(B.tower.radius==600 and B.tower.damage==15 and a:get_hp()==110)
print('PASS tower build, refund, walk, selection, 599/600/601, cooldown, retarget, tuning, reset')

local function gesture(button,p,u,swallowed)
    fireEvent('鼠标-按下:'..button,{player=playerObj,pointing_world_pos=p})
    if u then fireEvent('鼠标-按下单位:'..button,{player=playerObj,unit=u}) end
    fireEvent('鼠标-抬起:'..button,{player=playerObj,is_click_swallowed_by_ui=swallowed})
    step(.12)
end
_G.AbyssV01Debug.command('INTERNAL_NEXT_WAVE')
local foe
for _,u in pairs(allUnits) do
    if u:is_alive() and u._key==520010 then h=u end
    if u:is_alive() and u._key==520020 and u:get_hp()==162 then foe=u end
end
assert(foe)
key('KEY_3')
key('Q')
gesture('RIGHT',foe:get_point(),foe)
assert(h._target==foe and not T.circle(),'preview right-click should attack')
-- 模拟无减伤普攻，以真实指令目标执行伤害前后回调。引擎实扣另由实机核对。
local target=h._target
local hit={source_unit=h,target_unit=target,damage=h:get_attr('物理攻击')}
hit.damage_instance={set_damage=function(_,value) hit.damage=value end}
local before=target:get_hp()
fireEvent('单位-受到伤害时',hit)
h:damage{target=target,damage=hit.damage}
fireEvent('单位-受到伤害后',hit)
assert(before-target:get_hp()==48,'simulated unarmored basic attack')
print('PASS builder attribute, deck, F8, simulated basic attack HP delta=48')
key('Q')
gesture('LEFT',site,nil,true)
assert(wall.wood()==2 and T.circle(),'swallowed release should not place')
gesture('LEFT',site)
assert(wall.wood()==0 and not h._target,'chase interrupted construction')
gesture('RIGHT',foe:get_point(),foe)
assert(wall.wood()==2 and not h._target,'cancel must only refund')
wall.cancel()
assert(wall.wood()==2)
key('Q')
gesture('LEFT',site)
step(3.5)
local built=assert(wall.towerAt(site))
gesture('LEFT',makePt(277,125))
assert(T.circle()==built)
assert(attackRow._vis and attackRow._text=='15','tower attack in deck first row')
gesture('LEFT',makePt(278,125))
assert(not T.circle())
assert(attackRow._vis and attackRow._text=='48','builder attack restored in deck first row')
gesture('LEFT',site)
local stand=h:get_point()
h:set_point(site)
gesture('LEFT',site,h)
assert(not T.circle() and findUiText('建筑者'),'hero must win over tower')
h:set_point(stand)
gesture('LEFT',site)
wall.addWood(2)
key('Q')
B.tower.radius=650
local ghostSite,ghostRadius,blockedSite,previewing=T.circle()
assert(ghostSite~=built and ghostRadius==650 and blockedSite and previewing)
key('ESCAPE')
assert(T.circle()==built and select(2,T.circle())==650)
B.tower.radius=600
gesture('RIGHT',foe:get_point(),foe)
assert(h._target==foe and not T.circle(),'attack left stale tower selection')
key('S')
foe:set_point(site)
gesture('LEFT',site)
assert(not T.circle() and findUiText('巨蝎'))
foe:set_point(makePt(940,105))
gesture('LEFT',site)
assert(T.circle()==built)
built.bow:remove()
step(.25)
assert(not T.circle() and wall.count('tower')==0 and not findUiText('秒/击'),'dead tower left stale HUD')

resetHook()
step(.4)
local original=y3.unit.create_unit
local partial
y3.unit.create_unit=function(...)
    partial=original(...)
    function partial:set_name_show_type() error('simulate failed tower setup') end
    return partial
end
key('KEY_3')
key('Q')
gesture('LEFT',site)
step(3.5)
y3.unit.create_unit=original
assert(partial and not partial:is_exist(),'partial tower leaked')
wall.cancel()
assert(wall.wood()==2 and wall.count('tower')==0)
print('PASS chase, cancellation, input priority, destruction, failed creation refund')
