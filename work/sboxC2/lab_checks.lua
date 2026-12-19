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
    tap(294,358)
    ok(has('治疗核心') and require('buildings').wall.seconds==wallTime,'switch build target without change')
    tap(484,358);btn('KEY_4');btn('ENTER')
    ok(require('buildings').core.seconds==4 and require('buildings').wall.seconds==wallTime,'home duration only changes selected building')
    tap(100,475)
    ok(require('buildings').core.seconds==2,'home undo restores selected building')
    tap(148,358)
    tap(485,140);btn('KEY_2');tap(470,538)
    ok(view.info.alive==2 and cfg.wave.count==2,'immediate reads typed quantity')
    tap(90,538)
    tap(430,475)
    ok(cfg.wave.count==3 and cfg.wave.delay==0,'reset only home parameters')
    tap(480,75)
    cursor(pos(475,190))
    ok(frame(566) and lab.blocked() and has('初始木材'),'unfold restores controls')
    local old=cfg.world.wood
    local n=press(pos(475,190))
    cursor(W-10,400)
    release(n)
    ok(cfg.world.wood==old,'release outside cancels')
    tap(475,190)
    ok(cfg.world.wood==old+1 and wall.wood()==old+1,'single increment per click')
    tap(402,190)
    local count=cfg.wave.count
    btn('KEY_2');btn('SPACE');btn('KEY_4')
    ok(lab.typing() and has('24|') and cfg.wave.count==count and not foes()
        and view.stage=='ready','typing blocks wave shortcuts')
    btn('ENTER')
    local disk=require 'lab_store'
    local saved,seq=disk.load(cfg.spec)
    ok(not lab.typing() and cfg.world.wood==24 and wall.wood()==24
        and saved and saved.world.wood==24 and seq>0,'typed value saved and read back')
    tap(402,190)
    for i=1,4 do btn('KEY_9') end
    btn('ENTER')
    ok(lab.typing() and has('输入无效') and cfg.world.wood==24,'invalid edit stays pending')
    btn('ESCAPE')
    ok(lab.open and not lab.typing(),'escape cancels edit only')
    tap(80,491)
    ok(cfg.world.wood==old+1,'undo restores previous input')
    tap(328,190)
    ok(cfg.world.wood==old and wall.wood()==old,'restore starting balance')
    tap(340,73)
    local speed=cfg.hero.speed
    local function dragSpeed()
        local slider=press(pos(95,371))
        advance(.12)
        cursor(pos(200,371))
        advance(.15)
        local before=disk.load(cfg.spec)
        ok(cfg.hero.speed==speed and before.hero.speed==speed,'slider preview does not commit')
        return slider
    end
    local slider=dragSpeed()
    btn('ESCAPE')
    release(slider)
    local cancelled=disk.load(cfg.spec)
    ok(lab.open and cfg.hero.speed==speed and cancelled.hero.speed==speed,'escape cancels pending slider')
    release(dragSpeed())
    local changed=disk.load(cfg.spec)
    -- 50 + (200-40)/484 * 700 = 281.4，按 10 取整。
    ok(cfg.hero.speed==280 and changed.hero.speed==280,'slider commits once at snapped release point')
    tap(80,491)
    ok(cfg.hero.speed==speed,'undo restores whole drag in one step')
    tap(360,116)
    ok(has('巨蝎') and has('同类全部') and has('选中个体'),'monster scopes')
    tap(360,116)
    ok(has('疾行虫') and has('生命上限'),'next monster')
    tap(468,154)
    local hp=cfg.bug.hp
    tap(475,190)
    ok(cfg.bug.hp==hp+10 and has('仅影响之后生成'),'future template increment')
    tap(328,190)
    tap(38,116);tap(38,116);tap(38,116)
    ok(has('来敌设置') and has('每批数量'),'wave settings')
    tap(525,116)
    ok(has('波次间隔') and has('2 / 2'),'wave paging')
    tap(525,116)
    local direction=cfg.wave.dir
    local plus=direction<3
    tap(plus and 475 or 328,346)
    local after,version=disk.load(cfg.spec)
    ok(after and after.wave.dir==direction+(plus and 1 or -1) and version>seq,'wave save advances')
    tap(plus and 328 or 475,346)
    tap(340,491)
    ok(has('已恢复设置') and cfg.wave.dir==direction and cfg.bug.hp==hp,'reload all from disk')
    tap(530,25)
    ok(not lab.open and not panel.open,'close hit area')
    btn('F8')
    tap(201,73)
    ok(not lab.open and panel.open and has('视距'),'camera from rules')
    btn('ESCAPE')
    ok(not panel.open and not lab.open and not foes(),'camera dismissed without spawning')
end
