from pathlib import Path
import shutil
w=Path(__file__).resolve().parent
base=w.parent/'demo03/src'
src=w/'src'
def load(name):return (base/(name+'.lua')).read_text(encoding='utf8')
def save(name,t):(src/(name+'.lua')).write_text(t,encoding='utf8')
s=load('camera_store').replace('edge=1, speed=0, center_ms=0, follow=1','edge=1, speed=0, center_ms=0, follow=1, seq=0')
s=s.replace('-- B 是上次采用前的 A。普通切换和试调从不写盘。','-- v2 只写当前设置，v1 只读最后一次采用值。').replace('function M.decode(s)','local function legacy(s)')
s=s.replace('local function path(slot)',"""local current='{"version":2,"seq":%d,"settings":'..preset..',"width":%d,"height":%d,"actual_distance":%d}'
local currentPattern='^'..current:gsub('%%d',function() return '(%d+)' end)..'$'
local function record(v)
    return current:format(v.seq,v.distance,v.edge,v.speed,v.center_ms,v.follow,
        v.width,v.height,v.actual_distance)
end
function M.decode(s)
    if type(s)~='string' or #s>1024 then return end
    local old=legacy(s)
    if old then
        local p=old.A
        p.seq,p.width,p.height,p.actual_distance=old.seq,old.width,old.height,old.actual_distance
        return p
    end
    local t={s:match(currentPattern)}
    if #t~=9 then return end
    for i,v in ipairs(t) do
        if #v>9 then return end
        t[i]=tonumber(v)
    end
    if t[1]<1 or t[7]>65535 or t[8]>65535 or t[9]>1000000 then return end
    local p=parse(t,2)
    if not p then return end
    p.seq,p.width,p.height,p.actual_distance=t[1],t[7],t[8],t[9]
    if record(p)==s then return p end
end
local function path(slot)""")
s=s.replace('return {seq=0,A=M.default(),B=M.default()},0','return M.default(),0').replace('write(a,b,w,h,d)','write(a,w,h,d)').replace('local s=encode{seq=old.seq+1,A=a,B=b,width=w,height=h,actual_distance=d}',"""local v=M.copy(a)
    v.seq,v.width,v.height,v.actual_distance=old.seq+1,w,h,d
    local s=record(v)""").replace('assert(encode(r)==s','assert(record(r)==s').replace('M.save(a,b,w,h,d)','M.save(a,w,h,d)').replace('pcall(write,a,b,w,h,d)','pcall(write,a,w,h,d)')
save('camera_store',s)
s=load('camera_panel').replace('local tabs,values={},{}','local values={}').replace('local status,detail,actual','local status,actual')
s=s[:s.index('    _,tabs.A')]+"""    text(bg,'改动立即生效，自动记住当前值',227,508,424,21)
"""+s[s.index('    for i,r'):]
s=s[:s.index("    btn('adopt'")]+"""    text(bg,'双按 F1 试回中，按住 0.4 秒试跟随',227,136,436,20)
    text(bg,'推边调速后自动开启，移到屏幕边缘试速',227,97,430,18)
    status=text(bg,'',227,44,436,20,true)
"""+s[s.index('end\n\nfunction M.show'):]
s=s[:s.index('function M.paint')]+"""function M.paint(p,readback,msg)
"""+s[s.index('    local state='):]
s=s[:s.index('    actual:set_text')]+"""    actual:set_text(('视距设定 %d    ·    引擎读回约 %s'):format(
        p.distance,readback>0 and tostring(readback) or '待测'))
    status:set_text(msg)
end
return M
"""
save('camera_panel',s)
s=(w/'panel/checklist.lua').read_text(encoding='utf8')
s=s[:s.index('local items=')]+"""local items={
    {'按 B 看列表，选藤墙或按 Q','移鼠标看占地，右键能取消'},
    {'左键落位，施工中按 S','靠近才开工，中断不扣材料'},
    {'接建两节，空格放出巨蝎','一节一节完工，巨蝎绕过墙'},
    {'F8 调推边速度，贴边半秒','快档比慢档走得远，直接生效'},
    {'双按 F1 回中，按住试跟随','试 0 和 0.6 秒，开关跟随再试'},
    {'改视距，记下数值再重进','F8 核对上次值，F7 保留勾选'},
}
"""+s[s.index('local player,bg'):]
save('checklist',s)
s=load('main').replace('Abyss03','Abyss031').replace('local lastF1',"""local checklist=require 'checklist'
local function blocked() return camera.blocked() or checklist.blocked() end
local lastF1""").replace('or camera.blocked()', 'or blocked()')
s=s.replace('hunting,building,placed,notice)','hunting,building,wall.count(),notice or (building and wall.status()))')
s=s.replace("if k=='F8' then cancelBuild(); camera.toggle(); return end","""if k=='F8' then checklist.close(); camera.toggle(); return end
    if k=='F7' then camera.close(); checklist.toggle(); return end""")
s=s.replace("if k=='B' and stage=='field' then","""if k=='Q' and building=='menu' then
        if wall.count()>=5 then return end
        if wall.begin(player,hero) then building,notice='preview',nil end
        refresh()
        return
    end
    if k=='B' and stage=='field' then""").replace('        building=true\n        wall.begin(player,hero)',"""        wall.stop(hero)
        building='menu'""")
s=s.replace("    if k~='F1' then cancelBuild() end","""    if k=='Q' then return end
    if building and k=='SPACE' then return end
    if k~='F1' then cancelBuild() end""")
s=s[:s.index('        if not p then return end\n        local ok,reason=wall.place')]+"""        if building~='preview' or not p then return end
        local generation=round
        building,notice='work',nil
        local ok,reason=wall.place(p,function(done,why)
            if generation~=round or building~='work' then return end
            building,placed,notice=false,wall.count()>0,nil
            trace('BUILD round=%d success=%s count=%d',round,tostring(done),wall.count())
            if not done then trace('CANCEL %s',tostring(why)) end
            refresh()
        end)
        if not ok then building,notice='preview',reason or '换个位置再试' end
        refresh()
        return
"""+s[s.index('    end\n    local hit,part='):]
s=s.replace("camera.init(player,function() return hero end)","camera.init(player,function() return hero end,checklist.blocked)").replace("    for _,b in ipairs({'LEFT'", """    local ready,err=pcall(checklist.init,player)
    if not ready then trace('LIST_ERROR %s',tostring(err));checklist.close() end
    for _,b in ipairs({'LEFT'""").replace("'B','F8'","'B','Q','F7','F8'")
save('main',s)


s=load('field_hud')
s=s[:s.index('    local oldHint')]+"""    -- 建造列表只显示有物料、能实际执行的建筑。使用底栏预留区域。
    local mode,remaining
    local buildButton=block:create_child('图片')
    buildButton:set_anchor(.5,.5)
    buildButton:set_ui_size(198,48)
    buildButton:set_pos(789,121)
    buildButton:set_z_order(51)
    buildButton:set_image(134228775)
    buildButton:set_image_color(118,151,164,255)
    buildButton:set_intercepts_operations(true)
    buildButton:add_fast_event('左键-按下',function()
        if mode=='menu' then command('Q') elseif not mode then command('B') end
    end)
    local list=block:create_child('图片')
    list:set_anchor(0,0)
    list:set_pos(522,182)
    list:set_z_order(70)
    list:set_ui_size(398,172)
    list:set_image(134223882)
    list:set_image_color(95,122,138,255)
    list:set_intercepts_operations(true)
    list:set_visible(false)
    local function line(parent,text,x,y,w,size)
        local t=parent:create_child('文本')
        t:set_anchor(.5,.5)
        t:set_pos(x,y)
        t:set_ui_size(w,size+12)
        t:set_z_order(3)
        t:set_text_alignment('中','中')
        t:set_text_color(242,230,195,255)
        t:set_font_size(size)
        t:set_intercepts_operations(false)
        t:set_text(text)
        t:set_visible(true)
        return t
    end
    local titleLine=line(list,'建造',199,144,378,23)
    local row=list:create_child('图片')
    row:set_anchor(.5,.5)
    row:set_pos(199,86)
    row:set_ui_size(366,58)
    row:set_z_order(2)
    row:set_image(134228775)
    row:set_image_color(124,165,173,255)
    row:set_intercepts_operations(true)
    row:set_visible(true)
    row:add_fast_event('左键-按下',function() if mode=='menu' then command('Q') end end)
    local entry=line(row,'Q   藤木墙     1 份木料 · 2 秒',183,29,352,21)
    line(list,'沿两端接建   ·   右键或 B 取消',199,28,380,18)
    local oldHint
    local lastHp, lastStage, lastOrder, lastAim
    return function(stage, order, selected, hp, bhp, aim, hunting,building,count,notice)
        local title,sub,bottom='B   建造','F7  试玩清单','F8  镜头调节'
        if building=='menu' then
            title,sub,bottom='Q   藤木墙','木料剩余 '..(5-count)..' / 5','右键取消'
        elseif building=='preview' then
            title,sub,bottom='左键  落位',notice or '绿色可建','右键取消'
        elseif building=='work' then
            title,sub,bottom='建造中',notice or '走近施工','S 或右键中断'
        elseif stage=='field' and count>0 then
            title=count<5 and 'B  接建 '..count..'/5' or '木料已用完'
            sub='空格  放出巨蝎'
            bottom='F7 清单  ·  F8 镜头'
        elseif stage~='field' then
            title=stage=='fight' and (count>0 and '藤墙防线' or '空地交战') or 'R  再来一局'
        end
        if mode~=building or remaining~=5-count or oldHint~=title..sub..bottom then
            mode,remaining=building,5-count
            buildButton:set_visible(stage=='field' and (not building or building=='menu') and count<5)
            list:set_visible(building=='menu')
            if building=='menu' then
                titleLine:set_text('建造列表      木料 '..remaining..' / 5')
                entry:set_text(count<5 and 'Q   藤木墙     1 份木料 · 2 秒' or '藤木墙    木料不足')
            end
            top:set_text(title)
            mid:set_text(sub)
            low:set_text(bottom)
            oldHint=title..sub..bottom
        end
"""+s[s.index('        -- 命令始终'):]
s=s.replace("    local grid = show('commands')","    local grid = show('commands')")
s=s.replace("        -- 命令始终", """        grid:set_visible(not building)
        -- 命令始终""")
save('field_hud',s)
shutil.copyfile(w/'cam/camera02.lua',src/'camera02.lua')


s=(src/'main.lua').read_text(encoding='utf8')
s=s.replace("if k=='B' and stage=='field' then","if k=='B' and stage=='field' then\n        if wall.count()>=5 then return end")
save('main',s)
shutil.copyfile(w/'site/wall.lua',src/'wall.lua')
b=(w.parent/'demo03/build.py').read_text(encoding='utf8')
b=b[:b.index('for name in [')]+b[b.index('for f in src.glob'):]
b=b.replace("Abyss03","Abyss031").replace("Demo03","Demo031").replace("211563490203674704987853668231905188174","211563490203674704987853668231905188175")
(w/'build.py').write_text(b,encoding='utf8')

