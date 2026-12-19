local softPaused=false
GameAPI.api_soft_pause_game=function() softPaused=true end
GameAPI.api_soft_resume_game=function() softPaused=false end
local newunit=y3.unit.create_unit
function y3.unit.create_unit(p,k,pos,angle)
    local u=newunit(p,k,pos,angle)
    u.owner=p:get_id()
    u.hp=1
    u.handle={api_hide_head_bar=function() end,api_set_unit_is_mini_map_show=function() end}
    function u:replace_model(id) self.model=id end
    function u:kill_by(other) self.hp=0;emit('ET_UNIT_DIE',{__unit_id=self.id,__killer_unit=other}) end
    function u:set_point(p,smooth) self.pos=p end
    return u
end
y3.game.set_game_speed=function(v) assert(v>=.5 and v<=2) end
y3.game.set_object_color=function(u,r,g,b,a,alpha) u.opacity=alpha end
local lab=require 'lab'
local init=lab.init
local editValue,act
lab.init=function(p,s,c,a)
    function p:exit_game() GameAPI.exit_game(self.handle) end
    editValue,act=c,a
    return init(p,s,c,a)
end
local oldlog=log.info
log.info=function(s) oldlog(s);print(s) end
