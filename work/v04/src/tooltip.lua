local meme=require 'meme'
local geometry=require 'battle_layout'
local T={width=454,height=206}
local actions={
    [1]={'Q  ·  基础构筑','Q 后左键放置，T 旋转，右键或 Esc 取消。','预览时右键点敌人转攻，施工后首次右键只退木。','空载可阻挡，装入模因赋予能力。'},
    [3]={'R  ·  维修','选中受损构筑后按 R，确认消耗后靠近维修。','人物装入生机可加快维修。'},
    [4]={'D  ·  拆除','选中构筑后按 D，确认返木后拆除。','已装模因自动回包。'},
}
function T.read(x,y,width,carrier,quote,busy,arming)
    if not x or not y then return end
    local _,slot,group,i=geometry.hit(x,y,width)
    local k,status
    if slot then
        if not carrier then return {'模因槽','请先选中人物、基础构筑或敌人'} end
        if not meme.slots(carrier)[slot].open then
            if carrier.enemy then return {'未解锁槽位','敌方只读'} end
            local wall=require 'wall'
            local price,wood=wall.unlimited() and 0 or require('research').price(slot),wall.wood()
            local nextSlot=meme.capacityOf(carrier)+1
            local ready=nextSlot==slot
            return {ready and ('点击解锁第 %d 槽'):format(slot) or ('第 %d 槽 · 请先解锁第 %d 槽'):format(slot,nextSlot),
                ('消耗 %d 建材（当前建材 %d）'):format(price,wood),
                wood<price and ('还差 %d 建材'):format(price-wood) or '5、6、7、8、9、0 选槽 · 同类效果不叠加',
                affordable=ready and wood>=price}
        end
        k=meme.slots(carrier)[slot].item
        if not k then
            return {'空模因槽',carrier.enemy and '敌方只读 · 此槽未携带模因' or '5、6、7、8、9、0 选槽 · 点背包再点槽装入'}
        end
        status=carrier.enemy and '敌方生效中 · 只读 · 击杀该敌人精准掠夺'
            or arming and ('当前生效 · 点击尝试换入'..arming..' · Esc 取消选择')
            or (carrier==meme.hero and '人物' or '构筑')..'第 '..slot..' 槽生效中 · '..(((carrier.activeSlot or 1)==slot) and '点击拔出或按 V' or '先选中，再点击拔出或按 V')
    elseif group==2 then
        k=meme.pageKey(i)
        if not k then return end
        status=carrier and carrier.enemy and '敌方只读 · 选回人物或构筑后可装入' or '5～0 选槽后按 '..k..' 装入，也可点击背包再点目标'
    elseif group==1 then
        if i==4 and (busy or quote) then return {'取消操作','点击或按右键取消当前操作'} end
        if i==3 and quote then return {'确认操作','点击确认本次维修或拆除'} end
        if i==2 and meme.pages()>1 then return {'模因背包 · 点击翻页',('第 %d/%d 页'):format(meme.page,meme.pages())} end
        if i==1 then
            local wall=require 'wall'
            return {actions[1][1],('消耗 %d 建材 · 工时 %g 秒'):format(require('buildings').cost('base'),wall.seconds()),actions[1][2],actions[1][3],actions[1][4]}
        end
        if not busy then return actions[i] end
    end
    if not k then return end
    local d=meme.catalog[k].help
    return {meme.name(k)..'   [ '..k..' ]     背包 × '..meme.bag[k],
        '【装在基础构筑】'..d[1],'【装在人物】'..d[2],'【敌方携带】'..d[3],'【双槽联动】'..d[4],status,badge=meme.badges[k]}
end
-- 先取可操作对象，再取其下方的事件区域。提示与点击共用命中测试。
function T.world(p,u,t,event,entries,hero)
    if not p then return end
    local x,y=p:get_x(),p:get_y()
    if u then
        local k=require('tide').get(u)
        if k then
            local drop=meme.count(k)>0 and ('击杀掠夺 · '..meme.role(k)) or '无模因掉落'
            local hint=k.boss and '注意顶栏蓄力，避开潮纹' or k.surge and '潮区内加速 · 引出边界可解除' or '左键查看模因 · 右键攻击'
            return {k.name,('生命 %d/%d · 攻击 %d'):format(math.ceil(u:get_hp()),math.ceil(u:get_attr('最大生命')),math.floor(u:get_attr('物理攻击'))),drop,hint},u
        end
    end
    local w=require('wall').pick(p)
    if w then
        local status=w.job and w.job.action..'中' or w.hp<w.maxHp and '受损' or '完好'
        local cap=meme.capacityOf(w)
        return {(w.form and require('research').forms[w.form] or w.spec.name)..' · '..status,
            ('耐久 %d/%d · 已装 %d/%d 槽'):format(math.ceil(w.hp),w.maxHp,meme.count(w),cap),
            meme.role(w),cap<6 and ('下个槽位需要 %d 建材'):format(require('wall').unlimited() and 0 or require('research').price(cap+1)) or '六槽已开',
            w.job and '右键或 Esc 取消作业' or '左键选中 · R 维修 · D 拆除'},w
    end
    local n=require('grove').pick(p)
    if n then
        local data=require('buildings').wood
        local wait=math.max(0,math.ceil((n.empty or t)+data.regen-t))
        local stock=('%d/%d 份'):format(n.left,n.capacity)
        local status=n.group and n.rich and ('%s · 已获 %d 晶髓'):format(n.group.name,n.total)
            or n.rich and ('剩 %ds · 本次已获 %d 建材'):format(math.max(0,math.ceil(n.expires-t)),n.total)
            or n.left==0 and ('%ds 后再生'):format(wait) or '采尽后可再生'
        return {(n.rich and n.group and '深渊晶髓' or n.rich and '原质富矿  ×2' or '活木')..' · '..stock,status,
            n.rich and n.group and ('每份 %d 晶髓 · 每颗可换 3 活木'):format(require('research').yield()) or ('每份 %d 建材 · 装采集模因可持续采集'):format(data.yield*(n.rich and 2 or 1)),
            n.rich and '右键手采 · 范围内的采集构筑会优先开采' or '右键手采 · 采集构筑可自动转向下一处'},n
    end
    if hero then
        local q=hero:get_point()
        if (x-q:get_x())^2+(y-q:get_y())^2<=65^2 then
            return {'开拓者',('生命 %d/%d · %s'):format(math.ceil(hero:get_hp()),math.ceil(hero:get_attr('最大生命')),meme.role(meme.hero)),
                'F1 回中 · 长按跟随 · 滚轮缩放','Q 建造 · 右键移动、采集或攻击'},hero
        end
    end
    if event and event.phase~='result' and event.x then
        local dx,dy=math.abs(event.x-x),math.abs(event.y-y)
        if event.hx and dx<=event.hx and dy<=event.hy or dx*dx+dy*dy<=180^2 then
            if event.id=='convergence' then return {event.name,event.hint},event.id end
            return {event.name,event.phase=='forecast' and ('%ds 后出现'):format(event.seconds) or ('剩余 %ds'):format(event.seconds),event.hint},event.id
        end
    end
    for _,q in ipairs(entries or {}) do
        local dx,dy=x-q:get_x(),y-q:get_y()
        if dx>=-65 and dx<=210 and math.abs(dy)<72 then
            return {'危险出怪口','红色箭头指示进攻方向','沿来路布置防线，入口留出通行空间'},q
        end
    end
end
function T.anchor(x,width,height,h,y,occupied)
    local px,py,pw,ph=require('camera_panel').bounds()
    local function crosses(left,bottom)
        return px and left<px+pw+6 and left+T.width>px-6 and bottom<py+ph+6 and bottom+h>py-6
    end
    if not y then
        local left=math.max(10,math.min(x-T.width/2,width-T.width-10))
        local bottom=math.min(313,height-h-10)
        if crosses(left,bottom) then left=math.max(10,px-T.width-10) end
        return left,bottom
    end
    -- 先试指针两边，再逐行找离目标近且不压血条、徽章、飘字和调试台的位置。
    local margin=T.width+58
    local right=x<margin or x>=width/2 and x<=width-margin
    local first,other=x+48,x-T.width-48
    if not right then first,other=other,first end
    local start=y-h*.5
    if x<margin or x>width-margin then
        if y+112+h<=height-175 then start=y+112
        elseif y-60-h>=312 then start=y-60-h end
    end
    local minY,maxY=312,height-h-175
    start=math.max(minY,math.min(start,maxY))
    local best,left,bottom
    local function test(l,b)
        if l<10 or l+T.width>width-10 or b<minY or b>maxY or crosses(l,b) then return end
        local score=occupied and occupied.overlap(l-6,b-6,T.width+12,h+12) or 0
        if not best or score<best then best,left,bottom=score,l,b end
        return score==0
    end
    local function row(b) return test(first,b) or test(other,b) end
    if not row(start) then
        for i=32,maxY-minY+32,32 do
            if row(math.min(maxY,start+i)) or row(math.max(minY,start-i)) then break end
        end
    end
    return left or math.max(10,math.min(first,width-T.width-10)),bottom or start
end
return T
