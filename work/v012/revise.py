from pathlib import Path
w=Path(__file__).resolve().parent
old=w.parent/'v011'
def load(name):
    return (old/name).read_text(encoding='utf-8-sig')
def write(name,s):
    (w/name).write_text(s,encoding='utf8',newline='\n')
for name in ['build.py','pack.cjs','publish.py']:
    s=load(name).replace('0331','0332').replace('03.3.1','03.3.2').replace('0330','0331')
    s=s.replace('188331','188332').replace("'v01'","'v011'").replace('../v01/','../v011/').replace('开始试玩-自由筑墙','开始试玩-先建后战')
    write(name,s)
s=load('questions.py')
s=s[:s.index("items=merge_f7")]+"""items=merge_f7('03.3.2',[
 ['before','进图按 B，选木墙','能先造墙，没按空格不来怪'],
 ['duration','在建造列表点施工时长减号','F8 也能看到并调整秒数'],
 ['chain','放墙，完工后再点别处','列表不收起，能连放两节'],
 ['amount','点选 2 只，等待设为 0','空格后立即出现两只'],
 ['switch','右键第一只，再右键第二只','换目标后只打第二只'],
 ['again','按 R 重开','墙和怪清空，恢复 5 木']])
"""+s[s.index('assert len(items)'):]
s=s.replace("'v01'","'v011'").replace("'0330','0331'","'0331','0332'").replace("'03.3.0','03.3.1'","'03.3.1','03.3.2'")
s=s[:s.index("s=s.replace('^")]+s[s.index("(w/'src/checklist.lua')"):]
write('questions.py',s)
s=load('src/wall.lua').replace('function M.kind()', 'function M.yaw() return draft and draft.yaw end\nfunction M.kind()').replace('function M.begin(player,hero,kind)','function M.begin(player,hero,kind,yaw)').replace('kind=kind,spec=spec,yaw=spec.yaw,','kind=kind,spec=spec,yaw=spec.rotate and yaw or spec.yaw,')
write('src/wall.lua',s)
s=load('src/main.lua').replace('0331','0332')
def swap(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
def section(a,b,t):
    global s
    i=s.index(a);j=s.index(b,i)
    s=s[:i]+t+s[j:]
swap('local skipDelay,appliedSeconds,reportedStage=false,nil,nil','local appliedSeconds,reportedStage')
swap('skipDelay,hovered=false,nil','hovered=nil')
swap("if stage~='prep' or building or not live(hero)","if (stage~='prep' and stage~='ready') or building or not live(hero)")
swap("y3.point.create(940,-115)}","y3.point.create(940,-115),\n        y3.point.create(940,545),y3.point.create(940,-335)}")
swap("    focus=u\n    beast,order,aim,dest=u,'attack',false,nil", """    local previous=order=='attack' and beast
    focus=u
    beast,order,aim,dest=u,'attack',false,nil
    if previous and previous~=u then
        -- 先换锁定，再取消旧指令。已经发出的上一刀由 guardHit 核对受击者。
        wall.stop(hero)
        hero:stop()
        trace('SWITCH round=%d old=%d target=%d',round,previous:get_id(),u:get_id())
    end""")
swap("building,notice,order=false,nil,'idle'","building,notice,order,aim=false,nil,'idle',false")
swap("local function command(k)", """local function selecting() return stage=='ready' or stage=='prep' end
local function choose(n)
    if not selecting() or not entries[n] then return end
    total=n
    info.total,info.previous=total,last[total]
    trace('COUNT round=%d total=%d',round,total)
    paint()
end
local function launch(immediate)
    if not selecting() or not live(hero) then return end
    local t=now()
    if stage=='ready' then
        beginAt,stage=t,'prep'
        info.eta=immediate and 0 or tune.delay()
        trace('START round=%d total=%d delay=%g seconds=%g',round,total,info.eta,tune.seconds())
    else
        info.eta=0
    end
    if info.eta<=0 then release(t) else refresh() end
end
local function preview(kind,yaw)
    local can,why=wall.canBuild(kind)
    if not can then say(why); return end
    aim=false
    if building=='preview' and wall.kind()==kind then return end
    if building=='preview' then wall.cancel() end
    if order=='move' then
        wall.stop(hero)
        hero:stop()
        order,dest='idle',nil
    end
    syncOptions()
    local ok,reason=wall.begin(player,hero,kind,yaw)
    if ok then building,notice='preview',nil
    else building='menu'; say(reason or '不可建造') end
    trace('PREVIEW round=%d kind=%s ok=%s',round,kind,tostring(ok))
end
local function command(k)""")
swap("camera.toggle('camera')","camera.toggle('tune')")
section("    if stage=='ready' then\n        if k=='KEY_1'", "        elseif k=='T'", """    if not selecting() and stage~='fight' or not live(hero) then return end
    if k:match('^KEY_[1-5]$') or k:match('^NUM_[1-5]$') then choose(tonumber(k:sub(-1))); return end
    if k=='SPACE' and selecting() then launch(false); return end
    if k=='TIME_DOWN' or k=='TIME_UP' then
        tune.stepSeconds(k=='TIME_DOWN' and -1 or 1)
        paint()
        return
    end
    if building then
        if k=='B' or k=='S' or k=='ESCAPE' then cancelBuild(); return end
        if k=='M' and building~='work' then
            aim=not aim
        elseif (k=='Q' or k=='E') and building~='work' then
            preview(k=='E' and 'core' or 'wall')
""")
swap("if stage~='prep' and stage~='fight' then return end","if not selecting() and stage~='fight' then return end")
swap("        if button=='RIGHT' then cancelBuild(); return end", """        if button=='RIGHT' then
            local u,part
            if stage=='fight' and building~='work' then u,part=pick(d,p) end
            cancelBuild()
            if u then attack(u,part) end
            return
        end
        if aim and p and building~='work' then move(p); return end""")
swap("        local generation=round","        local generation,kind,yaw=round,wall.kind(),wall.yaw()")
swap("            building=false\n            local msg", """            building=false
            if kind=='wall' and live(hero) and wall.canBuild('wall') then
                preview('wall',yaw)
            end
            local msg""")
swap("        syncOptions()\n        local before=wall.wood()", """        if order=='move' then order,dest='idle',nil end
        syncOptions()
        local before=wall.wood()""")
swap("or (ours and (building or order=='stop' or order=='move'))","or (ours and (building or order=='stop' or order=='move' or (order=='attack' and u~=beast)))")
swap("    if (stage~='fight' and stage~='prep') or not live(hero) then paint(); return end","    if (stage~='fight' and not selecting()) or not live(hero) then paint(); return end")
swap("    info.elapsed=t-beginAt","    info.elapsed=beginAt and t-beginAt or 0")
swap("info.eta=skipDelay and 0 or math.max","info.eta=math.max")
swap("    sample(t)\n","    if beginAt then sample(t) end\n")
swap("""    tune.bind(function()
        if stage=='prep' then skipDelay=true end
    end)""","    tune.bind(function() launch(true) end,choose,function() return total end)")
swap("'KEY_1','KEY_3','NUM_1','NUM_3'","'KEY_1','KEY_2','KEY_3','KEY_4','KEY_5',\n        'NUM_1','NUM_2','NUM_3','NUM_4','NUM_5'")
write('src/main.lua',s)

