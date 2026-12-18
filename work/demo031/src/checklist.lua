-- Demo 03.1 单人试玩记录。只记玩家亲自勾选的项目，不根据按键判定通过。
local M={open=false}
local items={
    {'按 B 看列表，选藤墙或按 Q','移鼠标看占地，右键能取消'},
    {'左键落位，施工中按 S','靠近才开工，中断不扣材料'},
    {'接建两节，空格放出巨蝎','一节一节完工，巨蝎绕过墙'},
    {'F8 调推边速度，贴边半秒','快档比慢档走得远，直接生效'},
    {'双按 F1 回中，按住试跟随','试 0 和 0.6 秒，开关跟随再试'},
    {'改视距，记下数值再重进','F8 核对上次值，F7 保留勾选'},
}
local player,bg,title,status,hover
local rows,marks={},{}
local x,y,w,h=nil,305,420,690
local blockedUntil=-1
local function now() return y3.game.current_game_run_time() end

local function path()
    local root=type(script_path)=='string' and script_path:match('^(.+)%?')
    return assert(root):gsub('[/\\]+$','')..'/abyss_checklist_031.txt'
end
local function read()
    local f,err,code=io.open(path(),'rb')
    if not f and code==2 then return end
    assert(f,err)
    local s,reason=f:read(#items+1)
    assert(f:close())
    assert(not reason,reason)
    return s or ''
end
local function save()
    -- 无法读取已有进度时不覆盖文件。
    read()
    local s=table.concat(marks)
    local f=assert(io.open(path(),'wb'))
    local ok,err=f:write(s)
    assert(f:close())
    assert(ok,err)
    assert(read()==s)
end
local function paint(message)
    local count=0
    for i,row in ipairs(rows) do
        if marks[i]=='1' then
            count=count+1
            row.bg:set_image_color(100,171,143,255)
            row.label:set_text('已勾')
            row.label:set_text_color(181,255,201,255)
        else
            row.bg:set_image_color(120,151,170,255)
            row.label:set_text('待试')
            row.label:set_text_color(255,218,143,255)
        end
    end
    title:set_text(('03.1 试玩清单 %d/%d'):format(count,#items))
    status:set_text(message)
end
local function change(index)
    if index then marks[index]=marks[index]=='1' and '0' or '1'
    else for i=1,#items do marks[i]='0' end end
    paint(pcall(save) and '已保存 · R 重开保留' or '未保存 · 仅本局有效')
end

local function layout()
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local width=ww and wh and ww>0 and wh>0 and ww*1080/wh or 1920
    local left=width-w-30
    if left~=x then x=left; bg:set_pos(x,y) end
    return width
end
function M.close()
    M.open,hover=false,nil
    if bg then bg:set_visible(false) end
end
function M.toggle()
    if not bg then return end
    if M.open then return M.close() end
    layout()
    M.open=true
    bg:set_visible(true)
end
local function number(v)
    if type(v)=='number' then return v end
    if v and y3.helper and y3.helper.tonumber then
        local ok,n=pcall(y3.helper.tonumber,v)
        if ok and type(n)=='number' then return n end
    end
end
function M.blocked()
    if now()<=blockedUntil then return true end
    if not M.open then return false end
    if hover then return true end
    local mx,my
    if GameAPI.get_local_role_ui_x_per and GameAPI.get_local_role_ui_y_per then
        mx,my=number(GameAPI.get_local_role_ui_x_per()),number(GameAPI.get_local_role_ui_y_per())
    end
    if (not mx or not my) and player.get_mouse_ui_x_percent and y3.config.sync.mouse then
        mx,my=player:get_mouse_ui_x_percent(),player:get_mouse_ui_y_percent()
    end
    if type(mx)~='number' or type(my)~='number' then return false end
    if mx>2 or my>2 then mx,my=mx/100,my/100 end
    local px,py=mx*layout(),my*1080
    return px>=x and px<=x+w and py>=y and py<=y+h
end
local function bind(n,action)
    n:set_intercepts_operations(true)
    local event=n.add_local_event or n.add_fast_event
    event(n,'鼠标-移入',function() if M.open then hover=n end end)
    event(n,'鼠标-移出',function() if n==hover then hover=nil end end)
    local function consume() blockedUntil=now()+.09 end
    event(n,'右键-按下',consume)
    event(n,'左键-按下',function()
        consume()
        if M.open and action then action() end
    end)
end
local function child(parent,kind,cx,cy,width,height,z)
    local n=parent:create_child(kind)
    n:set_anchor(.5,.5)
    n:set_pos(cx,cy)
    n:set_ui_size(width,height)
    n:set_z_order(z)
    n:set_visible(true)
    return n
end
local function text(parent,str,cx,cy,width,size,r,g,b,align)
    local n=child(parent,'文本',cx,cy,width,size+8,2)
    n:set_intercepts_operations(false)
    n:set_font_size(size)
    n:set_text_alignment(align or '中','中')
    n:set_text_color(r or 237,g or 246,b or 251,255)
    n:set_text(str)
    return n
end
local function button(cx,cy,width,height,action)
    local n=child(bg,'图片',cx,cy,width,height,1)
    n:set_image(134228775)
    n:set_image_color(155,197,216,255)
    bind(n,action)
    return n
end
function M.init(owner)
    if bg or not y3.sync.isSingleMode() then return end
    player=owner
    bg=y3.ui.get_ui(player,'CommandHUD'):create_child('图片')
    bg:set_visible(false)
    bg:set_anchor(0,0)
    bg:set_ui_size(w,h)
    bg:set_z_order(100)
    bg:set_image(134223882)
    bg:set_image_color(105,140,165,255)
    bind(bg)
    title=text(bg,'',134,649,242,24,255,218,143)
    text(button(332,649,130,44,M.close),'F7 收起',65,22,124,21)
    text(bg,'F8 调镜头，F7 回清单，点一行勾选或取消',210,604,398,18)
    for i,item in ipairs(items) do
        local n=button(210,545-(i-1)*82,390,74,function() change(i) end)
        rows[i]={bg=n,label=text(n,'',36,37,60,20)}
        text(n,item[1],226,52,312,20,nil,nil,nil,'左')
        text(n,item[2],226,22,312,18,199,218,229,'左')
    end
    status=text(bg,'',124,43,224,19)
    text(button(326,43,148,44,function() change() end),'重置勾选',74,22,140,20)
    local ok,s=pcall(read)
    local valid=ok and s and #s==#items and s:match('^[01]+$')
    for i=1,#items do marks[i]=valid and s:sub(i,i) or '0' end
    paint(not ok and '读取失败 · 仅本局有效' or s and not valid and '进度损坏 · 已忽略'
        or valid and '已读取 · R 重开保留' or 'R 重开保留勾选')
    M.toggle()
end
return M
