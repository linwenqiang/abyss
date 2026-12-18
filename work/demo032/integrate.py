from pathlib import Path
import shutil
w=Path(__file__).resolve().parent
old=w.parent/'demo031'
src=w/'src'
def get(f):return (old/'src'/(f+'.lua')).read_text(encoding='utf8')
def put(f,s):(src/(f+'.lua')).write_text(s,encoding='utf8')
s=get('main').replace('Abyss031','Abyss032')
s=s.replace("local wall = require 'wall'","""local wall = require 'wall'
local catalog = require 'buildings'
local nextHeal=0
local exclusive=false""")
s=s.replace("local function live(u)","""-- 只在本图启动和玩家主动切换时调用，R 重开不动窗口。
local function fitWindow(toggle)
    if not y3.sync.isSingleMode() then return end
    local mode=toggle and not exclusive and 'full_screen' or 'window_mode_full_screen'
    local ok=pcall(y3.ui.set_window_mode,player,mode)
    if ok then exclusive=mode=='full_screen' end
    trace('WINDOW request=%s accepted=%s',mode,tostring(ok))
    y3.timer.wait(.85,function()
        local width,height=y3.ui.get_window_width(),y3.ui.get_window_height()
        trace('VIEW width=%d height=%d',width,height)
    end)
end
local function live(u)""")
s=s.replace("    if k=='Q' and building=='menu' then\n        if wall.count()>=5 then return end\n        if wall.begin(player,hero) then building,notice='preview',nil end","""    if (k=='Q' or k=='E') and building=='menu' then
        local kind=k=='E' and 'core' or 'wall'
        local ok,reason=wall.begin(player,hero,kind)
        if ok then building,notice='preview',nil else notice=reason or '不可建造' end
        refresh()
        return
    end
    if k=='T' and building=='preview' then
        if wall.kind()=='wall' and wall.count()==0 then wall.rotate();notice=nil end""").replace("if wall.count()>=5 then return end","if wall.wood()<=0 then return end").replace("if k=='Q' then return end","if k=='Q' or k=='E' or k=='T' then return end")
s=s.replace("stage,aim='fight',false","stage,aim='fight',false\n    nextHeal=now()+1")
s=s.replace("    if order=='move' and (hero:", """    if stage=='fight' and now()>=nextHeal then
        nextHeal=now()+1
        if wall.nearCore(hero) and hero:get_hp()<160 then
            local before=hero:get_hp()
            hero:set_hp(math.min(160,before+catalog.core.heal))
            trace('HEAL round=%d before=%.1f after=%.1f',round,before,hero:get_hp())
        end
    end
    if order=='move' and (hero:""")
s=s.replace("    y3.game.set_globale_view(true)","    fitWindow(false)\n    y3.game.set_globale_view(true)")
s=s.replace("end,checklist.blocked)","end,checklist.blocked,function() command('R') end,function() fitWindow(true) end)").replace("'B','Q','F7'","'B','Q','E','T','F7'")
s=s.replace("notice or (building and wall.status()))","(building and wall.status()) or notice,wall.wood(),wall.count('core'),wall.kind(),stage=='fight' and wall.nearCore(hero))")
put('main',s)
s=get('camera_panel').replace("text(bg,'镜头调节'","text(bg,'调试控制台'").replace("227,136,436,20","227,150,436,18").replace("text(bg,'推边调速后自动开启，移到屏幕边缘试速',227,97,430,18)","btn('window','切换全屏',120,104,186)\n    btn('restart','重开本局  R',323,104,186)")
put('camera_panel',s)
s=get('checklist').replace('03.1','03.2').replace('_031','_032')
s=s[:s.index('local items=')]+"""local items={
    {'开局把鼠标移到屏幕最下方','任务栏不挡路，F8 可切换全屏'},
    {'上下推边、反向再松开','镜头起停平顺，移回屏内停住'},
    {'右键连续点地，再推移镜头','落点收拢淡出，只跟最后一点'},
    {'B → Q，首节按 T 转向','落位、完工和接建的边线一致'},
    {'B → E，建核心后空格放怪','核心可穿过，圈内受伤后回血'},
    {'在 F8 点「重开本局」','建筑清空，木料恢复，设置保留'},
}
"""+s[s.index('local player,bg'):]
put('checklist',s)
s=get('field_hud')
s="local catalog=require 'buildings'\n"+s
s=s.replace("if mode=='menu' then command('Q') elseif not mode then command('B') end","if not mode or mode=='menu' then command('B') end")
s=s.replace('list:set_ui_size(398,172)','list:set_ui_size(398,250)').replace("199,144,378,23","199,218,378,23")
s=s[:s.index('    local row=list:')]+"""    local function option(kind,key,y)
        local spec=catalog[kind]
        local row=list:create_child('图片')
        row:set_anchor(.5,.5)
        row:set_pos(199,y)
        row:set_ui_size(366,58)
        row:set_z_order(2)
        row:set_image(134228775)
        row:set_intercepts_operations(true)
        row:set_visible(true)
        row:add_fast_event('左键-按下',function() if mode=='menu' then command(key) end end)
        local entry=line(row,'',183,29,352,20)
        return function(wood,amount)
            local why=amount>=spec.max and '已建满' or wood<spec.cost and '木料不足'
            local cost=why or ('%d 木料 · %g 秒'):format(spec.cost,spec.seconds)
            row:set_image_color(why and 80 or 124,why and 84 or 165,why and 92 or 173,255)
            entry:set_text(('%s    %s      %s'):format(key,spec.name,cost))
        end
    end
    local wallRow=option('wall','Q',86)
    local coreRow=option('core','E',154)
    line(list,'核心回复生命   ·   藤墙阻挡来敌',199,28,380,18)
"""+s[s.index('    local oldHint'):]
s=s.replace('building,count,notice)','building,count,notice,wood,cores,kind,healing)').replace("title,sub,bottom='Q   藤木墙','木料剩余 '..(5-count)..' / 5','右键取消'","title,sub,bottom='B  收起列表',notice or ('木料剩余 '..wood..' / '..catalog.initialWood),'右键取消'")
s=s.replace("title,sub,bottom='左键  落位',notice or '绿色可建','右键取消'", """title,sub,bottom='左键  落位',notice or '绿色可建','右键取消'
            if kind=='wall' and count==0 then bottom='T 转向 · 右键取消'
            elseif kind=='core' then bottom='范围 '..catalog.core.radius..' · 每秒 +'..catalog.core.heal end""")
s=s.replace("stage=='field' and count>0","stage=='field' and wood<catalog.initialWood").replace("count<5 and 'B  接建 '..count..'/5'","wood>0 and 'B 建造 · 余 '..wood..' 木'").replace("        if mode~=building", """        if healing then title='核心范围  +'..catalog.core.heal..' / 秒' end
        if mode~=building""").replace("remaining~=5-count","remaining~=wood").replace("mode,remaining=building,5-count","mode,remaining=building,wood").replace("and count<5)","and wood>0)")
s=s.replace("""                titleLine:set_text('建造列表      木料 '..remaining..' / 5')
                entry:set_text(count<5 and 'Q   藤木墙     1 份木料 · 2 秒' or '藤木墙    木料不足')""","""                titleLine:set_text('建造列表      木料 '..remaining..' / '..catalog.initialWood)
                wallRow(wood,count)
                coreRow(wood,cores)""")
s=s.replace("local title,sub,bottom='B   建造','F7  试玩清单','F8  镜头调节'","local title,sub,bottom='B   建造','F7  试玩清单','F8  调试控制台'")
put('field_hud',s)
b=(old/'build.py').read_text(encoding='utf8').replace('Abyss031','Abyss032').replace('Demo031','Demo032').replace('211563490203674704987853668231905188175','211563490203674704987853668231905188176')
(w/'build.py').write_text(b,encoding='utf8')


s=(src/'main.lua').read_text(encoding='utf8').replace('        nextHeal=now()+1','        nextHeal=nextHeal+1')
put('main',s)
s=get('pointer').split('-- 草地上的')[0]+"""-- 移动落点：屏幕投影仅负责绘制，逻辑目标始终是已校正的可达点。
-- 单一节点池。取消、重开或快速连点都让旧计时器失效。
local nodes,active={},nil
local function hide()
    for _,n in ipairs(nodes) do n:set_visible(false) end
end
function M.clear()
    local m=active
    active=nil
    if m and m.timer then m.timer:remove() end
    hide()
end
local function prepare(player)
    if #nodes>0 then return end
    local root=y3.ui.get_ui(player,'CommandHUD')
    for i,glyph in ipairs({'◆','○','○','━','━','┃','┃'}) do
        for layer=1,2 do
            local n=root:create_child('文本')
            n:set_visible(false)
            n:set_anchor(.5,.5)
            n:set_intercepts_operations(false)
            n:set_z_order(37+layer)
            n:set_ui_size(130,130)
            n:set_text_alignment('中','中')
            n:set_text(glyph)
            local ring=i==2 or i==3
            n:set_font_size((ring and 90 or i==1 and 13 or 10)+(layer==1 and 3 or 0))
            nodes[#nodes+1]=n
        end
    end
end
local function render(m,t)
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local ok,u,v=pcall(y3.game.world_pos_to_camera_pos,m.point)
    if not ok or not u or not v or wh<=0 or u<0 or u>ww or v<0 or v>wh then hide();return end
    local k=1080/wh
    local x,y=u*k,v*k
    local function glyph(i,dx,dy,sx,sy,alpha)
        for j=1,2 do
            local n=nodes[2*i-2+j]
            local a=math.floor(math.max(0,math.min(1,alpha))*255+.5)
            if j==1 then n:set_text_color(4,39,28,math.floor(a*.75))
            elseif i==1 then n:set_text_color(229,255,201,a)
            else n:set_text_color(110,249,175,a) end
            n:set_pos(x+dx,y+dy)
            n:set_widget_relative_scale(sx,sy)
            n:set_visible(a>0)
        end
    end
    local fade=math.min(1,(1-t)*2)
    local wave=1-(1-t)^3
    local r=12+25*(1-wave)
    local s=.17+.76*wave
    glyph(1,0,0,1,1,fade)
    glyph(2,0,0,s,s*.66,(1-t)^2)
    glyph(3,0,0,r/47,r/71,fade*.88)
    glyph(4,-r-5,0,.85,.9,fade)
    glyph(5, r+5,0,.85,.9,fade)
    glyph(6,0,-r*.66-4,.9,.68,fade)
    glyph(7,0, r*.66+4,.9,.68,fade)
end
function M.mark(point,player)
    M.clear()
    if not point or not player then return end
    local m={point=point}
    active=m
    local ok,err=pcall(function()
        prepare(player)
        render(m,0)
        m.timer=y3.timer.count_loop(.033,14,function(_,step)
            if active~=m then return end
            if step==14 then m.timer=nil;M.clear();return end
            render(m,step/14)
        end,'Abyss marker')
    end)
    if not ok then M.clear();return nil,tostring(err) end
    return m,'ring'
end
return M
"""
put('pointer',s)
for f in ['cam/camera02','site/buildings','site/wall']:
    p=w/(f+'.lua')
    if p.exists():shutil.copyfile(p,src/p.name)

