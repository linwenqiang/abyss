-- Run after the unmodified adapter's event helpers. No screenshots or engine calls.
local names={}
local align={['左']='left',['右']='right',['上']='top',['下']='bottom',['中']='center'}
for k,v in pairs(require 'ui_images') do names[v]=k end
local function capture(state)
    assert(#errors==0,table.concat(errors,'/'))
    local function dump(n)
        local l,b=bounds(n)
        local text=(n.text or ''):gsub('.',function(c)return ('%02x'):format(c:byte()) end)
        print('NODE',state,n.id,n.parent and n.parent.id or '-',visible(n) and 1 or 0,
            n.z or 0,n.x or 0,n.y or 0,n.ax or 0,n.ay or 0,n.w or 0,n.h or 0,l,b,
            n.image or 0,names[n.image] or '-',n.font or 0,align[n.halign] or 'center',align[n.valign] or 'center',
            n.red or 255,n.green or 255,n.blue or 255,n.alpha or 255,n.opacity or 255,n.intercepts and 1 or 0,text)
    end
    for _,n in pairs(ui) do dump(n) end
    for _,n in ipairs(children) do dump(n) end
end
emit('ET_GAME_INIT',{})
advance(1.45)
capture('initial')
key('F8');advance(.25)
assert(lab.open,'F8 did not open rules')
capture('F8')
if lab.fold then
    lab.fold(true);advance(.25)
    capture('fold')
    lab.fold(false);advance(.25)
end
for _,id in ipairs({'hero','wave','camera','world'}) do
    lab.close();lab.toggle(id);advance(.25)
    assert(lab.open,'failed to open '..id)
    capture(id)
end
local function tap(x,y)
    local n=press(W-(574-x)*1.08,1080-94-y*1.08)
    advance(.02);release(n);advance(.16)
end
tap(435,131);capture('presets')
tap(56,76);tap(420,131);capture('quick')
tap(210,76);tap(85,131);capture('picker')
lab.close();advance(.25)
key('B');advance(.25)
assert(not lab.open and view.build=='menu','B did not open menu')
capture('B')
key('ESCAPE');advance(.25)
key('SPACE');advance(.6)
assert(view.stage=='fight','expected fight, got '..tostring(view.stage))
capture('fight')
for _,u in ipairs(units) do if u.owner==31 and u.exist then u.pos=y3.point.create(1350,100);break end end
wx,wy=1350,100
left(1350,100);advance(.25)
lab.toggle('scorp');advance(.3);capture('enemy')
