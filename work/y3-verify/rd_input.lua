-- Test-copy input and passive observations. The private window transports x/y.
-- The scene never assigns a screen or world coordinate to this module.
local M={x=1280,y=720,nodes={},packets=0,buttons=0,ups=0,keys=0}
local function logEvent(fmt,...)
    log.info('[Y3RD] '..string.format(fmt,...))
end
local function now() return y3.game.current_game_run_time() end

function M.bind(player)
    local bits,n
    y3.game:event('本地-键盘-按下','P',function(_,d)
        if d.player==player then bits,n=0,0 end
    end)
    for i=1,8 do
        local symbol=('HIJKLNOU'):sub(i,i)
        y3.game:event('本地-键盘-按下',symbol,function(_,d)
            if d.player~=player or not bits then return end
            bits,n=bits*8+(i-1),n+1
            if n<8 then return end
            local x,y=bits//4096,bits%4096
            bits=nil
            if x>=2560 or y>=1440 then logEvent('FRAME_ERROR cursor range');return end
            M.x,M.y=x,y
            M.packets=M.packets+1
            logEvent('RD_CURSOR n=%d t=%.3f x=%d y=%d',M.packets,now(),x,y)
        end)
    end
end
function M.uv() return M.x/2560,1-M.y/1440 end

-- Newton solve a point on the flat test map. Reproject it through this frame's
-- Y3 camera. No hard-coded isometric scale or direct target/unit selection.
function M.project(x,y)
    local a,b=y3.game.world_pos_to_camera_pos(y3.point.create(x,y))
    return a,1440-b
end
function M.ground()
    local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
    local x,y=c:get_x(),c:get_y()
    for _=1,6 do
        local a,b=M.project(x,y)
        local dx,dy=M.x-a,M.y-b
        if dx*dx+dy*dy<.04 then return y3.point.create(x,y) end
        local u,v=M.project(x+20,y)
        local w,z=M.project(x,y+20)
        u,v,w,z=u-a,v-b,w-a,z-b
        local det=u*z-w*v
        if math.abs(det)<.001 then break end
        x,y=x+20*(z*dx-w*dy)/det,y+20*(u*dy-v*dx)/det
    end
    local a,b=M.project(x,y)
    if (a-M.x)^2+(b-M.y)^2<=1 then return y3.point.create(x,y) end
end

function M.register(node,key,enabled)
    M.nodes[key]={node=node,enabled=enabled}
end
function M.rect(node)
    local w,h=node:get_real_width(),node:get_real_height()
    return node:get_absolute_x(),1440-node:get_absolute_y()-h,w,h
end
local function button()
    local hit
    for key,entry in pairs(M.nodes) do
        local node=entry.node
        if entry.enabled() and node:is_real_visible() then
            local x,y,w,h=M.rect(node)
            if M.x>=x and M.x<x+w and M.y>=y and M.y<y+h then
                if hit then error('ambiguous control') end
                hit=node
                logEvent('RD_WIDGET t=%.3f key=%s id=%s x=%.2f y=%.2f w=%.2f h=%.2f',
                    now(),key,tostring(node.handle),x,y,w,h)
            end
        end
    end
    return hit
end

-- Only on actual synced button transitions, at the event-to-game boundary.
-- Raw Y3 values remain logged. Native UI occlusion is outside this bridge.
function M.packet(d,buttonName,action)
    local down=action=='down'
    if down then M.buttons=M.buttons+1 else M.ups=M.ups+1 end
    local target=down and buttonName=='LEFT' and button()
    local hit=not not target
    local p=not hit and M.ground() or nil
    local rawX=GameAPI.get_local_player_ui_pos_x()
    local rawY=GameAPI.get_local_player_ui_pos_y()
    logEvent('RD_BUTTON n=%d t=%.3f button=%s action=%s rawX=%s rawY=%s swallowed=%s x=%d y=%d wx=%.2f wy=%.2f widget=%s',
        M.buttons,now(),buttonName,action,tostring(rawX),tostring(rawY),tostring(d.is_click_swallowed_by_ui),
        M.x,M.y,p and p:get_x() or -9999,p and p:get_y() or -9999,tostring(hit))
    if target then
        target:send_event(string.format('$fast_event:%s@%s','左键-按下',target.handle))
    end
    return {player=d.player,pointing_world_pos=p,is_click_swallowed_by_ui=hit}
end
function M.key(key)
    M.keys=M.keys+1
    logEvent('RD_KEY n=%d t=%.3f key=%s',M.keys,now(),key)
end
function M.widgetCommand(k)
    logEvent('RD_COMMAND t=%.3f key=%s',now(),k)
end
function M.tip(tip,node)
    M.tooltip=tip and tip[1] or '-'
    M.tipNode=node
end
function M.boxes(pool,labels,used,count)
    M.pool,M.labels,M.used,M.count=pool,labels,used,count
end
function M.observe(shot)
    local function box(node,kind,i)
        if not node:is_real_visible() then return end
        local x,y,w,h=M.rect(node)
        logEvent('RD_BOX shot=%d kind=%s i=%d x=%.2f y=%.2f w=%.2f h=%.2f value=%s',
            shot,kind,i,x,y,w,h,node.rdKind or node.rdValue or '-')
    end
    for i=1,M.used or 0 do box(M.pool[i],'sprite',i) end
    for i=1,M.count or 0 do box(M.labels[i],'text',i) end
    if M.tipNode then box(M.tipNode,'tip',1) end
end
function M.combat(u,w,hit)
    local k=require('tide').get(u)
    M.actor,M.target,M.attackTime=u,w,hit.time
    logEvent('RD_SWING t=%.3f actor=%d target=%d seq=%d due=%.3f interval=%.4f peak=%s model=%s',
        hit.time,u:get_id(),w.id,hit.seq,hit.due,hit.interval,tostring(k and k.peak),tostring(u:get_model()))
end
return M
