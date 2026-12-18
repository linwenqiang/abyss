from pathlib import Path
w=Path(__file__).resolve().parent
def read(p):return p.read_text(encoding='utf-8-sig')
old=w.parent/'demo0322/src'
s=read(old/'main.lua').replace('0322','0330')
head=s[:s.index('local function paint()')].replace('local building, placed, notice = false, false, nil','local building,notice=false,nil')
part=read(w/'part.lua')
chunk=part[:part.index('local function say')]
part=part[len(chunk):]
head=head.replace('local function feedbackContext',chunk+'local focus\nlocal function feedbackContext').replace("    if index<=4 and camera.edgeReport then", """    ctx=ctx..(' n=%d live=%d elapsed=%.2f first=%.2f heal=%.1f hits=%d'):format(total,info.alive or 0,
        info.elapsed or 0,info.first or -1,info.heal or 0,counters or 0)
    if index==6 and camera.edgeReport then""")
part=part.replace('-- SPAWN',s[s.index('local function spawn('):s.index('local function reset()')]).replace('-- MOVE',s[s.index('local last_moving'):s.index('local pending=')])
part=part.replace("local current=live(beast)","local current=live(focus) and focus or live(beast)").replace("selected=='enemy' and u==beast","selected=='enemy' and u==focus").replace("stage='reset'","stage='reset'\n    focus=nil")
part=part.replace("        if beast and not live(beast) then","        if focus and not live(focus) then focus,selected=nil,'hero' end\n        if beast and not live(beast) then").replace("beast,selected=nil,'hero'","beast=nil")
part=part.replace("    beast,order,aim,dest=u,", "    focus=u\n    beast,order,aim,dest=u,").replace("attack(live(beast) and beast or nearest()", "attack(live(focus) and focus or live(beast) and beast or nearest()")
part=part[:part.index("        if u then\n            beast=u")]+"""        focus=u
"""+part[part.index('        refresh()\n    elseif u and not aim'):]
part=part.replace("if k=='HERO' then selected", "if k=='HERO' then focus=nil; selected").replace("        selected='hero'\n        if t-lastF1","        selected='hero'\n        focus=nil\n        if t-lastF1")
tail=s[s.index('local function start()'):].replace("'F7','F8','ESCAPE'", "'F7','F8','ESCAPE','KEY_1','KEY_3','NUM_1','NUM_3'").replace("    y3.game:event('单位-受到伤害后'", "    y3.game:event('单位-受到伤害时',guardHit)\n    y3.game:event('单位-受到伤害后'")
(w/'src/main.lua').write_text(head+part+read(w/'events.lua')+tail,encoding='utf8')
cam=read(old/'camera02.lua').replace("function M.close()", """function M.expanded()
    return panelBuilt and panel.open and not panel.collapsed or false
end
function M.close()""")
(w/'src/camera02.lua').write_text(cam,encoding='utf8')

