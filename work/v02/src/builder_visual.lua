-- V0.1 建筑者英雄新模型（134255026）接入模块
-- 严格依据 Mono/规范/美术-角色与模型.md 与 outputs/美术/V0.1/建筑者模型还原清单-01/还原清单.md：
-- 1. 绑定 idle1 / walk / attack_x（施工挥锤、活木手采、普攻复用 attack_x，源名非 attack）
-- 2. V0.1 保持引擎默认头顶血条（严禁调用 set_blood_bar_type('无')）
-- 3. 逻辑碰撞半径分离为躯干 42 cm（不用含锤包围盒 1.286 m）
-- 4. 载入或回读失败时记录 [BuilderVisual] 日志并安全回退，不阻塞对局
local M = {}

local MODEL_ID = 134255026
local TORSO_RADIUS = 42
local ANIM = { idle1 = 'idle1', walk = 'walk', attack = 'attack_x' }

local current, pose, enabled = nil, nil, true

local function trace(fmt, ...)
    if log and log.info then
        log.info('[BuilderVisual] ' .. string.format(fmt, ...))
    end
end

local function live(u)
    return u and u:is_exist() and u:is_alive()
end

function M.modelId()
    return MODEL_ID
end

function M.torsoRadius()
    return TORSO_RADIUS
end

function M.currentPose()
    return pose
end

function M.isEnabled()
    return enabled
end

function M.stop()
    if pose and current and current:is_exist() and current.stop_animation then
        pcall(current.stop_animation, current, ANIM[pose])
    end
    pose = nil
end

local function restore(u)
    u = u or current
    M.stop()
    if u and u:is_exist() and u.cancel_replace_model then
        pcall(u.cancel_replace_model, u, MODEL_ID)
    end
    current = nil
end

function M.attach(u)
    enabled = true
    pose = nil
    current = nil
    if not live(u) then return false end
    local ok, err = pcall(function()
        u:replace_model(MODEL_ID)
        local actual = tonumber(u:get_model())
        trace('ATTACH model=%d readback=%s', MODEL_ID, tostring(actual))
        if actual ~= MODEL_ID then
            error(('readback mismatch: expected %d got %s'):format(MODEL_ID, tostring(actual)))
        end
        -- 逻辑碰撞半径独立为躯干 42 cm，避免含锤包围盒卡墙
        if u.set_collision_radius then
            pcall(u.set_collision_radius, u, TORSO_RADIUS)
        end
        -- V0.1 制作人拍板：保留引擎默认头顶血条位置与样式，不隐藏不偏移
    end)
    if not ok then
        enabled = false
        restore(u)
        trace('FALLBACK model=%d error=%s', MODEL_ID, tostring(err))
        return false, err
    end
    current = u
    M.update(u, false, false)
    return true
end

function M.update(u, isWorking, isAttacking)
    if not enabled or not live(u) then
        M.stop()
        return
    end
    if current ~= u then
        M.attach(u)
        return
    end
    local nextPose
    if isWorking or isAttacking then
        nextPose = 'attack'
    elseif u.is_moving and u:is_moving() then
        nextPose = 'walk'
    else
        nextPose = 'idle1'
    end
    if nextPose ~= pose then
        M.stop()
        pose = nextPose
        if u.play_animation then
            pcall(u.play_animation, u, ANIM[pose], 1, 0, -1, true, false, .08)
        end
        trace('POSE state=%s clip=%s', pose, ANIM[pose])
    end
end

function M.reset()
    M.stop()
    current = nil
    enabled = true
end

return M
