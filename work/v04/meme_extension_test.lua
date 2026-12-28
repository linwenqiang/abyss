-- 只在第二个离线进程中注册，不向生产包加入新模因或素材。
local registry=require 'meme_catalog'
local variants={'J','K','H','N','P','U'}
for i,key in ipairs(variants) do
    registry.register{
        id='extra'..i,key=key,name='探针'..i,badge='icon_element_cyan',elite='bell',initial=1,
        base={health=1.5},hero={speed=70},enemy={moveRate=1.1},
        help={'耐久 +50%','移速 +70','移速 +10%','与生机扩大修复范围'},
    }
end
table.insert(registry.reactions,{target='base',need='JE',set={healRadius=710}})
table.insert(registry.reactions,{target='base',need='JG',set={loads=3,gatherRadius=1250}})
assert(not pcall(registry.register,registry.byKey.J))
assert(not pcall(registry.register,{key='Q'}))
-- run after startup
local meme=require 'meme'
local R=require 'debug_registry'
local ctl=AbyssV01Debug.command
assert(#meme.keys==14 and meme.pages()==3 and findUiText('翻页 1/3'))
local function button(text)
    for _,n in pairs(uiPool) do
        if n._text==text and n._parent and n._parent._intercept then
            assert(n._parent._events['fast:左键-按下'])()
            step(.08)
            return
        end
    end
    error('missing '..text)
end
button('翻页 1/3')
assert(findUiText('翻页 2/3'))
local hero
for _,u in pairs(units) do if u:get_key()==520010 then hero=u end end
for index,key in ipairs(variants) do
    if index==5 then button('翻页 2/3') end
    local cell=(index+1)%6+1
    assert(meme.bag[key]==1 and meme.pageKey(cell)==key)
    local r=require('ui_v4').inventory[cell]
    local lines=assert(require('tooltip').read(r[1]+50,941-r[2]-17,1672))
    assert(lines[1]:find('探针'..index) and lines[5]:find('修复'))
    ctl('KEY_5') -- explicitly choose the hero slot before equipping by key
    fireEvent('键盘-按下:'..key)
    assert(hero:get_attr('移动速度')==520)
    ctl('V')
    assert(hero:get_attr('移动速度')==450)
    assert(R.apply('game.extra'..index))
    assert(meme.bag[key]==2)
end
button('翻页 3/3');button('翻页 1/3');button('探针1 ×2')
ctl('KEY_6')
assert(meme.has(meme.hero,'J'))
local k=require('tide').elite('J')
assert(k.id=='bell' and math.abs(k.speed-231)<.0001)
meme.drop(k);meme.drop(k)
assert(meme.bag.J==2)
local w={hp=112,maxHp=144}
meme.swap(w,'J')
assert(w.hp==168 and w.maxHp==216)
meme.grant('E')
meme.swap(w,'E',nil,2)
assert(meme.healRadius(w)==710)
meme.swap(w,'V')
assert(w.hp==112 and w.maxHp==144 and meme.healRadius(w)==450)
meme.retire(w)
local grove,wall=require 'grove',require 'wall'
local farm={x=-260,y=105,hp=144,maxHp=144}
meme.swap(farm,'J')
meme.swap(farm,'G',nil,2)
assert(meme.effects(farm).loads==3 and meme.description(farm):find('3 份'))
local initial=wall.wood()
grove.step(nowTime,{farm})
grove.step(nowTime+1.5,{farm})
local sources=0
for _,n in ipairs(grove.nodes) do
    assert(n.total<=1)
    if n.total==1 then sources=sources+1 end
end
assert(sources==3 and wall.wood()==initial+3)
meme.retire(farm)
assert(R.apply('game.empty') and meme.bag.U==0)
assert(R.apply('game.defaults') and meme.bag.J==1 and meme.page==1)
print('PASS 9201 injected 9th through 14th memes, hotkeys, help, three bag pages, F8, hero speed, enemy stats, one-time loot, JE and three-source JG reactions')
