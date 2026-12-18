from pathlib import Path
f=Path(__file__).resolve().parent/'console/camera_panel.lua'
s=f.read_text(encoding='utf8')
if 'o.shadow' not in s:
 s=s.replace('        o.n:set_text(str)','        o.n:set_text(str)\n        if o.shadow then o.shadow:set_text(str) end')
 s=s.replace('if o.visible~=v then o.n:set_visible(v);o.visible=v end','''if o.visible~=v then
        o.n:set_visible(v)
        if o.shadow then o.shadow:set_visible(v) end
        o.visible=v
    end''')
 s=s.replace('    if o.size then o.n:set_font_size(math.max(1,math.floor(o.size*scale+.5))) end','''    if o.size then
        local px=math.max(1,math.floor(o.size*scale+.5))
        o.n:set_font_size(px)
        if o.shadow then
            o.shadow:set_ui_size(o.w*scale,o.h*scale)
            o.shadow:set_pos((o.x+o.w/2+1)*scale,(bodyH-o.y-o.h/2-1)*scale)
            o.shadow:set_font_size(px)
        end
    end''')
 s=s.replace("    o.size=size\n    o.n:set_text_alignment", """    o.size=size
    -- 文字阴影使用独立、不可交互的下层标签，和主字共享状态及裁切范围。
    local shadow=bg:create_child('文本')
    shadow:set_visible(false)
    shadow:set_intercepts_operations(false)
    shadow:set_anchor(.5,.5)
    shadow:set_z_order(5)
    shadow:set_text_alignment(center and '中' or '左','中')
    shadow:set_text_color(0,0,0,183)
    o.shadow=shadow
    o.n:set_text_alignment""")
 s=s.replace("    feedback.n:set_text_alignment(ok and '左' or '右','中')","    feedback.n:set_text_alignment(ok and '左' or '右','中')\n    feedback.shadow:set_text_alignment(ok and '左' or '右','中')")
 f.write_text(s,encoding='utf8')
