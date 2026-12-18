-- Use shipping SDK's Y3 ground adapter, event decoder, damage interface and, for local mode, client timer.
-- Only native calls, UI nodes, simple kinematics and game time are simulated.
local scenario,baseline=arg[10],arg[11]=='baseline'
local function nativePoint(p) return y3.point.create(p.x,p.y) end
local gridMock=y3.ground
local fault,modelFault
function GameAPI.get_point_ground_collision(h)
    return gridMock.get_collision(nativePoint(h))
end
function GameAPI.set_point_collision(h,on,land,air)
    if fault=='collision' and on and countCells()==4 then error('Injected collision fault') end
    return gridMock.set_collision(nativePoint(h),on,land,air)
end
y3.ground=require 'y3.game.ground'
local createModel=GameAPI.create_model_on_point
local function preview(key,p,angle)
    if modelFault=='nil' then return nil end
    if modelFault=='error' then error('Injected display model failure') end
    return createModel(key,p,angle)
end
local oldCreate=y3.unit.create_unit
y3.unit.create_unit=function(owner,key,point,angle)
    if fault=='spawn' and key==520002 then return nil end
    local u=oldCreate(owner,key,point,angle)
    u.start=point
    u.owner=owner
    u.issued={}
    local walk,attack,stop=u.move_to_pos,u.attack_target,u.stop
    function u:move_to_pos(dest,range)
        self.issued[#self.issued+1]={kind='walk',dest=dest,t=now}
        return walk(self,dest,range)
    end
    function u:attack_target(target,range)
        assert(target and target.exist and target.hp>0,'issued an attack against a dead or missing target')
        self.issued[#self.issued+1]={kind='attack',target=target,t=now}
        return attack(self,target,range)
    end
    function u:stop()
        self.issued[#self.issued+1]={kind='stop',t=now}
        return stop(self)
    end
    return u
end
-- Observe exactly the values handed to the live HUD. All HUD methods still run.
local view={}
local mount=require 'field_hud'
package.loaded.field_hud=function(...)
    local paint,blocked=mount(...)
    return function(stage,order,selected,hp,bhp,aim,hunting,building,...)
        view.stage,view.order,view.selected,view.hp,view.bhp,view.aim,view.build=stage,order,selected,hp,bhp,aim,building
        return paint(stage,order,selected,hp,bhp,aim,hunting,building,...)
    end,blocked
end
