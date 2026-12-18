from pathlib import Path
w=Path(__file__).resolve().parents[1]
p=w/'src/field_hud.lua'
s=p.read_text(encoding='utf8')
s=s[:s.index("    local grid=")]+"""    -- 复用原图已验证的首行，其余八个位置留空，不改变网格尺寸、边距或布局。
    for i=5,12 do get(('commands.slot%02d'):format(i)):set_visible(false) end
"""+s[s.index("    local actions="):]
s='\n'.join(line for line in s.splitlines() if not any(k in line for k in [':set_pos(',':set_ui_size(',':set_ui_gridview_', 'label:set_font_size']))+'\n'
p.write_text(s,encoding='utf8')
p=w/'target/pointer.lua'
s=p.read_text(encoding='utf8')
s=s.replace("""    if dx*dx + dy*dy <= (330 * scale)^2 then
        return y3.point.create(x + dx, y + dy, z)
    end""","""    -- 有效投影虽远也必须据此判空，不能回退到较近的地面坐标。
    return y3.point.create(x + dx, y + dy, z)""")
p.write_text(s,encoding='utf8')
