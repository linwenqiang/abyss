local data=require 'ui_v4'
local art=data.atlas
local meme=require 'meme'
local health=require 'structure_health'
local keys={}
GameAPI.set_layout_clipping_enable=function(_,_,enabled) assert(enabled) end
local paint,blocked=fieldHud(playerObj,function(k) keys[#keys+1]=k end)
local function show(kind)
    local asset=kind and {kind=kind,hp=22,maxHp=100,spec=B[kind],state='完工',socket='Z'}
    paint('prep','idle',kind or 'hero',121,0,false,false,false,0,nil,2,0,nil,false,nil,nil,
        {heroMax=320,asset=asset,woodStock=4})
end
local function visible(n)
    return n._vis and (not n._parent or visible(n._parent))
end
local function find(name)
    for _,n in pairs(uiPool) do
        if visible(n) and n._img==art[name].id then return n end
    end
    error('missing '..name)
end
local function emit(state)
    for _,n in pairs(uiPool) do
        if visible(n) and n._img and n._img>=134291000 and n._img<=134291039 then
            local x,y=n._x,n._y
            local parent=n._parent
            while parent and parent._parent do
                x,y=x+parent._x,y+parent._y
                parent=parent._parent
            end
            print('DRAW',state,n._img,x,y,n._w,n._h,n._intercept)
        end
    end
end
show()
emit('hero')
for _,a in ipairs(B.actions) do
    if a.kind then
        local n=find(a.art)
        assert(n._intercept)
        n._events['fast:左键-按下']()
        assert(keys[#keys]==a.key)
        n._events['鼠标-移入']()
        assert(not find('slot_hover_highlight')._intercept)
        n._events['左键-按下']()
        assert(not find('slot_selected_cyan')._intercept)
    end
end
assert(table.concat(keys)=='QW')
show('wall')
emit('wall')
for _,name in ipairs({'action_repair','action_dismantle'}) do
    find(name)._events['fast:左键-按下']()
end
assert(table.concat(keys)=='QWRD')
show('tower')
assert(find('portrait_tower'))
step(.1)
for line in io.lines(arg[7]) do
    local x,y,expected=line:match('(%S+) (%S+) (%S+)')
    mouseUi.x,mouseUi.y=tonumber(x),tonumber(y)
    local hit,socket=blocked()
    assert((socket or (hit and -1 or 0))==tonumber(expected),line..' got '..tostring(socket or hit))
end
local w={x=0,y=0,hp=70,maxHp=100,socket='Z'}
health.draw(playerObj,{w},nil,1,.05)
assert(find('hp_fill_green'))
w.hp=22
w.job={action='维修',work=.8,duration=40,ticks=16}
health.draw(playerObj,{w},nil,1.05,.05)
for _,name in ipairs({'hp_fill_red','hp_damage_tail','hp_danger_corner','icon_wrench_green','meme_thorn_amber'}) do
    assert(not find(name)._intercept)
end
local fill=find('progress_repair_fill')
assert(math.abs(fill._parent._w/fill._w-.4)<1e-6)
w.job.action='拆除'
health.draw(playerObj,{w},nil,1.1,.05)
assert(find('progress_dismantle_stripe') and find('icon_hammer_red'))
health.hide()
assert(not visible(fill))
