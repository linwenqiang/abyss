package.path='src/?.lua;'..package.path
local sound=require 'combat_sound'
local history={}
log={info=function() end}
GameAPI={
    play_3d_sound_for_player=function(player,id,p,h,a,b,ensure,loop,volume)
        assert(player==1 and p==8 and ensure and not loop and volume>0)
        history[#history+1]={3,id}
        if id~=100008 then return {} end
    end,
    play_sound_for_player=function(player,id,loop,a,b,volume)
        assert(player==1 and not loop and volume>0)
        history[#history+1]={2,id}
        return {}
    end,
}
sound.setup({handle=1})
local p={handle=8}
for _,name in ipairs({'fin','ram','charge','burst','blast','hurt','death','snap','expose','bell'}) do
    sound.play(name,p,1)
    sound.play(name,p,1.01)
end
assert(#history==10 and history[8][1]==3 and history[8][2]==100008 and history[9][2]==100013)
sound.setup(nil)
sound.play('ram',p,4)
assert(#history==10)
local skills=require 'boss_skills'
local boss=require('bestiary').kinds.boss.boss
local first=boss.phases[1].skills
local a=skills.area(first[1],0,0,0,1)
assert(skills.inside(a,205,620) and not skills.inside(a,206,620) and not skills.inside(a,0,621))
local c=skills.area(first[2],0,0,0,0)
assert(skills.inside(c,680,0) and not skills.inside(c,681,0))
local fan=skills.area(boss.phases[2].skills[1],0,0,1,0)
assert(skills.inside(fan,535,0) and not skills.inside(fan,536,0))
assert(skills.inside(fan,100,110) and not skills.inside(fan,100,112))
for _,area in ipairs({a,c,fan}) do
    skills.lines(area,function(x,y,u,v,edge)
        if edge then assert(skills.inside(area,x,y) and skills.inside(area,u,v)) end
    end)
end
print('PASS 9403 sound route, throttle, nil handle, reset and warning boundaries')

local fx=require 'combat_fx'
local scale
local w={spec={scale=3},visualScale=2,unit={set_scale=function(_,x) scale=x end}}
w.breath=.97
fx.structureScale(w,1)
assert(scale==1.94)
fx.shake(w,1)
fx.structureScale(w,1.018)
assert(scale>1.94 and scale<=2)
fx.structureScale(w,1.054)
assert(scale<1.94)
fx.structureScale(w,1.3)
assert(scale==1.94)
w.visualScale=3
fx.structureScale(w,2)
assert(math.abs(scale-2.91)<1e-6)
print('PASS adjacent HollowCairn breath, impact, recovery and neighbour removal')
