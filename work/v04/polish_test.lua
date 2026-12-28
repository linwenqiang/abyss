package.path='src/?.lua;'..package.path
local catalog=require 'meme_catalog'
local atlas=require('ui_v4').atlas
local ids={}
for _,k in ipairs(catalog.keys) do
    local id=assert(atlas[catalog.badges[k]]).id
    assert(not ids[id],k)
    ids[id]=k
end
assert(ids[134291061]=='O' and ids[134291062]=='L')
local layout=require('tag_layout').new(960,540)
local boxes={{430,250,100,18}}
layout.reserve(table.unpack(boxes[1]))
for _,wh in ipairs({{150,32},{130,32},{170,32},{120,44},{120,44},{74,25},{148,32},{120,44}}) do
    local w,h=table.unpack(wh)
    local x,y=layout.place(480-w/2,251,w,h)
    assert(x and y and x>=4 and x+w<=956 and y>=4 and y+h<=536)
    for _,b in ipairs(boxes) do
        assert(x>=b[1]+b[3]+2 or x+w+2<=b[1] or y>=b[2]+b[4]+2 or y+h+2<=b[2])
    end
    boxes[#boxes+1]={x,y,w,h}
end
assert(not layout.place(430,250,120,44,1))
local stream={}
script_path='./?.lua'
local token=string.rep('c',32)
package.loaded['y3.develop.arg']={lua_abyss_quit=token}
local original=io.open
io.open=function(path,mode)
    assert(mode=='ab' and path=='./abyss_mix_'..token..'.txt')
    return {write=function(_,...) stream[#stream+1]=table.concat({...}) end,flush=function() end,close=function() end}
end
local audio=require 'combat_sound'
audio.setup({})
for _,k in ipairs({'shot','wood','build','hurt','death','charge','blast','burst','ram','fin','bell','snap','expose'}) do
    local n=#stream
    audio.play(k,nil,1)
    audio.play(k,nil,1.01)
    assert(#stream==n+1 and stream[#stream]==k..'\n')
end
audio.setup(nil)
io.open=original
assert(stream[1]=='camp\n' and #stream==14)
print('PASS 8 distinct badges, 8 collocated labels clear of health bar, bounded placement, camp and 13 throttled cues')
io.open=function() return {write=function(_,...) stream[#stream+1]=table.concat({...}) end,flush=function() end,close=function() end} end
audio.setup({})
audio.play('charge',nil,5)
local area={shape='circle'}
audio.warn(area,5.3)
audio.warn(area,5.31)
audio.cancel(area)
assert(table.concat(stream,'',#stream-2)=='charge\nwarning\ncancel\n')
for _,key in ipairs({'line','fan'}) do
    audio.warn({shape=key},6)
    assert(stream[#stream]==key..'\n')
end
for _,key in ipairs({'win','lose','injury','overload','cut','slot','insert','wave','ore','fuse','breakwall','eel'}) do
    audio.play(key,nil,8)
    assert(stream[#stream]==key..'\n')
end
io.open=original
print('PASS warning not suppressed by 0.9 s charge, per cast once, cancel and gameplay cues')
