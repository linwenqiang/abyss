-- V0.1 精简 F7 验收清单：仅保留需制作人人工判断的 5 条 L4 手感/观感项。
-- 默认「待测」（'0'），不预选，允许撤回与重置。存储文件名独立为 abyss_checklist_v03_，不与 03.3.2 冲突。
local M = {}
local items = {
    { 'gather_wall', '采木与建墙手感', '右键手采→Q 选墙→T 转向→左键预扣连放顺手' },
    { 'hud_clarity', '融合版 A 界面与调试台观感', '4200 视距下清晰零遮挡，字号与对比度舒适' },
    { 'builder_look', '建筑者新模型剪影与动作', '黄帽蓝巾辨识度、挥锤/移动滑步可接受' },
    { 'wave_pacing', '三波节奏与藤木墙绕路', '12s 准备/10s 休整/1-2-3 只节奏紧凑合理' },
    { 'overall_fun', '整体好玩度与流畅度', '操作响应跟手、无明显卡顿或误触' },
}
local marks, evidence, diagnose = {}, {}, nil
M.items, M.marks, M.status = items, marks, '本机保存'
local function now() return y3.game.current_game_run_time() end

local function path(slot)
    local root = type(script_path) == 'string' and script_path:match('^(.-)%?')
    assert(root and root ~= '', 'script_path')
    return root:gsub('[/\\]+$', '') .. '/abyss_checklist_v03_' .. slot .. '.txt'
end
local function read(slot)
    local f, err, code = io.open(path(slot), 'rb')
    if not f and code == 2 then return end
    assert(f, err)
    local data, msg = f:read(5201)
    assert(f:close())
    assert(not msg, msg)
    return data or ''
end
local function parse(raw, slot)
    if not raw or #raw > 5200 then return end
    local seq, flags, p = raw:match('^ABYSSV01 ([1-9]%d*) ([012]+)\n()')
    if not seq or #seq > 9 or #flags ~= #items then return end
    local record = { slot = slot, seq = tonumber(seq), flags = flags, details = {} }
    for i, item in ipairs(items) do
        local line, after = raw:match('^' .. i .. ' ' .. item[1] .. ' ([^\n]+)\n()', p)
        if not line or #line > 800 or not line:match('^[ -~]+$') or not line:find('%S') then return end
        if flags:sub(i, i) == '2' then
            if line:match('^ *%- *$') then return end
        elseif line ~= '-' then return end
        record.details[i], p = line, after
    end
    if raw:sub(p) == 'END ' .. seq .. '\n' then return record end
end
local function latest()
    local a, b = read(1), read(2)
    local e, f = parse(a, 1), parse(b, 2)
    if e and f and e.seq == f.seq and a ~= b then error('conflicting feedback records') end
    local damaged = (a and not e) or (b and not f)
    if f and (not e or f.seq > e.seq) then return f, damaged end
    return e, damaged
end
local loadedSeq
local function save()
    local old = latest()
    local n = old and old.seq or 0
    assert(loadedSeq == n and n < 999999999, 'reload checklist')
    local seq = n + 1
    local slot = old and 3 - old.slot or 1
    local parts = { 'ABYSSV01 ' .. seq .. ' ' .. table.concat(marks) }
    for i, item in ipairs(items) do parts[#parts + 1] = i .. ' ' .. item[1] .. ' ' .. evidence[i] end
    local data = table.concat(parts, '\n') .. '\nEND ' .. seq .. '\n'
    assert(parse(data, slot))
    local f = assert(io.open(path(slot), 'wb'))
    local ok, err = f:write(data)
    assert(f:close())
    assert(ok, err)
    assert(read(slot) == data)
    loadedSeq = seq
end
function M.change(i, value)
    if i then
        marks[i] = marks[i] == value and '0' or value
        evidence[i] = '-'
        if marks[i] == '2' then
            local ok, d = pcall(diagnose, i)
            evidence[i] = ok and type(d) == 'string' and #d <= 800 and d:match('^[ -~]+$') and d
                or ('t=%.2f capture=unavailable'):format(now())
        end
    else
        for j = 1, #items do marks[j], evidence[j] = '0', '-' end
    end
    local stored, err = pcall(save)
    if log and log.info then
        log.info(('[AbyssV01] FEEDBACK row=%s marks=%s saved=%s error=%s'):format(
            tostring(i or 'reset'), table.concat(marks), tostring(stored), tostring(err or '-'):sub(1, 160)))
    end
    M.status = stored and '已保存' or '仅本局生效'
    return stored
end

function M.init(owner, getContext)
    diagnose = getContext
    local ok, record, damaged = pcall(latest)
    if not ok then record = nil end
    loadedSeq = ok and (record and record.seq or 0) or nil
    for i = 1, #items do
        marks[i] = record and record.flags:sub(i, i) or '0'
        evidence[i] = record and record.details[i] or '-'
    end
    M.status = (not ok and '读取失败 · 仅本局有效'
        or damaged and (record and '已恢复有效记录' or '记录损坏 · 已忽略')
        or record and '已读取 · 重开保留' or '本机保存 · 重开保留')
end

return M
