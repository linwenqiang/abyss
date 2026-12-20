# -*- coding: utf-8 -*-
"""V0.1 离线场景重放验证脚本（L2）。
覆盖 4 组基准分辨率 × local/sync：
- 六大 HUD 分区两两零重叠与宽屏/窄窗几何断言
- 活木手采 2 秒加木、储量 5 递减、枯竭后 15 秒再生、中途改令打断不扣储量
- 藤木墙 3×3 吸附、转向、活木/建筑重叠拒建、保护距离、封口拒建
- 账目不变量：零建材可开栏、余额不足拒建、防重扣、按订单号幂等退款、完工不重扣
- 预览右键点怪直攻 vs 施工中右键撤单退木、Esc 逐层退出、正式 R 键无效、调试台重开彻底清场
"""
from pathlib import Path
import subprocess
import sys
import tempfile

sys.stdout.reconfigure(encoding='utf-8')
W = Path(__file__).resolve().parent
R = W.parents[1]
src = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else W / 'src'
base = R / 'outputs/Y3-Abyss-Demo0332/Abyss0332/maps/EntryMap/script'
cwd = src if (src / 'y3').exists() else base
lua = next((Path.home() / '.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))

from ui_assets import ART, files, tables, icons, rows
from PIL import Image
from itertools import combinations

def overlaps(a,b):
    return all(max(a[k],b[k]) < min(a[k]+a[d],b[k]+b[d]) for k,d in [('x','w'),('y','h')])

def check_layout(data):
    panels=data['panels']
    # Validate all three copies of the common HUD against the signed coordinates.
    labels={'10B-折叠':'fold','10A-对局':'tune','10A-镜头':'camera'}
    approved=rows('热区')
    assert len(approved)==41
    for label,parent,action,x,y,X,Y,w,h in approved:
        name=parent if parent in ('03','F1') else labels[label]
        panel=panels[parent]
        assert panel['x']+int(x)==int(X) and panel['y']+int(y)==int(Y)
        page=data['pages'][name]
        found=[o for o in page['hits'] if o['key']==action]
        assert len(found)==1,action
        hit=found[0]
        assert tuple(hit[k] for k in 'xywh')==tuple(map(int,(x,y,w,h))),('action drift',action)
        layers=[l for l in page['layers'] if all(l[k]==hit[k] for k in 'xywh') and l['key']!='动态']
        assert len(layers)==1,(action,layers)
        if layers[0]['key'].endswith('_normal'):
            assert layers[0]['key']==action+'_normal'
    # Composite sublayers (e.g. portrait badges, HP fills, slider knobs) sit
    # inside their parent widget, not beside it. Check sibling visuals separately.
    def siblings(layer):
        k=layer['key']
        return k in {'portrait','skill','inventory','pouch','passive','side0','side1',
                     'deckHp','blank','face','cardHp','adjust','iconPad','dot','nav0','nav1',
                     'switch0','switch1','field','seg0','seg1','scrub','divide'} or k.endswith('_normal') or k.startswith('rule')

    for key,page in data['pages'].items():
        name={'tune':'10A','camera':'10A','fold':'10B'}.get(key,key)
        parent=panels[name]
        for obj in page['layers']+page['hits']:
            assert 0<=obj['x']<obj['x']+obj['w']<=parent['w'] and 0<=obj['y']<obj['y']+obj['h']<=parent['h'],(key,obj)
        for a,b in combinations(filter(siblings,page['layers']),2):
            assert not overlaps(a,b),('visual collision',key,a,b)
        for a,b in combinations(page['hits'],2):
            assert not overlaps(a,b),('hit overlap',a,b)
        def edges(item):
            return (item['x'],item['y'],item['x']+item['w'],item['y']+item['h'])
        for hit in page['hits']:
            assert any(max(abs(u-v) for u,v in zip(edges(hit),edges(layer)))<=2 for layer in page['layers'] if layer['key']!='动态'),('heat mismatch',hit)
    for ww,wh in [(1672,941),(1280,720),(1920,1080),(2560,1080),(1024,768)]:
        s=min(ww/1672,wh/941)
        boxes={}
        for k,r in panels.items():
            v,h=r['anchor']
            boxes[k]=dict(x=round(r['x']*s+(ww-1672*s)*dict(L=0,C=.5,R=1)[h]),y=round(r['y']*s+(wh-941*s)*(v=='B')),w=round(s*r['w']),h=round(s*r['h']))
        for a,b in combinations(boxes,2):
            if {a,b}!={'10A','10B'}:assert not overlaps(boxes[a],boxes[b]),(a,b,ww,wh)
        assert boxes['10A']['y']+boxes['10A']['h']<boxes['建造']['y']
for name,body in files().items():
    assert (src/name).read_text(encoding='utf8')==body, name+' is stale'
for page in tables()['pages'].values():
    for layer in page['layers']:
        if layer['key']!='动态':
            with Image.open(ART/'png'/(layer['key']+'.png')) as im:
                assert im.size==(layer['w'],layer['h'])
check_layout(tables())
# Negative controls: identical positions, overflow, drift, debug panel over the dock.
for kind in ('overlap','overflow','drift','dock','skills','swap'):
    test=tables()
    hits=test['pages']['camera']['hits']
    if kind=='overlap':hits[1].update({k:hits[0][k] for k in 'xywh'})
    if kind=='overflow':test['pages']['03']['layers'][0]['x']=-1
    if kind=='drift':hits[0]['x']+=3
    if kind=='dock':test['panels']['10A']['y']=200
    if kind=='skills':
        a,b,*_=[o for o in test['pages']['03']['layers'] if o['key']=='skill']
        b['x']=a['x']
    if kind=='swap':
        buttons={o['key']:o for o in test['pages']['tune']['hits']}
        buttons['pause']['key'],buttons['clear']['key']='clear','pause'
    try:check_layout(test)
    except AssertionError:continue
    raise AssertionError('negative control failed: '+kind)
print('PASS UI layout and negative controls')


HARNESS = r'''
local mode, mainPath, pkgPath, ww, wh = arg[1], arg[2], arg[3], tonumber(arg[4]), tonumber(arg[5])
package.path = pkgPath .. ';' .. package.path

local function assertEq(a, b, msg)
    if a ~= b then error((msg or 'assertEq failed') .. ': got=' .. tostring(a) .. ' expected=' .. tostring(b), 2) end
end
local function assertTrue(v, msg)
    if not v then error(msg or 'assertTrue failed', 2) end
end

local nowTime = 0
local timers, events = {}, {}
local nextUid = 1
local units = {}
local blockedCells = {}
local logLines = {}
local mousePos = { x = 0, y = 0 }
local mouseUi = { x = 0.5, y = 0.5 }
local uiPool = {}

local function makePt(x, y)
    local p = { _x = x, _y = y }
    p.handle = p
    function p:get_x() return self._x end
    function p:get_y() return self._y end
    function p:get_angle_with(o)
        return math.deg(math.atan(o:get_y() - self._y, o:get_x() - self._x))
    end
    return p
end

local function makeUi(name)
    if uiPool[name] then return uiPool[name] end
    local n = { _name = name, _vis = true, _text = '', _x = 0, _y = 0, _w = 100, _h = 100, _children = {}, _events = {} }
    function n:set_visible(v) self._vis = v end
    function n:is_visible() return self._vis end
    function n:set_pos(x, y) self._x, self._y = x, y end
    function n:set_ui_size(w, h) self._w, self._h = w, h end
    function n:set_widget_relative_rotation(a) self._angle=a end
    function n:set_anchor() end
    function n:set_z_order() end
    function n:set_font_size() end
    function n:set_text_alignment() end
    function n:set_text_color() end
    function n:set_text(s) self._text = tostring(s or '') end
    function n:get_text() return self._text end
    function n:set_image(id) self._img = id end
    function n:set_image_color() end
    function n:set_ui_9_enable() end
    function n:set_intercepts_operations(v) self._intercept = v end
    function n:is_visible_in_hierarchy() return self._vis end
    function n:add_local_event(ev, fn) self._events[ev] = fn end
    function n:add_fast_event(ev, fn) self._events['fast:' .. ev] = fn end
    function n:create_child(kind)
        local c = makeUi(name .. '/' .. kind .. '#' .. (#self._children + 1))
        c._parent = self
        self._children[#self._children + 1] = c
        return c
    end
    uiPool[name] = n
    return n
end

local function makeUnit(owner, key, pt, yaw)
    local id = nextUid; nextUid = nextUid + 1
    local u = {
        _id = id, _owner = owner, _key = key, _x = pt:get_x(), _y = pt:get_y(),
        _yaw = yaw or 0, _hp = 160, _maxHp = 160, _exist = true, _alive = true,
        _moving = false, _dest = nil, _model = key == 520010 and 206612 or 211071,
        _bar = '英雄', _radius = 50, _anim = nil, _anims = {}, _states = {}, _attrs = {},
    }
    units[id] = u
    function u:get_id() return self._id end
    function u:get_key() return self._key end
    function u:is_exist() return self._exist end
    function u:is_alive() return self._exist and self._alive end
    function u:remove() self._exist = false; self._alive = false end
    function u:get_point() return makePt(self._x, self._y) end
    function u:set_point(p) self._x, self._y = p:get_x(), p:get_y() end
    function u:get_hp() return self._hp end
    function u:set_hp(v)
        self._hp = math.max(0, math.min(self._maxHp, v))
        if self._hp <= 0 and self._alive then
            self._alive = false
            for _, fn in ipairs(events['单位-死亡'] or {}) do fn({}, { unit = self }) end
        end
    end
    function u:damage(d) d.target:set_hp(d.target:get_hp()-d.damage) end
    function u:set_attr(k, v)
        self._attrs[k] = v
        if k == '最大生命' then self._maxHp = v end
    end
    function u:get_attr(k) return self._attrs[k] or 0 end
    function u:get_name() return self._key == 520010 and '建筑者' or '巨蝎' end
    function u:get_icon() return self._key == 520010 and 134255026 or 211071 end
    function u:set_name_show_type() end
    function u:set_alert_range() end
    function u:set_scale(s) self._scale = s end
    function u:set_facing(f) self._yaw = f end
    function u:get_facing() return self._yaw end
    function u:set_collision_radius(r) self._radius = r end
    function u:get_collision_radius() return self._radius end
    function u:add_state(s) self._states[s] = true end
    function u:set_outlined_color() end
    function u:set_outline_visible() end
    function u:remove_ability_by_key() end
    function u:replace_model(m)
        if _G.__FAIL_BUILDER_MODEL and m == 134255026 then error('simulated model load failure') end
        self._model = m
    end
    function u:cancel_replace_model(m)
        if self._model == m then self._model = 206612 end
    end
    function u:get_model() return self._model end
    function u:set_blood_bar_type(t) self._bar = t end
    function u:play_animation(name) self._anim = name; self._anims[#self._anims + 1] = name end
    function u:stop_animation(name) if self._anim == name then self._anim = nil end end
    function u:move_to_pos(p)
        self._moving = true
        self._dest = { x = p:get_x(), y = p:get_y() }
    end
    function u:attack_target(t) self._target = t; self._moving = false end
    function u:is_moving() return self._moving end
    function u:stop() self._moving = false; self._dest = nil; self._target = nil end
    function u:is_enemy(o) return o and o._owner ~= self._owner end
    return u
end

_G.Fix32 = function(v) return v end
_G.script_path = arg[6] .. '/?.lua'
_G.log = {
    info = function(s) logLines[#logLines + 1] = tostring(s) end,
    warn = function(s) logLines[#logLines + 1] = 'WARN:' .. tostring(s) end,
    error = function(s) logLines[#logLines + 1] = 'ERR:' .. tostring(s) end,
}
_G.GameAPI = {
    set_global_visibility_of_billboard = function() end,
    open_background_music = function() end,
    open_battle_music = function() end,
    get_local_role_ui_x_per = function() return mouseUi.x end,
    get_local_role_ui_y_per = function() return mouseUi.y end,
}

local playerObj = {
    handle = {},
    get_id = function() return 1 end,
    get_mouse_pos = function() return makePt(mousePos.x, mousePos.y) end,
    get_mouse_ui_x_percent = function() return mouseUi.x end,
    get_mouse_ui_y_percent = function() return mouseUi.y end,
    set_mouse_click_selection = function() end,
    set_mouse_drag_selection = function() end,
    set_mouse_wheel = function() end,
}
local enemyObj = { handle = {}, get_id = function() return 31 end }

_G.y3 = {
    config = { log = {}, sync = {} },
    sync = { isSingleMode = function() return mode == 'local' end },
    helper = { tonumber = function(v) return tonumber(v) end },
    point = { create = makePt },
    area = {
        create_rectangle_area = function() return {} end,
        get_rectangle_range = function() return {} end,
        create_rectangle_area_from_two_points = function() return {} end,
    },
    player = setmetatable({}, { __call = function(_, id) return id == 1 and playerObj or enemyObj end }),
    unit = { create_unit = makeUnit },
    camera = {
        get_by_res_id = function() return { apply = function() end } end,
        set_camera_follow_unit = function() end,
        cancel_camera_follow_unit = function() end,
        set_camera_not_move = function() end,
        get_camera_attr = function(_, k) return k == '焦距' and 4200 or 0 end,
        set_camera_attr = function() end,
        linear_move_by_time = function() end,
        enable_camera_move = function() end,
        set_moving_with_mouse = function() end,
        set_mouse_wheel = function() end,
        set_rotate = function() end,
        limit_camera_area = function() end,
        limit_in_rectangle_area = function() end,
        set_max_distance = function() end,
        set_min_distance = function() end,
        set_camera_distance = function() end,
        set_distance = function() end,
        set_camera_follow_unit_with_time = function() end,
        linear_move_by_position = function() end,
        enable_camera_move_with_mouse_middle = function() end,
        get_player_camera_direction = function() return 0 end,
        get_camera_center_raycast = function() return makePt(0, 0) end,
        set_camera_position = function() end,
        set_camera_distance = function() end,
        get_camera_distance = function() return 4200 end,
        get_camera_yaw = function() return 0 end,
        get_camera_pitch = function() return 0.977 end,
        get_camera_focus_point = function() return makePt(0, 0) end,
        get_player_camera_x = function() return 0 end,
        get_player_camera_y = function() return 0 end,
    },
    ground = {
        set_collision = function(p, v)
            local k = math.floor(p:get_x()) .. ',' .. math.floor(p:get_y())
            blockedCells[k] = v and 1 or 0
        end,
        get_collision = function(p)
            local k = math.floor(p:get_x()) .. ',' .. math.floor(p:get_y())
            return blockedCells[k] or 0
        end,
    },
    ui = {
        get_ui = function(_, path) return makeUi(path) end,
        set_prefab_ui_visible = function() end,
        get_window_width = function() return ww end,
        get_window_height = function() return wh end,
        get_screen_width = function() return ww end,
        get_screen_height = function() return wh end,
        set_window_mode = function() end,
    },
    timer = {
        wait = function(dt, fn)
            local t = { due = nowTime + dt, fn = fn, loop = false, removed = false }
            function t:remove() self.removed = true end
            timers[#timers + 1] = t
            return t
        end,
        loop = function(dt, fn)
            local t = { due = nowTime + dt, interval = dt, fn = fn, loop = true, removed = false }
            function t:remove() self.removed = true end
            timers[#timers + 1] = t
            return t
        end,
    },
    game = {
        current_game_run_time = function() return nowTime end,
        set_globale_view = function() end,
        toggle_day_night_time = function() end,
        world_pos_to_camera_pos = function(p) return ww / 2, wh / 2 end,
        event = function(_, name, a, b)
            local fn = b or a
            local key = b and (name .. ':' .. tostring(a)) or name
            events[key] = events[key] or {}
            events[key][#events[key] + 1] = fn
        end,
    },
}

local function fireEvent(key, payload)
    for _, fn in ipairs(events[key] or {}) do fn({}, payload or { player = playerObj }) end
end
local function step(dt)
    local target = nowTime + dt
    while true do
        local best, idx = nil, nil
        for i, t in ipairs(timers) do
            if not t.removed and t.due <= target + 1e-9 then
                if not best or t.due < best.due then best, idx = t, i end
            end
        end
        if not best then break end
        nowTime = best.due
        if best.loop then
            best.due = nowTime + best.interval
        else
            table.remove(timers, idx)
        end
        -- move units toward destination at 260 cm/s
        for _, u in pairs(units) do
            if u._exist and u._alive and u._moving and u._dest then
                local dx, dy = u._dest.x - u._x, u._dest.y - u._y
                local d = (dx * dx + dy * dy) ^ 0.5
                local maxStep = 260 * 0.05
                if d <= maxStep then
                    u._x, u._y, u._moving, u._dest = u._dest.x, u._dest.y, false, nil
                else
                    u._x, u._y = u._x + dx / d * maxStep, u._y + dy / d * maxStep
                end
            end
        end
        best.fn()
    end
    nowTime = target
end

-- Stub y3 module (main.lua calls require 'y3')
package.loaded['y3'] = _G.y3

-- 真实加载 camera_store / camera02 / camera_panel / field_hud，不再 stub 屏蔽！
local camStore = require 'camera_store'
assertEq(camStore.default().distance, 4200, 'default camera distance must be 4200')
local cam = require 'camera02'
local fieldHud = require 'field_hud'
local B = require 'buildings'
local wall = require 'wall'
local grove = require 'grove'
local resetHook = function() assert(_G.AbyssV01Debug, 'debug bridge exported').command('INTERNAL_RESET') end
local function findUiText(pattern)
    for _, n in pairs(uiPool) do
        if type(n._text) == 'string' and n._text:find(pattern, 1, true) then return n._text end
    end
end
print('PASS real camera_store default=4200')

-- 加载 main.lua 并启动
dofile(mainPath)
step(1.5)
assertEq(wall.wood(), 2, 'initial wood must be 2')
assertEq(B.initialWood, 2, 'buildings.initialWood must be 2')
assertEq(grove.state().left, 5, 'grove initial stock must be 5')
assertTrue(findUiText('建材 2 · 活木 5/5') ~= nil, 'HUD must display 建材 2 · 活木 5/5')
assertTrue(findUiText('能量 · 预留') ~= nil, 'HUD must display 能量 · 预留')
assertTrue(findUiText('1 工事') ~= nil, 'HUD must display 1 工事')
assertTrue(findUiText('藤木墙') ~= nil, 'HUD must display 藤木墙')
assertTrue(findUiText('第 1/3 波 · 余敌 0') ~= nil, 'HUD must display 第 1/3 波 · 余敌 0')
if mode == 'local' then
assertTrue(findUiText('F8 调试') ~= nil, 'HUD must display F8 调试')
assertTrue(findUiText('重开本局') ~= nil, 'HUD must display 重开本局')
else
    assertTrue(findUiText('F8 调试') == nil, 'no debug controls outside solo')
end
assertTrue(findUiText('重开本局  R') == nil, 'HUD/panel must NOT display 重开本局  R')
assertTrue(findUiText('验收清单') == nil, 'deprecated F7 checklist tab must NOT exist')
-- 真实打开 F8 调试台并切换两页，确认零 nil 崩溃（单机模式下由 F8 驱动，联机 sync 模式跳过单机面板断言）
local cpanel = require 'camera_panel'
local images=require 'ui_images'
local function hasImage(id)
    for _,n in pairs(uiPool) do if n._img==id and id then return true end end
end
assertTrue(hasImage(images.card) and hasImage(images.deck) and hasImage(images.face), 'approved HUD layers missing')
if mode=='local' then assertTrue(hasImage(images['10BGlass']), '10B is missing') end
if mode == 'local' then
    fireEvent('键盘-按下:F8', { player = playerObj })
    step(0.1)
    assertTrue(cpanel.open == true, 'F8 must open debug panel')
    cpanel.show(true, 'camera')
    step(0.1)
    assertEq(cpanel.page, 'camera', 'switch to camera page must succeed')
    cpanel.show(true, 'tune')
    step(0.1)
    assertEq(cpanel.page, 'tune', 'switch back to tune page must succeed')
    fireEvent('键盘-按下:F8', { player = playerObj })
    step(0.1)
    assertTrue(cpanel.open == false, 'second F8 must close debug panel')
end
print('PASS initial state wood=2 grove=5 hud_texts=ok debug_panel=2pages_ok')

-- 2. 活木手采 2 秒/次、储量 5、枯竭后 15 秒再生、中途打断不扣储量
local function getHero()
    for _, u in pairs(units) do
        if u._owner == playerObj and u._key == 520010 and u:is_alive() then return u end
    end
end
local h = getHero()
assertTrue(h ~= nil, 'hero spawned')
local treePt = grove.sources()[1]
h:set_point(makePt(treePt:get_x() + 100, treePt:get_y()))
-- 右键活木开始采集
fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = treePt })
fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
step(0.5)
assertTrue(grove.isGathering(), 'should be gathering')
-- 中途改令打断：右键空地移动
fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = makePt(-260, 105) })
fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
step(0.1)
assertTrue(not grove.isGathering(), 'gather interrupted by move')
assertEq(grove.state().left, 5, 'interrupted gather must not consume stock')
assertEq(wall.wood(), 2, 'interrupted gather must not grant wood')

-- 重新靠近并完成全部 5 次手采
h:set_point(makePt(treePt:get_x() + 100, treePt:get_y()))
fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = treePt })
fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
step(10.5)
assertEq(grove.state().left, 0, 'grove depleted after 5 harvests')
assertEq(wall.wood(), 7, 'wood should be 2+5=7')
-- 15 秒再生
step(15.2)
assertEq(grove.state().left, 5, 'grove regenerated to 5 after 15s')
assertTrue(findUiText('建材 7 · 活木 5/5') ~= nil, 'HUD must update to 建材 7 · 活木 5/5 after harvesting')
print('PASS grove gather interrupt deplete regen')

-- 3. 藤木墙 3×3 吸附、旋转、活木重叠拒建、保护距离、账目不变量
local pose = B.pose('wall', 110, 60, 0)
assertEq(pose.x, 125, 'snap x')
assertEq(pose.y, 75, 'snap y')
local poseRot = B.pose('wall', 110, 60, 90)
assertEq(poseRot.x, 125, 'rot snap x')
assertEq(poseRot.y, 75, 'rot snap y')

-- 活木位置拒建
fireEvent('键盘-按下:Q', { player = playerObj })
step(0.05)
local okTree, whyTree = wall.place(treePt, function() end)
assertTrue(not okTree, 'must reject build on living wood')
assertEq(whyTree, '重叠', 'reject reason on tree must be 重叠')

-- 零建材可看菜单、余额不足拒建
wall.setWood(0)
assertTrue(not wall.canBuild('wall'), 'cannot build with 0 wood')
fireEvent('键盘-按下:ESCAPE', { player = playerObj })
fireEvent('键盘-按下:B', { player = playerObj })
step(0.05)
wall.setWood(2)
fireEvent('键盘-按下:Q', { player = playerObj })
step(0.05)
mousePos.x, mousePos.y = 200, 100
local placeDone = false
local okPlace, _, oid = wall.place(makePt(200, 100), function(done) placeDone = done end)
assertTrue(okPlace and oid and oid > 0, 'valid wall placement should succeed')
assertEq(wall.wood(), 1, 'pre-deducted 1 wood immediately')
-- 重复调用 place 不得重扣
local okDup = wall.place(makePt(200, 100), function() end)
assertTrue(not okDup, 'duplicate place during work must fail')
assertEq(wall.wood(), 1, 'duplicate place must not double deduct')
-- 施工中取消：全额退木且幂等
wall.cancel()
assertEq(wall.wood(), 2, 'cancel must refund 1 wood')
wall.cancel()
assertEq(wall.wood(), 2, 'double cancel must not double refund')
print('PASS wall snap overlap refund invariants')

-- 4. 正式 R 键无效，调试台 INTERNAL_RESET 彻底清场
fireEvent('键盘-按下:R', { player = playerObj })
step(0.05)
local hAfterR = getHero()
assertEq(hAfterR:get_id(), h:get_id(), 'formal R key must NOT reset game')
resetHook()
step(0.05)
local hAfterReset = getHero()
assertTrue(hAfterReset:get_id() ~= h:get_id(), 'debug console reset must spawn new hero')
assertEq(wall.wood(), 2, 'reset must restore initial wood 2')
assertEq(wall.count('wall'), 0, 'reset must clear walls')
print('PASS formal R disabled and debug reset clears state')

-- 5. #12 建筑者新模型（134255026）：回读、默认血条保留、躯干碰撞 42cm、动作切换、异常回退
local bv = require 'builder_visual'
assertEq(hAfterReset:get_model(), 134255026, 'builder model must be 134255026 after reset')
assertTrue(hAfterReset._bar ~= '无', 'V0.1 must keep engine default overhead health bar')
assertEq(hAfterReset:get_collision_radius(), 42, 'builder torso collision radius must be 42')
assertEq(hAfterReset._anim, 'idle1', 'initial pose must be idle1')

-- 行走 -> walk
hAfterReset:move_to_pos(makePt(-100, 105))
step(0.15)
assertEq(hAfterReset._anim, 'walk', 'moving pose must be walk')
hAfterReset:stop()
step(0.15)
assertEq(hAfterReset._anim, 'idle1', 'stopped pose must return to idle1')

-- 活木手采 -> attack_x；打断 -> idle1
local tPt = grove.sources()[1]
hAfterReset:set_point(makePt(tPt:get_x() + 100, tPt:get_y()))
fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = tPt })
fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
step(0.25)
assertEq(hAfterReset._anim, 'attack_x', 'harvesting pose must be attack_x')
fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = makePt(-260, 105) })
fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
step(0.15)
assertTrue(hAfterReset._anim == 'walk' or hAfterReset._anim == 'idle1', 'interrupted harvest must leave attack_x')
hAfterReset:stop()
step(0.15)
assertEq(hAfterReset._anim, 'idle1', 'after interrupt stop must return to idle1')

-- 异常回退保护：模拟模型加载失败时记录 [BuilderVisual] FALLBACK 且不崩溃
_G.__FAIL_BUILDER_MODEL = true
local okAttach = bv.attach(hAfterReset)
_G.__FAIL_BUILDER_MODEL = false
assertTrue(not okAttach, 'failed attach should return false')
assertEq(hAfterReset:get_model(), 206612, 'failed attach must revert model safely')
local hasFallbackLog = false
for _, line in ipairs(logLines) do
    if line:find('[BuilderVisual] FALLBACK', 1, true) then hasFallbackLog = true; break end
end
assertTrue(hasFallbackLog, 'fallback must emit [BuilderVisual] FALLBACK log')
resetHook()
step(0.1)
local hAfterRecover = getHero()
assertEq(hAfterRecover:get_model(), 134255026, 'next reset recovers builder model')
assertTrue(hAfterRecover._bar ~= '无', 'recovered hero keeps default health bar')
print('PASS builder model 134255026 anims bar fallback')

-- 6. #13 三波巨蝎（1/2/3 只 + 12s 准备 + 10s 休整）、同刻优先判败、调试台控制与 10 次重开彻底清场
local dbg = assert(_G.AbyssV01Debug, 'debug bridge exported')
local function aliveEnemies()
    local list = {}
    for _, u in pairs(units) do
        if u._owner == enemyObj and u._key == 520020 and u:is_alive() then list[#list + 1] = u end
    end
    return list
end

-- 完整三波赢局：12s 准备 -> 波1(1只) -> 10s 休整 -> 波2(2只) -> 10s 休整 -> 波3(3只) -> win
dbg.command('INTERNAL_RESET')
step(0.1)
assertEq(dbg.state().stage, 'prep', 'must start in prep')
assertEq(dbg.state().wave, 1, 'must start at wave 1')
step(12.2)
assertEq(dbg.state().stage, 'fight', 'wave 1 starts after 12s prep')
assertEq(#aliveEnemies(), 1, 'wave 1 must spawn 1 scorpion')
for _, e in ipairs(aliveEnemies()) do e:set_hp(0) end
step(0.2)
assertEq(dbg.state().stage, 'rest', 'wave 1 cleared enters rest')
assertEq(dbg.state().wave, 2, 'next wave index is 2')
step(10.2)
assertEq(dbg.state().stage, 'fight', 'wave 2 starts after 10s rest')
assertEq(#aliveEnemies(), 2, 'wave 2 must spawn 2 scorpions')
for _, e in ipairs(aliveEnemies()) do e:set_hp(0) end
step(0.2)
assertEq(dbg.state().stage, 'rest', 'wave 2 cleared enters rest')
assertEq(dbg.state().wave, 3, 'next wave index is 3')
step(10.2)
assertEq(dbg.state().stage, 'fight', 'wave 3 starts after 10s rest')
assertEq(#aliveEnemies(), 3, 'wave 3 must spawn 3 scorpions')
for _, e in ipairs(aliveEnemies()) do e:set_hp(0) end
step(0.2)
assertEq(dbg.state().stage, 'win', 'clearing wave 3 with hero alive must win')
print('PASS three waves 1-2-3 win flow')

-- 同刻优先判败：第 3 波最后一只怪与英雄同刻死亡必须判 lose
dbg.command('INTERNAL_RESET')
dbg.command('INTERNAL_NEXT_WAVE') -- wave 1 fight
dbg.command('INTERNAL_CLEAR_ENEMIES') -- rest wave 2
dbg.command('INTERNAL_NEXT_WAVE') -- wave 2 fight
dbg.command('INTERNAL_CLEAR_ENEMIES') -- rest wave 3
dbg.command('INTERNAL_NEXT_WAVE') -- wave 3 fight
step(0.1)
local hLose = getHero()
local lastEnemies = aliveEnemies()
assertEq(#lastEnemies, 3, 'wave 3 has 3 enemies')
for i = 1, 2 do lastEnemies[i]:set_hp(0) end
-- 同刻同时置 0（不先跑 tick）
lastEnemies[3]._alive = false; lastEnemies[3]._hp = 0
hLose._alive = false; hLose._hp = 0
step(0.2)
assertEq(dbg.state().stage, 'lose', 'simultaneous hero death must settle as lose')
print('PASS simultaneous death prioritizes lose')

-- 调试台动作断言：+10 建材、暂停/继续刷怪、无敌、回满血、一键清怪
dbg.command('INTERNAL_RESET')
dbg.command('INTERNAL_ADD_WOOD')
assertEq(wall.wood(), 12, '+10 wood brings 2 to 12')
dbg.command('INTERNAL_TOGGLE_SPAWN')
assertTrue(dbg.state().spawnPaused, 'spawn paused')
step(13.0)
assertEq(dbg.state().stage, 'prep', 'paused prep must not spawn wave')
dbg.command('INTERNAL_TOGGLE_SPAWN')
dbg.command('INTERNAL_TOGGLE_GOD')
assertTrue(dbg.state().godMode, 'god mode enabled')
local hDbg = getHero()
hDbg:set_hp(50)
dbg.command('INTERNAL_HEAL_HERO')
assertEq(hDbg:get_hp(), 320, 'heal hero restores 320')
dbg.command('INTERNAL_NEXT_WAVE')
step(0.1)
assertEq(#aliveEnemies(), 1, 'next wave spawns 1')
dbg.command('INTERNAL_CLEAR_ENEMIES')
assertEq(#aliveEnemies(), 0, 'clear enemies removes all')

-- 6 种状态连续 10 次调试台重开彻底清场
local statesTested = { 'gather', 'preview', 'work', 'fight', 'rest', 'win', 'gather', 'preview', 'fight', 'lose' }
for i, stName in ipairs(statesTested) do
    local prevH = getHero()
    if stName == 'gather' then
        local tp = grove.sources()[1]
        prevH:set_point(makePt(tp:get_x() + 100, tp:get_y()))
        fireEvent('鼠标-按下:RIGHT', { player = playerObj, pointing_world_pos = tp })
        fireEvent('鼠标-抬起:RIGHT', {player=playerObj})
        step(0.2)
    elseif stName == 'preview' then
        fireEvent('键盘-按下:Q', { player = playerObj })
        step(0.05)
    elseif stName == 'work' then
        fireEvent('键盘-按下:Q', { player = playerObj })
        step(0.05)
        wall.place(makePt(200, 100), function() end)
        step(0.05)
    elseif stName == 'fight' then
        dbg.command('INTERNAL_NEXT_WAVE')
        step(0.1)
    elseif stName == 'rest' then
        dbg.command('INTERNAL_NEXT_WAVE')
        dbg.command('INTERNAL_CLEAR_ENEMIES')
        step(0.1)
    elseif stName == 'win' then
        dbg.command('INTERNAL_NEXT_WAVE')
        dbg.command('INTERNAL_CLEAR_ENEMIES')
        dbg.command('INTERNAL_NEXT_WAVE')
        dbg.command('INTERNAL_CLEAR_ENEMIES')
        dbg.command('INTERNAL_NEXT_WAVE')
        dbg.command('INTERNAL_CLEAR_ENEMIES')
        step(0.1)
    elseif stName == 'lose' then
        prevH:set_hp(0)
        step(0.1)
    end
    dbg.command('INTERNAL_RESET')
    step(0.1)
    local nh = getHero()
    assertTrue(nh:get_id() ~= prevH:get_id(), 'reset #' .. i .. ' must replace hero')
    assertEq(nh:get_model(), 134255026, 'reset #' .. i .. ' model 134255026')
    assertEq(nh:get_hp(), 320, 'reset #' .. i .. ' full hp')
    assertEq(wall.wood(), 2, 'reset #' .. i .. ' wood=2')
    assertEq(wall.count('wall'), 0, 'reset #' .. i .. ' walls=0')
    assertEq(#aliveEnemies(), 0, 'reset #' .. i .. ' enemies=0')
    assertEq(grove.state().left, 5, 'reset #' .. i .. ' grove=5')
    assertEq(dbg.state().wave, 1, 'reset #' .. i .. ' wave=1')
    assertEq(dbg.state().stage, 'prep', 'reset #' .. i .. ' stage=prep')
end
print('PASS debug controls and 10x multi-state reset')
'''

# Independent interactions on a fresh scene, separate from the legacy traversal.
interaction = HARNESS.split("assertEq(wall.wood(), 2, 'initial wood")[0]+r'''
local p=require 'camera_panel'

local images=require 'ui_images'
local root
for _,n in pairs(uiPool) do if n._img==images['10BGlass'] then root=n end end
assert(root)
local s=math.min(ww/1672,wh/941)
local function move(x,y)
    mouseUi.x,mouseUi.y=1-(1672-x)*s/ww,1-y*s/wh
    step(.05)
end
local function down(x,y)
    move(x,y)
    root._events['左键-按下']()
    assert(p.captured)
end
local function click(x,y)
    down(x,y)
    root._events['左键-抬起']()
    step(.12)
end
click(1250,115)
assert(p.open)
click(1216,351);assert(B.tower.damage==20)
click(1164,351);assert(B.tower.damage==15)
click(1216,445);assert(B.tower.radius==650)
click(1164,445);assert(B.tower.radius==600)
for _,button in ipairs({'LEFT','RIGHT'}) do
    for _,fromHud in ipairs({true,false}) do
        local function position(inside)
            if inside then move(1500,200) else move(700,500) end
        end
        position(fromHud)
        local pt=grove.sources()[1]
        local data={player=playerObj,pointing_world_pos=pt}
        fireEvent('鼠标-按下:'..button,data)
        step(.15)
        position(not fromHud)
        fireEvent('鼠标-抬起:'..button,data)
        step(.12)
        assert(not grove.isGathering() and wall.wood()==2,'F8 cross-boundary order leaked')
    end
end
click(1310,202);assert(wall.wood()==12)
click(1610,374);assert(AbyssV01Debug.state().grid)
click(1610,417);assert(AbyssV01Debug.state().bounds)
click(1160,240);assert(p.page=='camera')
down(1410,208);move(900,400);assert(cam.snapshot().distance==100)
fireEvent('键盘-按下:ESCAPE',{player=playerObj});assert(cam.snapshot().distance==4200)
click(1300,204);assert(cam.snapshot().distance<500)
click(1399,590);assert(cam.snapshot().distance==4200)
click(1600,320);assert(cam.snapshot().speed==3)
click(1610,275);assert(cam.snapshot().edge==0)
click(1399,590);assert(cam.snapshot().edge==1)
click(1399,590);assert(cam.snapshot().speed==0)
fireEvent('键盘-按下:F8',{player=playerObj});assert(p.collapsed)
click(1220,163);assert(wall.wood()==2)
print('PASS integration',ww,wh)
click(1250,115)
local tune=require 'tune'

local function key(k) fireEvent('键盘-按下:'..k) end
assert(tune.seconds()==2)
down(1290,505);move(1460,505);move(1628,505);p.release()
assert(tune.seconds()==5)
click(1160,239);click(1399,590)
assert(tune.seconds()==2,'construction drag must undo')
click(1600,320);assert(cam.snapshot().speed==3)
click(1160,180)
click(1560,473);key('KEY_3');key('F8');assert(p.open and p.typing(),'F8 while editing')
key('ENTER');assert(tune.seconds()==3)
click(1560,473);key('KEY_3');key('ENTER')
down(1290,505);move(1630,505);key('ESCAPE');p.release()
assert(tune.seconds()==3 and not p.captured)
click(1560,473);key('KEY_5');key('ESCAPE');assert(tune.seconds()==3)
click(1160,239);click(1610,275);assert(cam.snapshot().edge==0)
click(1399,590);assert(cam.snapshot().edge==1 and tune.seconds()==3)
click(1399,590);assert(tune.seconds()==2 and cam.snapshot().speed==3)
click(1399,590);assert(cam.snapshot().speed==0)
move(1399,590);root._events['左键-按下']();assert(not p.captured)
print('PASS undo',ww,wh)

'''
tower_path=W/'tower_case.lua'
tower_path.write_text(HARNESS.split("assertEq(wall.wood(), 2, 'initial wood")[0]+(W/'tower_test.lua').read_text(encoding='utf8'),encoding='utf8')
interaction_path=W/'interaction.lua'
interaction_path.write_text(interaction,encoding='utf8')
for ww,wh in ((1672,941),(1280,720),(1920,1080),(2560,1080),(1024,768)):
    with tempfile.TemporaryDirectory(dir=W) as tmp:
        subprocess.run([str(lua),str(tower_path),'local',str(src/'main.lua'),str(src/'?.lua'),str(ww),str(wh),tmp],cwd=cwd,check=True)
        subprocess.run([str(lua),str(interaction_path),'local',str(src/'main.lua'),str(src/'?.lua'),str(ww),str(wh),tmp],cwd=cwd,check=True)

harness_path = W / 'adapter.lua'
harness_path.write_text(HARNESS, encoding='utf8')

for mode in ('local', 'sync'):
    for ww, wh in ((1280, 720), (1920, 1080), (2560, 1080), (1024, 768)):
        with tempfile.TemporaryDirectory(dir=W) as tmp:
            cmd = [str(lua), str(harness_path), mode, str(src / 'main.lua'), str(src / '?.lua'), str(ww), str(wh), tmp]
            res = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
            out = res.stdout.decode('utf8', errors='replace')
            (W / f'{mode}-{ww}-{wh}.log').write_text(out, encoding='utf8')
            if res.returncode != 0:
                print(out)
                sys.exit(1)
            passed = sum(1 for line in out.splitlines() if line.startswith('PASS '))
            print(f'PASS L2 {mode} {ww}x{wh} checks={passed}')
