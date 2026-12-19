-- d8-doors client controller: lockpick raycast trigger and NUI bridge.

local activeToken = nil

local function localNotify(text, kind)
    local fn = rawget(_G, 'Notify')
    if type(fn) == 'function' then
        fn(text, { type = kind or 'info', seconds = 3 })
    end
end

local function closeUi()
    activeToken = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'closeLockpick' })
end

local function startLockpick()
    if activeToken then return end
    local aimFn = rawget(_G, 'GetAimTarget')
    if type(aimFn) ~= 'function' then
        localNotify('GetAimTarget is unavailable on this client.', 'error')
        return
    end

    local maxDist = (Config and Config.Lockpick and Config.Lockpick.MaxDistance) or 3.0
    local hit = aimFn(maxDist)
    if not hit or hit.kind ~= 'block' then
        localNotify('Look at a locked door to pick it.', 'info')
        return
    end

    local bp = hit.blockPos or hit.pos
    if not bp then return end
    TriggerServerEvent('d8-doors:startLockpick', bp.x, bp.y, bp.z)
end

RegisterNetEvent('d8-doors:openLockpick', function(data)
    if type(data) ~= 'table' or not data.token then return end
    activeToken = data.token
    SetNuiFocus(true, true)
    SendNUIMessage({
        type = 'openLockpick',
        token = data.token,
        pins = data.pins or 3,
        sweetWidth = data.sweetWidth or 0.16,
        speed = data.speed or 0.78,
        maxBreaks = data.maxBreaks or 2,
        owned = data.owned == true,
    })
end)

RegisterNetEvent('d8-doors:closeLockpick', function()
    closeUi()
end)

RegisterNUICallback('lockpickBreak', function(data, cb)
    if activeToken and data and data.token == activeToken then
        TriggerServerEvent('d8-doors:pickBreak', activeToken)
    end
    cb({ ok = true })
end)

RegisterNUICallback('lockpickComplete', function(data, cb)
    local token = activeToken
    closeUi()
    if token and data and data.token == token then
        TriggerServerEvent('d8-doors:pickComplete', token)
    end
    cb({ ok = true })
end)

RegisterNUICallback('lockpickCancel', function(data, cb)
    local token = activeToken
    closeUi()
    if token then
        TriggerServerEvent('d8-doors:pickCancel', token)
    end
    cb({ ok = true })
end)

-- A restart mid-minigame must not leave the cursor stuck on screen.
AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() and activeToken then
        activeToken = nil
        SetNuiFocus(false, false)
    end
end)

RegisterCommand('lockpick', function()
    startLockpick()
end, false)

RegisterCommand('+d8_lockpick', function()
    startLockpick()
end, false)

RegisterKeyMapping(
    '+d8_lockpick',
    'Lockpick targeted locked door',
    'keyboard',
    (Config and Config.Lockpick and Config.Lockpick.DefaultKey) or 'H'
)
