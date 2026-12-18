-- F8 首次打开才创建，全部控件位于原 HUD 上的同一个父节点。
local M={}
local x,y,w,h=96,240,454,600
local bg,hover,untilTime=nil,nil,-1
local tabs,values={},{}
local status,detail,actual
local function now() return y3.game.current_game_run_time() end
local function tint(n,active)
    if active then n:set_image_color(255,183,84,255)
    else n:set_image_color(155,197,216,255) end
end

function M.build(player,action)
    local root=y3.ui.get_ui(player,'CommandHUD')
    bg=root:create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_ui_size(w,h)
    bg:set_pos(x,y)
    bg:set_z_order(100)
    bg:set_image(134223882)
    bg:set_image_color(105,140,165,255)

    local function bind(n,key)
        n:set_intercepts_operations(true)
        local event=n.add_local_event or n.add_fast_event
        event(n,'鼠标-移入',function() hover=n end)
        event(n,'鼠标-移出',function() if hover==n then hover=nil end end)
        local function consume()
            untilTime=now()+.09
        end
        event(n,'右键-按下',consume)
        event(n,'左键-按下',function()
            consume()
            if key and M.open then action(key) end
        end)
    end
    bind(bg)
    local function child(parent,kind,cx,cy,width,height,layer)
        local n=parent:create_child(kind)
        n:set_anchor(.5,.5)
        n:set_pos(cx,cy)
        n:set_ui_size(width,height)
        n:set_z_order(layer)
        n:set_visible(true)
        return n
    end
    local function text(parent,str,cx,cy,width,sz,accent)
        local n=child(parent,'文本',cx,cy,width,sz+12,2)
        n:set_intercepts_operations(false)
        n:set_font_size(sz)
        n:set_text_alignment('中','中')
        if accent then n:set_text_color(255,218,143,255)
        else n:set_text_color(237,246,251,255) end
        n:set_text(str)
        return n
    end
    local function btn(key,str,cx,cy,width)
        local n=child(bg,'图片',cx,cy,width,44,1)
        n:set_image(134228775)
        tint(n,false)
        bind(n,key)
        local t=text(n,str,width/2,22,width-4,21)
        return t,n
    end
    text(bg,'镜头调节',95,563,165,26,true)
    btn('close','F8 收起',366,563,124)
    local _
    _,tabs.A=btn('A','A  已采用',122,504,190)
    _,tabs.B=btn('B','B  试调',332,504,190)
    for i,r in ipairs({
        {'distance','视距'},{'edge','推边'},{'speed','推边速度'},
        {'center_ms','回中时间'},{'follow','长按 F1 跟随'}
    }) do
        local cy=444-(i-1)*54
        local k,label=r[1],r[2]
        text(bg,label,100,cy,174,21)
        if k=='edge' or k=='follow' then
            values[k]=btn(k,'',304,cy,236)
        else
            btn(k..'-','−',212,cy,56)
            btn(k..'+','＋',396,cy,56)
            values[k]=text(bg,'',304,cy,120,21,true)
        end
    end
    actual=text(bg,'',227,182,436,18)
    btn('adopt','采用 B',122,132,190)
    btn('undo','撤销采用',332,132,190)
    status=text(bg,'',227,76,436,19,true)
    detail=text(bg,'',227,36,436,17)
end

function M.show(flag)
    M.open=flag
    hover=nil
    bg:set_visible(flag)
end

function M.blocked(mx,my,ww,wh)
    if now()<=untilTime then return true end
    if not M.open then return false end
    if hover then return true end
    if not mx or wh<=0 then return false end
    local px,py=mx*ww*1080/wh,my*1080
    return px>=x and px<=x+w and py>=y and py<=y+h
end

function M.paint(key,p,readback,msg)
    tint(tabs.A,key=='A')
    tint(tabs.B,key=='B')
    local state={[0]='关',[1]='开'}
    local speed={[0]='原生','慢','中','快'}
    values.distance:set_text(tostring(p.distance))
    values.edge:set_text(state[p.edge])
    values.speed:set_text(speed[p.speed])
    values.center_ms:set_text(('%.2f 秒'):format(p.center_ms/1000))
    values.follow:set_text(state[p.follow])
    actual:set_text(('当前 %s    ·    实测视距 %s    ·    改动写入 B'):format(
        key,readback>0 and tostring(readback) or '待测'))
    status:set_text(msg)
    detail:set_text(('%s   视距 %d   推边 %s/%s   回中 %dms   跟随 %s'):format(
        key,p.distance,state[p.edge],speed[p.speed],p.center_ms,state[p.follow]))
end

return M
