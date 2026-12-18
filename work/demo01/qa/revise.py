from pathlib import Path
q=Path(__file__).resolve().parent
w=q.parent
def fix(name,pairs):
    p=w/name
    s=p.read_text(encoding='utf8')
    for a,b in pairs:
        assert a in s,a
        s=s.replace(a,b)
    p.write_text(s,encoding='utf8')
fix('src/field_hud.lua',[
("""    block:set_anchor(.5,.5)
    block:set_pos(960,126)
    get('band_bg')""","""    -- 整条面板左右锚定。沿用编辑器的边距，手设 x 会移动左边界。
    get('band_bg'):set_visible(true)"""),
("""    grid:set_ui_size(538,108)
    grid:set_ui_gridview_size(130,108)
    grid:set_pos(1321,119)""","""    grid:set_ui_gridview_size(130,136)
    grid:set_ui_gridview_margin(43,43,0,0)"""),
("""            n:set_ui_size(130,108)
            n:set_pos(65,54)""","""            -- 背景与透明按钮四边贴合，随单元格拉伸。"""),
("icon:set_pos(65,70)","icon:set_pos(65,84)"),("key:set_pos(107,91)","key:set_pos(107,117)"),("label:set_pos(65,23)","label:set_pos(65,31)"),
("mon and '巨蝎   ·   敌对'","mon and '巨蝎  ·  敌对'"),("来自深渊    /    训练场","来自深渊  ·  训练场"),
])
fix('src/main.lua',[("105,338,1.28","105,112,1.28"),("pointer.mark(dest,player)","pointer.mark(dest,player,cx,cy)")])
fix('target/pointer.lua',[
("        or ((front - 76)","        or ((front - 225) / 54)^2 + ((side - 117) / 48)^2 <= 1\n        or ((front - 58) / 59)^2 + ((side - 133) / 52)^2 <= 1\n        or ((front - 76)"),
])
fix('qa/pointer_test.lua',[
("math.atan(p.y-y,p.x-x)","math.atan(p.x-x,p.y-y)"),
("front*math.cos(a)-side*math.sin(a)","front*math.sin(a)+side*math.cos(a)"),
("front*math.sin(a)+side*math.cos(a)+raise","front*math.cos(a)-side*math.sin(a)+raise"),
("            check(130,204", """            check(258,98*sign,72,'projected-claw')
            check(226,126*sign,72,'projected-claw')
            check(295,110*sign,72,'ground')
            check(130,204""")])
fix('qa/run.lua',[("abyss01_171215_","abyss01_171215b_"),('and t>2.13','and t>2.25'),
('and t>4.58','and t>4.62'),('and t>4.87','and t>5.18'),('and t>5.24','and t>5.52'),
("x+scale*(f*math.cos(a)-s*math.sin(a)),y+scale*(f*math.sin(a)+s*math.cos(a))","x+scale*(f*math.sin(a)+s*math.cos(a)),y+scale*(f*math.cos(a)-s*math.sin(a))"),
("""        -- 同一帧原生拾取应覆盖地面
        right(y3.point.create(-380,180))
        queue('RIGHT',{player=player,unit=beast},true)""","""        for i,v in ipairs({{-44,-243},{48,73},{-54,-215},{31,59},{19,-195},{80,-5},{160,-325},{246,-19},{-115,-235},{0,132},{26,-96},{-1,72},{-40,-311}}) do
            local p=y3.point.create(v[1],v[2])
            local ok,part=pointer.hit(beast,p,player,scale)
            local px,py=y3.game.world_pos_to_camera_pos(p)
            trace('SCREEN n=%d x=%d y=%d screen=%.1f,%.1f ok=%s part=%s',i,v[1],v[2],px,py,tostring(ok),part)
        end
        right(y3.point.create(-44,-243))
        y3.timer.wait(.08,function() right(y3.point.create(48,73)) end)""")])

