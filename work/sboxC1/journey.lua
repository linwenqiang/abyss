emit('ET_GAME_INIT',{})
advance(1.45)
local cfg=require 'sandbox'
local wall=require 'wall'
local grove=require 'grove'
local function ok(test,name)
    assert(#errors==0,table.concat(errors,'/'))
    assert(not any_log('_ERROR '),name)
    assert(test,name)
    print('PASS '..name)
end
local function btn(k) key(k);advance(.15) end
local function route(x,y) wx,wy=x,y;advance(.08) end
local function point(x,y) return y3.point.create(x,y) end
local function L(x,y) route(x,y);left(x,y);advance(.09) end
local function R(x,y) route(x,y);ground(x,y);advance(.11) end
local function travel(h,seconds)
    for i=1,math.ceil(seconds/.05) do
        if h.cmd=='move' and h.dest then h.pos=h.dest end
        advance(.05)
    end
end
local function foes()
    local result={}
    for _,u in ipairs(units) do if u.owner==31 and u.exist and u.hp>0 then result[#result+1]=u end end
    return table.unpack(result)
end
local h=units[1]
ok(view.stage=='ready' and h.hp==420 and wall.wood()==5 and #grove.nodes==3,'start hero wood HUD')
btn('F7');ok(lab.open and not panel.open and has('沙盒规则') and not has('验收清单'),'F7 common rules')
btn('F8');ok(not lab.open,'F8 closes same panel')
btn('F8');ok(lab.open and not panel.open and has('重开本局'),'F8 replaces old page')
btn('ESCAPE');ok(not lab.open,'ESC dismiss')
R(-765,105);travel(h,3.35)
ok(wall.wood()==7 and view.order=='harvest','manual harvest twice')
R(-260,105);travel(h,1.7)
ok(wall.wood()==7 and not grove.active,'movement stops harvest')
btn('B');btn('Q');btn('T')
L(275,225)
held[y3.const.KeyboardKey.LSHIFT]=true
L(425,225)
held[y3.const.KeyboardKey.LSHIFT]=false
ok(wall.queueCount()==2 and wall.wood()==5,'Shift reserves both')
travel(h,5.2)
ok(wall.count()==2 and countCells()==6 and wall.wood()==5,'two paid wall segments')
R(-900,425)
btn('B');btn('D');L(25,25);travel(h,3)
ok(wall.count('tower')==1 and wall.wood()==1,'tower charged once')
if view.build then btn('B') end
act('wood','world')
btn('B');btn('E');L(-625,325);travel(h,3.6)
ok(wall.count('station')==1 and wall.wood()==8 and grove.rate==2.5,'station handoff at 2.5/minute')
if view.build then btn('B') end
R(-260,105);travel(h,24.2)
ok(wall.wood()==9,'auto wood even away')
btn('KEY_2');btn('SPACE')
local a,b=foes()
ok(a and b and view.info.alive==2,'same session spawn 2')
a.pos=point(-405,50);b.pos=point(-395,114)
R(-405,50)
ok(h.cmd==a,'geometry first enemy')
route(-395,114);ground(-395,114);pick(a);advance(.13)
ok(h.cmd==b and any_log('SWITCH round='),'visible B wins conflicting native A')
local function guard(target)
    adjustedDamage=nil
    emit('ET_UNIT_BE_HURT_BEFORE_APPLY',{__damage=48,__source_unit=h,__target_unit=target,__unit_id=target.id})
    return adjustedDamage
end
ok(guard(a)==0 and guard(b)~=0,'only B allowed to take player damage')
advance(1.55)
ok(a.hp<162 or b.hp<162,'tower hit')
local ta,tb=a.hp,b.hp
L(b.pos:get_x(),b.pos:get_y())
local vals=cfg.selected.values
vals.attack=31;editValue('scorp','attack',31,15,'single')
ok(b.attrs['物理攻击']==31 and a.attrs['物理攻击']==15 and cfg.scorp.attack==15,'individual scope')
act('clear','world');advance(.23)
ok(view.stage=='ready' and not foes() and wall.count()==2,'clear without losing buildings')
cfg.wave.kind=4;cfg.wave.count=3;editValue('wave','count',3,2,'all')
act('spawn','wave');advance(.3)
local c,d,e=foes()
ok(e and c.hp==162 and d.hp==58 and e.hp==98,'mixed three')
btn('R')
ok(not foes() and countCells()==0 and wall.wood()==5 and wall.count('station')==0 and #grove.nodes==3,'reset clears map and keeps template')
ok(not any_log('MODEL_ERROR') and not any_log('HUD_ERROR'),'no reported display errors')
print('PASS sandbox journey')
