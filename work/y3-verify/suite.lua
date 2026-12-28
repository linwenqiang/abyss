-- Appended only to an isolated Native-9101 test copy. No calls to command,
-- queue, click, wall.place/unlock or meme.swap. Inputs must return via the game.
do
    local rd=require 'rd_input'
    local registry=require 'debug_registry'
    local mode='@@MODE@@'
    local seq,shot,idx=0,0,0
    local tick=0
    local cells={}
    local function mark(checkpoint,sample)
        local bytes={@@RUN_BYTES@@,checkpoint,sample}
        local crc=0
        for _,b in ipairs(bytes) do crc=(31*crc+b)%251 end
        bytes[7]=crc
        for j,node in ipairs(cells) do
            local on=(bytes[math.ceil(j/8)]>>(j-1)%8)&1
            if on~=node.rdBit then
                node.rdBit=on
                if on==1 then node:set_image_color(255,16,192,255)
                else node:set_image_color(0,245,205,255) end
            end
        end
    end
    local function marker()
        local root=y3.ui.get_ui(player,'CommandHUD')
        for i=1,56 do
            local n=root:create_child('图片')
            n:set_image(require('ui_images').white)
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_z_order(126)
            n:set_pos(237+(i-1)*6,1052)
            n:set_ui_size(5,7)
            n:set_visible(true)
            cells[i]=n
        end
        mark(0,0)
    end
    local stopped,observing=false,false
    local actions={}
    local function add(task) actions[#actions+1]=task end
    local function later(dt,fn)
        y3.timer.wait(dt,function()
            if stopped then return end
            local ok,err=xpcall(fn,debug.traceback)
            if not ok then stopped=true;trace('FRAME_ERROR %s',err) end
        end)
    end
    local function nextStep()
        idx=idx+1
        if actions[idx] then actions[idx]() end
    end
    local function stat(name)
        local first,second=wall.structures()[1],wall.structures()[2]
        local cur=wall.selection()
        local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
        local p=hero:get_point()
        local function slots(w)
            if not w then return '-' end
            local values={}
            for _,s in ipairs(meme.slots(w)) do values[#values+1]=(s.open and (s.item or '_') or '#') end
            return table.concat(values)
        end
        local x,y=rd.uv()
        local _,socket=hudBlocked()
        trace('RD_STATE name=%s t=%.3f n=%d round=%d stage=%s wood=%d count=%d build=%s order=%s selected=%s asset=%s hero=%d hx=%.1f hy=%.1f speed=%.2f heroSlots=%s a=%s b=%s woodOps=%d bagX=%d bagG=%d pick=%s hp=%s target=%s hover=%s socket=%s tip=%s camX=%.1f camY=%.1f distance=%d cursor=%d,%d hits=%d',
            name,now(),seq,round,stage,wall.wood(),wall.count(),tostring(building),order,selected,tostring(cur and cur.id or '-'),
            hero:get_id(),p:get_x(),p:get_y(),hero:get_attr('移动速度','基础'),slots(meme.hero),slots(first),slots(second),#wall.ledger(),meme.bag.X,meme.bag.G,
            arming or '-',tostring(first and first.hp or '-'),tostring(focus and focus:get_id() or '-'),tostring(hovered and hovered:get_id() or '-'),
            tostring(socket or '-'),(rd.tooltip or '-'):gsub('%s+','_'),c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'),rd.x,rd.y,#wall.hits())
    end
    local function input(name,op,x,y,wait)
        add(function()
            local aimX,aimY=x,y or 0
            if type(x)=='function' then aimX,aimY=x() end
            aimX,aimY=math.floor(aimX+.5),math.floor(aimY+.5)
            local k,p,b=rd.keys,rd.packets,rd.ups
            seq=seq+1
            local deadline=now()+2.4
            trace('LAB_INPUT %d %s %d %d',seq,op,aimX,aimY)
            local function poll()
                local ready=op=='key' and rd.keys==k+1 or op~='key' and rd.packets==p+1 and (op=='cursor' or rd.ups==b+1)
                if not ready then
                    assert(now()<deadline,('no receipt %s keys=%s packets=%s up=%s'):format(name,rd.keys,rd.packets,rd.ups))
                    later(.033,poll);return
                end
                assert(op=='key' or (rd.x==aimX and rd.y==aimY),'client coordinate mismatch')
                later(wait or .115,function() stat(name);nextStep() end)
            end
            later(.033,poll)
        end)
    end
    local function key(name,k,wait) input(name,'key',k,0,wait) end
    local function ground(x,y) return function() return rd.project(x,y) end end
    local function enemyPoint()
        local p=assert(enemies[1]):get_point()
        return rd.project(p:get_x(),p:get_y())
    end
    local lastRequest=-2
    local function frame(name)
        add(function()
            shot=shot+1
            mark(shot,0)
            local full=mode~='fast' or name=='start' or name=='reset'
            later(full and math.max(.13,lastRequest+1.23-now()) or .13,function()
            local w,h=dimensions()
            assert(w==2560 and h==1440,'viewport')
            local c=y3.point.get_by_handle(GameAPI.get_local_player_camera_focus())
            rd.observe(shot)
            trace('P0SHOT %d %.3f %d %d %s %s %.1f %.1f %d',shot,now(),w,h,name,full and 'full' or 'roi',c:get_x(),c:get_y(),y3.camera.get_attr_integer('focus_distance'))
            if full then
                GameAPI.screenshot_func_for_lua('mcp_screenshots',string.format('@@PREFIX@@%04d',shot),w,h)
                lastRequest=now()
            end
            later(full and .47 or .17,nextStep)
            end)
        end)
    end
    local function waitFor(name,ready,seconds,pause)
        add(function()
            local deadline=now()+seconds
            local function poll()
                if ready() then later(pause or .12,function()stat(name);nextStep()end);return end
                assert(now()<deadline,'timeout '..name)
                later(.05,poll)
            end
            poll()
        end)
    end
    local function track()
        if not observing then return end
        local u=enemies[1]
        if live(u) and shot==5 then
            tick=tick+1
            assert(tick<256,'attack observation timed out')
            mark(5,tick)
            local p=u:get_point()
            local x,y=rd.project(p:get_x(),p:get_y())
            local w=rd.target
            local k=tide.get(u)
            trace('RD_TICK i=%d t=%.3f actor=%d model=%s x=%.2f y=%.2f px=%.2f py=%.2f yaw=%.2f tx=%s ty=%s target=%s pose=%s moving=%s hp=%s hits=%d',
                tick,now(),u:get_id(),tostring(u:get_model()),p:get_x(),p:get_y(),x,y,u:get_facing(),tostring(w and w.x or '-'),tostring(w and w.y or '-'),
                tostring(w and w.id or '-'),tostring(k and k.pose or '-'),tostring(u:is_moving()),tostring(w and w.hp or '-'),#wall.hits())
        end
        later(.033,track)
    end

    add(function()
        rd.bind(player)
        marker()
        assert(registry.apply('game.pause',true))
        assert(registry.apply('game.first',1))
        assert(registry.apply('build.showHealth',true))
        trace('RD_BEGIN mode=%s fixture=pause,first1,showHealth',mode)
        stat('initial')
        later(.2,nextStep)
    end)
    frame('start')
    input('hoverX','cursor',1744,1276,.2)
    frame('tooltip')
    input('pickX','tap',1744,1276)
    input('equipX','tap',2185,1137)
    key('removeX',86)
    key('slot2',54)
    key('equipG',71)
    input('removeG','tap',2392,1137)
    input('home','cursor',1280,720)
    key('previewA',81)
    key('rotateA',84)
    input('placeA','tap',ground(225,125))
    waitFor('builtA',function() return wall.count()==1 end,4)
    key('heroA',112)
    input('previewB','tap',988,1295)
    input('placeB','tap',ground(225,-175))
    waitFor('builtB',function() return wall.count()==2 end,4,.3)
    input('selectA','tap',ground(225,125))
    input('hover3','cursor',2291,1085,.2)
    frame('price')
    input('edge3','tap',2260,1085)
    -- The identical second attempt isolates a dead edge from later checks. The
    -- first attempt is always graded before the player reselects the building.
    input('refocusA','tap',ground(225,125))
    input('center3','tap',2291,1085)
    input('denied4','tap',2291,1318)
    key('slot3',55)
    key('towerX',88)
    input('inspect','cursor',1280,720,.2)
    frame('built')
    key('towerV',86)
    key('heroB',112)
    input('rightMove','rmb',ground(-425,105),0,.8)
    input('pan','cursor',2543,720,.32)
    input('panStop','cursor',1280,720,.24)
    key('center1',112,.04)
    key('center2',112,.27)
    frame('center')
    add(function() observing=true;track();nextStep() end)
    key('wave',32)
    input('hoverEnemy','cursor',enemyPoint)
    input('chooseEnemy','tap',enemyPoint)
    key('enemyV',86)
    key('backHero',112)
    input('clearHover','cursor',1280,720)
    waitFor('strike',function() return #wall.hits()>0 end,13,.25)
    frame('impact')
    add(function()
        observing=false
        for i,row in ipairs(wall.ledger()) do
            trace('RD_WOOD i=%d reason=%s id=%s delta=%d balance=%d',i,row.reason:gsub(' ','_'),tostring(row.id or '-'),row.delta,row.balance)
        end
        assert(registry.apply('game.restart'))
        later(.5,function() stat('reset');nextStep() end)
    end)
    frame('reset')
    add(function()
        trace('RD_END t=%.3f keys=%d buttons=%d ups=%d packets=%d',now(),rd.keys,rd.buttons,rd.ups,rd.packets)
        later(.65,function() trace('ISOLATED_COMPLETE suite') end)
    end)
    later(1.95,nextStep)
end
