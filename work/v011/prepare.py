"""One-time port of the 0330 combat loop, HUD captions and cursor to src."""
from pathlib import Path
w=Path(__file__).resolve().parent
def old(name):
    return (w.parent/'v01/src'/name).read_text(encoding='utf8')
p=old('pointer.lua')
(w/'src/pointer.lua').write_text(p[:p.rindex('return M')]+(w/'cursor.lua').read_text(encoding='utf8')+'\nreturn M\n',encoding='utf8')
s=old('main.lua').replace('Abyss0330','Abyss0331')
def sub(a,b):
    global s
    assert a in s,a
    s=s.replace(a,b)
sub("local catalog = require 'buildings'", """local catalog = require 'buildings'
local tune=require 'tune'
local maxLife,power=320,48
local skipDelay,appliedSeconds,reportedStage=false,nil,nil
local hovered
local function syncOptions()
    local seconds=tune.seconds()
    if seconds~=appliedSeconds then
        wall.setSeconds(seconds)
        appliedSeconds=seconds
    end
    if stage~=reportedStage then
        reportedStage=stage
        tune.stage(stage)
    end
end""")
sub('    if index==6 and camera.edgeReport then',"""    ctx=ctx..(' delay=%g construction=%g heroHp=%g'):format(tune.delay(),tune.seconds(),
        hero and hero:is_exist() and hero:is_alive() and hero:get_hp() or 0)
    if index==1 and camera.edgeReport then""")
sub("local function paint()\n    markStart()", """local function paint()
    syncOptions()
    markStart()
    info.delay=tune.delay()
    info.seconds=tune.seconds()""")
sub("local function refresh()\n    for _,u in ipairs(enemies) do","""local function outlines()
    for _,u in ipairs(enemies) do""")
sub("        outline(u,locked or (selected=='enemy' and u==focus),255,locked and 58 or 166,42)\n    end\n    paint()", """        if hovered==u then outline(u,true,255,50,27)
        else outline(u,locked or (selected=='enemy' and u==focus),255,locked and 118 or 183,42) end
    end
end
local function refresh()
    outlines()
    paint()""")
sub("    stage='reset'", """    stage='reset'
    skipDelay,hovered=false,nil
    pointer.hover(player,nil)""")
sub("eta=30","eta=tune.delay()")
sub("112,1.28,160,36","112,1.28,maxLife,power")
sub("hero:get_hp()<160","hero:get_hp()<maxLife")
sub("math.min(160,before","math.min(maxLife,before")
sub("    building,notice,order=false,nil,'idle'\n    wall.cancel()", """    local cost=wall.wood()
    building,notice,order=false,nil,'idle'
    wall.cancel()
    if wall.wood()>cost then say(('已取消 · 退回 %d 木'):format(wall.wood()-cost)) end""")
sub("        elseif k=='SPACE' and not camera.expanded() then", "        elseif k=='SPACE' then")
sub("            trace('START round=%d total=%d delay=30',round,total)", """            info.eta=tune.delay()
            trace('START round=%d total=%d delay=%g seconds=%g',round,total,info.eta,tune.seconds())""")
sub("            local ok,reason=wall.begin", "            syncOptions()\n            local ok,reason=wall.begin")
sub("elseif k=='T' and building=='preview' then","elseif k=='T' and building=='preview' and wall.kind()=='wall' then")
sub("'仅首节可旋转'","'墙体无法旋转'")
sub("local function click(button,d)", """-- 本机 SDK 可读鼠标指向的地面点。悬停和右键共用同一套几何，
-- 原生按下单位事件在有重叠时仍拥有最终的目标选择权。
local function hoverTick()
    local u,p
    if stage=='fight' and live(hero) and not building and not aim and not camera.typing() and not blocked() then
        local ok,point=pcall(player.get_mouse_pos,player)
        if ok and point then
            u=pick({},point)
            if u then p=point end
        end
    end
    if hovered~=u then
        hovered=u
        outlines()
    end
    pointer.hover(player,p)
end
local function click(button,d)""")
sub("        local ok,reason=wall.place", """        syncOptions()
        local before=wall.wood()
        local ok,reason=wall.place""")
sub("            say(why or (done and '已完工' or '未完工'))","""            local msg=why or (done and '已完工' or '未完工')
            if not done and wall.wood()==before then msg=msg..' · 已退木' end
            say(msg)""")
sub("        if not ok then building='preview';say(reason or '换个位置再试') end", """        if not ok then building='preview';say(reason or '换个位置再试')
        else trace('RESERVE round=%d cost=%d wood=%d',round,before-wall.wood(),wall.wood()) end""")
sub("    finish()\n    if (stage", "    syncOptions()\n    finish()\n    if (stage")
sub("        info.eta=math.max(0,30-info.elapsed)","        info.eta=skipDelay and 0 or math.max(0,tune.delay()-info.elapsed)")
sub("    fitWindow(false)", """    tune.init()
    tune.bind(function()
        if stage=='prep' then skipDelay=true end
    end)
    fitWindow(false)""")
sub("    y3.timer.loop(.09,tick,'Abyss training')", """    y3.timer.loop(.09,tick,'Abyss training')
    y3.timer.loop(.033,hoverTick,'Abyss target')""")
(w/'src/main.lua').write_text(s,encoding='utf8')
s=old('field_hud.lua')
sub("setDetail(stats.panel and '先按 Esc 关闭控制台' or '空格开始 · 击败全部巨蝎')","setDetail('空格开始 · F8 试玩调试')")
sub("setStatus('开局 30 秒后入场')","setStatus(stats.delay==0 and '开局立即入场' or ('开局 %g 秒后入场'):format(stats.delay))")
sub('stats.heal,tostring(stats.panel)','stats.heal,stats.delay,stats.seconds,tostring(stats.panel)')
sub("stage=='ready' and not stats.panel","stage=='ready'")
sub("stage=='ready' and '先按 Esc 关闭控制台' or stage=='win'", "stage=='win'")
sub("tip=(count==0 and 'T 转向' or '接在墙两端')..' · '..tip","tip='T 转向 · 左键扣 1 木 · 右键取消'")
sub("tip='战中每秒 +'..catalog.core.heal..' · '..tip", "tip='左键扣 2 木 · 每秒回血 '..catalog.core.heal")
sub("line,tip=notice or '走近施工','右键、B 或 S 中断'", "line,tip=notice or '走近施工','已扣木 · 右键、B 或 S 取消退回'")
sub('右键、B 或 S 取消\'','选好后点地扣木 · 取消退回\'')
(w/'src/field_hud.lua').write_text(s,encoding='utf8')

