-- SceneUI creation takes the serialized template UID. Names address its children.
local M={}
local ANCHOR='f134a467-960c-4a02-93f4-52348ac6773e'
local SITE='7e9e7d53-9267-44de-9024-ef9a103d07c2'
function M.open(player,point,unit)
    local scene
    if unit then
        scene=assert(y3.scene_ui.create_scene_ui_at_player_unit_socket(ANCHOR,player,unit,'origin',20000,false),
            'missing unit socket SceneUI')
    else
        scene=assert(y3.scene_ui.create_scene_ui_at_point(ANCHOR,point,20000,0))
    end
    assert(scene.handle,'invalid SceneUI handle')
    local ok,root=pcall(scene.get_ui_comp_in_scene_ui,scene,player,'Pivot')
    if not ok or not root then scene:remove_scene_ui();error('missing SceneUI Pivot') end
    root:set_intercepts_operations(false)
    return {scene=scene,root=root}
end

function M.close(tag)
    if tag and tag.scene then
        tag.scene:remove_scene_ui()
        tag.scene=nil
    end
end

function M.caption(tag,s,dy,font,color,dx)
    if not tag.text then
        local n=tag.root:create_child('文本')
        n:set_anchor(.5,.5)
        n:set_ui_size(286,34)
        n:set_text_alignment('中','中')
        n:set_intercepts_operations(false)
        n:set_visible(true)
        tag.text=n
    end
    local n=tag.text
    if tag.dy~=dy then n:set_pos(dx or 0,dy);tag.dy=dy end
    if tag.font~=font then n:set_font_size(font);tag.font=font end
    if tag.color~=color then n:set_text_color(color[1],color[2],color[3],255);tag.color=color end
    if tag.s~=s then n:set_text(s);tag.s=s end
end

function M.progress(bar,value,duration)
    if bar.fraction==value then return end
    if value then
        if not bar.fraction then
            bar:set_max_progress_bar_value(100)
            bar:set_visible(true)
        end
        bar:set_current_progress_bar_value(100*value,bar.fraction and duration or 0)
    else bar:set_visible(false) end
    bar.fraction=value
end

local gold={255,228,171}
function M.work(d,point,step,rate)
    local tag=d.siteTag
    if not tag then
        local scene=y3.scene_ui.create_scene_ui_at_point(SITE,point,20000,0)
        local bar=assert(scene:get_ui_comp_in_scene_ui(d.player,'Work'))
        bar:set_intercepts_operations(false)
        bar:set_anchor(.5,.5)
        bar:set_pos(0,61)
        bar:set_ui_size(114,11)
        tag={scene=scene,bar=bar,root=bar}
        d.siteTag=tag
    end
    local total=d.duration*step
    local f=math.min(1,d.work/total)
    -- Interpolate the next work interval natively. Settlement remains in wall.
    if tag.bar.fraction==nil then M.progress(tag.bar,f,0) end
    local dt=math.min(step,(total-d.work)/rate)
    M.progress(tag.bar,math.min(1,(d.work+rate*dt)/total),dt)
    M.caption(tag,('施工 %d%%'):format(math.floor(f*100)),25,16,gold,57)
end
return M
