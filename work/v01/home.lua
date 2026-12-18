-- 施工后给两局提供同一个可见参照。标记不吞输入，不传送，也不改变右键落点。
local homeMark
local function markStart()
    if stage~='prep' or building or not live(hero) or dist(hero:get_point(),y3.point.create(-260,105))<110 then
        if homeMark then homeMark:set_visible(false) end
        return
    end
    local x,y=y3.game.world_pos_to_camera_pos(y3.point.create(-260,105))
    local w,h=y3.ui.get_window_width(),y3.ui.get_window_height()
    if not x or not y or h<=0 or x<0 or x>w or y<h*.17 or y>h*.92 then
        if homeMark then homeMark:set_visible(false) end
        return
    end
    if not homeMark then
        homeMark=y3.ui.get_ui(player,'CommandHUD'):create_child('文本')
        homeMark:set_intercepts_operations(false)
        homeMark:set_anchor(.5,.5)
        homeMark:set_ui_size(120,58)
        homeMark:set_z_order(36)
        homeMark:set_font_size(19)
        homeMark:set_text_alignment('中','中')
        homeMark:set_text_color(255,224,144,235)
        homeMark:set_text('◇ 起点')
    end
    homeMark:set_pos(x*1080/h+21,y*1080/h)
    homeMark:set_visible(true)
end
