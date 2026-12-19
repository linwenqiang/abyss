-- Append after journey.lua in the same chunk. Use the adapter's isolated save directory.
do
    local scale=1.08
    local function pos(x,y) return W-(574-x)*scale,1080-94-y*scale end
    local function tap(x,y)
        local hit=press(pos(x,y))
        advance(.02)
        release(hit)
    end
    local function labelAt(text)
        local found
        for _,n in ipairs(children) do
            if visible(n) and n.text==text and n.parent and n.parent.z==110 then
                assert(not found,'duplicate lab glyphs '..text)
                found=n
            end
        end
        return assert(found,'missing lab label '..text)
    end
    ok(not lab.open and not panel.open and not foes(),'closed after reset')
    btn('F8')
    tap(48,73)
    local title=labelAt('试玩控制台')
    local bg=title.parent
    local x,y=bounds(bg)
    ok(lab.open and x>=0 and x+bg.w<=W and y>=310 and y+bg.h<=1080-65,'rules clear HUD')
    local function frame(height)
        local left,bottom=bounds(bg)
        return math.abs(left-(W-574*scale))<1 and math.abs(bottom+bg.h-986)<1
            and math.abs(bg.w-564*scale)<1 and math.abs(bg.h-height*scale)<1
    end
    ok(frame(566),'expanded bounds at top right')
    for _,t in ipairs({'试玩控制台','通用工具','来敌等待','重开本局'}) do
        local n=labelAt(t)
        local l,b=bounds(n)
        local hit=assert(locate(l+n.w/2,b+n.h/2))
        ok(n.font>=18*scale and n.alpha==255 and n.green>=210 and not n.intercepts
            and (hit==bg or n.z>hit.z),'opaque readable label above hit area '..t)
    end
    tap(475,25)
    ok(lab.open and frame(112) and not has('来敌等待'),'fold hides fields and keeps header')
    local restart,spawn=locate(pos(90,81)),locate(pos(461,81))
    ok(restart and spawn and restart~=spawn and restart~=bg and spawn~=bg
        and has('重开本局') and has('立即来敌'),'folded actions remain distinct')
    for _,pt in ipairs({{475,190},{200,215},{48,447},{461,538}}) do
        cursor(pos(pt[1],pt[2]))
        local hit=locate(pos(pt[1],pt[2]))
        ok(not lab.blocked() and not (hit and (hit==bg or hit.parent==bg)),
            'folded hidden area passes through '..pt[2])
    end
    tap(461,81)
    ok(foes() and view.stage=='fight','folded immediate spawns')
    tap(90,81)
    ok(not foes() and lab.open and frame(112),'folded reset keeps controls')
    local titleHit=press(pos(120,25))
    cursor(pos(120,220));advance(.12);release(titleHit)
    local _,low=bounds(bg)
    ok(low<1080-94-bg.h-180,'folded panel can move down')
    titleHit=press(pos(120,220))
    cursor(pos(120,25));advance(.12);release(titleHit)
    ok(frame(112),'folded panel returns to top')
    tap(475,25)
    ok(has('来敌等待') and has('施工时长') and not has('出一批'),'clean home restored')
    local wallTime=require('buildings').wall.seconds
    tap(200,366);tap(274,198)
    ok(has('治疗核心') and require('buildings').wall.seconds==wallTime,'change duration target')
    tap(484,366);btn('KEY_4');btn('ENTER')
    ok(require('buildings').core.seconds==4 and require('buildings').wall.seconds==wallTime,'edit only selected building')
    tap(90,479)
    ok(require('buildings').core.seconds==2,'undo duration')
    tap(475,190);btn('KEY_2');tap(470,538)
    ok(view.info.alive==2 and cfg.wave.count==2,'immediate reads typed quantity')
    tap(90,538);tap(430,479)
    ok(cfg.wave.count==2 and has('确认还原'),'restore requires confirmation')
    tap(430,479)
    ok(cfg.wave.count==3 and cfg.wave.delay==0,'restore group')
    tap(210,75)
    ok(has('生命上限') and has('当前英雄'),'hero template accessible')
    local speed=cfg.hero.speed
    local disk=require 'lab_store'
    local function dragSpeed()
        local n=press(pos(96,394));advance(.13);cursor(pos(200,394));advance(.14)
        ok(cfg.hero.speed==speed,'drag only previews')
        return n
    end
    local n=dragSpeed()
    btn('ESCAPE');release(n)
    ok(lab.open and cfg.hero.speed==speed,'cancel drag')
    release(dragSpeed())
    ok(cfg.hero.speed==280 and disk.load(cfg.spec).hero.speed==280,'hero speed persisted')
    tap(90,479)
    ok(cfg.hero.speed==speed,'undo hero speed')
    tap(545,401)
    ok(has('攻击间隔'),'scroll down exposes next row')
    tap(545,194)
    ok(has('生命上限'),'scroll back')
    tap(65,131)
    ok(has('射击塔') and has('减速陷阱'),'direct picker')
    tap(280,393)
    ok(has('每次采得'),'wood picker')
    tap(485,278);btn('KEY_4');btn('ENTER')
    ok(disk.load(cfg.spec).wood.yield==4,'wood template persisted')
    tap(85,479)
    ok(cfg.wood.yield==1,'undo wood')
    tap(75,75);tap(257,131)
    tap(205,229)
    ok(cfg.wave.kind==2,'select monster by name')
    tap(80,229);tap(295,403)
    ok(cfg.wave.dir==2,'select direction')
    tap(105,403)
    ok(cfg.wave.dir==1,'reset direction')
    tap(476,75);tap(413,131)
    tap(230,270);tap(230,270)
    ok(require('presets').exists(1),'saved preset')
    tap(440,199);tap(80,75)
    tap(460,190);btn('KEY_6');btn('ENTER')
    ok(cfg.wave.count==6 and disk.load(cfg.spec).wave.count==3,'temporary changes do not persist')
    tap(480,75);tap(413,131);tap(464,270);tap(464,270)
    ok(cfg.wave.count==3,'load preset')
    tap(80,75);tap(90,479)
    ok(cfg.wave.count==6,'preset one undo')
    tap(480,75);tap(413,131);tap(90,479);tap(90,479)
    ok(cfg.wave.count==3 and not require('rules').temporary,'discard transient changes')
    tap(342,73)
    ok(lab.open and not panel.open and has('镜头视距'),'embedded camera')
    local cam3=require 'camera02'
    local before=cam3.snapshot().distance
    tap(462,190);btn('KEY_2');btn('KEY_5');btn('KEY_0');btn('KEY_0');btn('ENTER')
    ok(cam3.snapshot().distance==2500 and require('camera_store').load().distance==2500,'camera integrated real store')
    cam3.setOption('distance',before)
    tap(413,131);tap(492,366)
    ok(cfg.showRange==false,'disable range')
    tap(492,366)
    ok(cfg.showRange==true,'enable range')
    tap(545,401);tap(500,366)
    ok(cfg.guides and has('占地与怪物间距'),'show footprint debug')
    tap(545,401);tap(500,366)
    ok(cfg.route and has('移动引导线'),'show navigation')
    tap(57,75);tap(450,131)
    tap(123,311)
    ok(has('恢复出怪'),'pause spawn separately')
    tap(123,311)
    ok(has('暂停出怪'),'resume spawn independently')
    tap(266,384)
    ok(lab.frozen and softPaused,'soft pause requested')
    tap(530,24)
    ok(not lab.frozen and not softPaused,'close resumes game')
    ok(not panel.open and not lab.open and not foes(),'camera dismissed without spawning')
    btn('F8');tap(53,75);tap(443,131);tap(130,225)
    ok(wall.wood()==15,'quick add wood')
    tap(449,538);advance(.18)
    ok(foes(),'spawn from tools')
    tap(358,310)
    ok(foes() and has('确认清除'),'clear requires confirmation')
    tap(358,310)
    ok(not foes() and wall.wood()==15,'clear retains resources')
    tap(86,538);tap(53,75)
    for _=1,2 do
        for _,x in ipairs({205,345,480,54}) do tap(x,74) end
    end
    local stable=#children
    for _=1,6 do
        for _,x in ipairs({205,345,480,54}) do tap(x,74) end
    end
    ok(#children==stable,'repeated tabs reuse UI nodes')
    tap(204,75)
    cursor(pos(452,278))
    local evt=localMode and 'ET_ASYNC_MOUSE_WHEEL_EVENT' or 'ET_MOUSE_WHEEL_EVENT'
    emit(evt..':244',{__role_id=1,__mouse_wheel=0xF4});advance(.15)
    ok(has('攻击间隔'),'scroll by wheel in panel')
    btn('ESCAPE')
end
