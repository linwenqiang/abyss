from pathlib import Path
w=Path(__file__).resolve().parent
a=w.parent/'demo01'
src=w/'src'
L=a/'Abyss01/maps/EntryMap/script'
s=(L/'main.lua').read_text(encoding='utf8')
s=s.replace('local cx,cy,scale = 0,0,1.20',"""local scale = 1.20
local camera = require 'camera02'
local lastF1 = -1""").replace('Abyss01','Abyss02')
s=s[:s.index('local function camera()')]+s[s.index('local function outline'):]
s=s.replace('    camera()','    lastF1=-1\n    camera.reset()').replace('    follow()\n','').replace('    y3.timer.wait(.35,camera)\n','')
s=s.replace("    local dx,dy=520,-210\n    if (x-cx)*dx+(y-cy)*dy>0 then dx,dy=-dx,-dy end","""    -- 只看角色与可玩边界，移镜不影响刷怪。
    local dx,dy=520,-210
    if x+dx>3500 then dx=-dx end
    if y+dy< -3500 then dy=-dy end""")
s=s.replace("    if k=='SPACE' then","""    if k=='F1' then
        local t=now()
        selected='hero'
        if t-lastF1<=.36 then
            camera.center()
            lastF1=-1
            trace('CENTER round=%d',round)
        else lastF1=t end
    elseif k=='SPACE' then""").replace("'M','S','R'","'M','S','R','F1'").replace("pointer.mark(dest,player,cx,cy)","pointer.mark(dest,player)")
s=s.replace('    GameAPI.set_global_visibility_of_billboard',"""    camera.init(player,function() return hero end)
    GameAPI.set_global_visibility_of_billboard""")
assert 'cx' not in s and 'follow()' not in s
(src/'main.lua').write_text(s,encoding='utf8')
p=(L/'pointer.lua').read_text(encoding='utf8')
p=p[:p.index('    local dx,dy=point:get_x()')]+"""    -- 移镜时逐帧重新投影，不使用上一帧镜头中心或固定距离。
    local ww,wh=y3.ui.get_window_width(),y3.ui.get_window_height()
    local ok,u,v=pcall(y3.game.world_pos_to_camera_pos,point)
    if not (ok and u and v and wh>0 and u>=0 and v>=0 and u<=ww and v<=wh) then
        for _,n in ipairs(arrows) do n:set_visible(false) end
        return
    end
    local k=1080/wh
    local x,y=u*k,v*k
"""+p[p.index('    local r=9+51'):]
p=p.replace(',cx,cy','').replace('Demo01','Demo02').replace('固定 9999 镜头。先用镜头参数估算落点，原生投影可用时随镜头平滑移动。','原生投影不可用时只显示世界粒子。')
(src/'pointer.lua').write_text(p,encoding='utf8')
(w/'pack.cjs').write_text((a/'pack.cjs').read_text().replace("'ground/merged'","'../demo01/Abyss01/maps/EntryMap'"))
s=(a/'qa2/Fixed.cs').read_text().replace(r'\work\demo01"',r'\work\demo02"').replace(r'\qa2',r'\qa').replace('RetryProbe','Probe').replace('RetryCold','Cold').replace('Abyss01','Abyss02')
(w/'qa/Fixed.cs').write_text(s)

