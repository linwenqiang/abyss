-- V0.7 建筑目录（严格依据 Mono/规范/系统-建造.md 已定版）
-- 场景单位为厘米。每格 50 cm，地面格决定逻辑占地，高度按角色视觉比例定。
local B = {
    initialWood = 8,
    cell = 50,
    limit = 3500,
    pickRadius = 52, heroClearance = 65, enemyClearance = 85,
    standGap = 160,
    arriveRange = 45,
    interruptRange = 55,
    sourceHalf = 75, -- 活木 3×3 逻辑占地半宽（150×150 cm，可穿行不可叠建）
    wood = {
        stock = 18,
        seconds = 2,
        yield = 1,
        regen = 15,
        range = 165,
        model = 134226312,
        scale = 0.32,
    },
    base = {
        name = '基础构筑', category = 'defense', hotkey = 'Q',
        radius = 600, damage = 15, interval = 1,
        enabled = true, cost = 1, seconds = 2,
        blocks = true, demolishSeconds = 2, rotate = true, maxHp = 144,
        repairCost = 1, repairSeconds = 2, repairFraction = 1,
        unit = 520002, model = 134268084, scale = 2, yaw = 90,
        cols = 3, rows = 3, anchor = { x = 0, y = 0 }, sizeCm = { 145.97, 102.03, 123.61 },
    },
}

B.actions={
    {key='Q', kind='base', art='action_build_wall', name=B.base.name},
    {key='R', cell=3, command='REPAIR', art='action_repair', name='维修'},
    {key='D', cell=4, command='DEMOLISH', art='action_dismantle', name='拆除'},
}

-- Quoting disables the original buttons so a double tap cannot spend resources.
function B.actionKey(a,selected,busy,quote)
    if a.kind then
        if selected=='hero' and busy~='work' then return a.key end
    elseif selected=='base' and not busy then
        if not quote then return a.command end
    end
end

-- 正式目录只读。实例与预览共享本次运行的覆盖，重开不丢失。
B.rules={showRange=true,remote=true}
B.runtime=setmetatable({},{__index=function(runtime,kind)
    local base=B[kind]
    if type(base)~='table' or not base.cols then return end
    local view=setmetatable({},{__index=base})
    runtime[kind]=view
    return view
end})
function B.cost(kind)
    if B.rules.free or B.rules.unlimited then return 0 end
    return B[kind].cost
end

-- 奇数格中心为格心，偶数格中心在格线上。旋转 90° 时互换行列，偏移 (x,y) -> (-y,x)。
function B.pose(kind, x, y, yaw)
    local spec = assert(B.runtime[kind])
    local cols, rows = spec.cols, spec.rows
    local ox, oy = spec.anchor.x, spec.anchor.y
    if yaw == 90 then cols, rows = rows, cols; ox, oy = -oy, ox end
    local function snap(v, n)
        local shift = n % 2 == 1 and B.cell // 2 or 0
        return math.floor((v - shift) / B.cell + .5) * B.cell + shift
    end
    x, y = snap(x, cols), snap(y, rows)
    local w = {
        kind = kind, spec = spec,
        x = x, y = y,
        hx = cols * B.cell // 2, hy = rows * B.cell // 2,
        mx = x + ox, my = y + oy,
        yaw = yaw, cells = {},
    }
    for i = 1, cols do
        for j = 1, rows do
            w.cells[#w.cells + 1] = y3.point.create(
                x - w.hx + i * B.cell - B.cell // 2,
                y - w.hy + j * B.cell - B.cell // 2
            )
        end
    end
    return w
end

return B
