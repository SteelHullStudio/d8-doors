-- d8-doors server controller: auto-closing doors, owner awareness,
-- and server-validated lockpicking sessions with dispatch event hook.

local warnedMissingApi = false
local playerAutoClose = {}   -- source -> boolean
local pendingCloses = {}     -- coordKey -> { x, y, z, closeAtMs }
local pendingRelocks = {}    -- coordKey -> { x, y, z, relockAtMs }
local activeSessions = {}    -- source -> { token, x, y, z, owner, pins, breaks, maxBreaks, startedAt }
local playerCooldowns = {}   -- source -> readyAtMs
local tokenSeq = 0

local function coordKey(x, y, z)
    return string.format('%d:%d:%d', math.floor(x), math.floor(y), math.floor(z))
end

local function hasDoorNatives()
    local ok = type(rawget(_G, 'IsDoorBlock')) == 'function'
        and type(rawget(_G, 'IsDoorOpen')) == 'function'
        and type(rawget(_G, 'SetDoorOpen')) == 'function'
        and type(rawget(_G, 'IsDoorLocked')) == 'function'
        and type(rawget(_G, 'SetDoorLocked')) == 'function'
    if not ok and not warnedMissingApi then
        warnedMissingApi = true
        print('[d8-doors] Warning: Door natives (IsDoorBlock/SetDoorOpen/IsDoorLocked/SetDoorLocked) not found. Requires Day8Core 0.7.156+.')
    end
    return ok
end

-- The owner's Steam id (as GetPlayerSteamId gives it), or nil. GetBlockOwner answers { steamId, isLandClaim,
-- isDoorLock }: the door's owner, its lock's owner, or the owner of the land claim it stands in.
local function safeGetBlockOwner(x, y, z)
    local fn = rawget(_G, 'GetBlockOwner')
    if type(fn) ~= 'function' then return nil end
    local ok, owner = pcall(fn, x, y, z)
    if not ok then return nil end
    if type(owner) == 'table' then owner = owner.steamId end
    if type(owner) == 'string' and owner ~= '' then return owner end
    return nil
end

local function notifyPlayer(source, text, kind)
    local fn = rawget(_G, 'Notify')
    if type(fn) == 'function' then
        fn(source, text, { type = kind or 'info', seconds = 4 })
    else
        SendChatMessage(source, '[d8-doors] ' .. text)
    end
end

-- GetPlayer always has a position (all zero before spawning); servers have no GetEntityCoords to ask instead.
local function getPlayerPos(source)
    local p = GetPlayer(source)
    if p and p.position then return p.position end
    return nil
end

local function dist3(a, b)
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    local dz = (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function isAutoCloseEnabledFor(source)
    if Config and Config.AutoCloseEnabled == false then return false end
    local pref = playerAutoClose[source]
    if pref ~= nil then return pref end
    local getData = rawget(_G, 'GetPlayerData')
    if type(getData) == 'function' and source then
        local ok, saved = pcall(getData, source, 'd8_doors_autoclose')
        if ok and type(saved) == 'boolean' then
            playerAutoClose[source] = saved
            return saved
        end
    end
    if Config and Config.AutoCloseDefault == false then return false end
    return true
end

local function setAutoCloseFor(source, enabled)
    playerAutoClose[source] = enabled and true or false
    local setData = rawget(_G, 'SetPlayerData')
    if type(setData) == 'function' and source then
        pcall(setData, source, 'd8_doors_autoclose', playerAutoClose[source])
    end
end

local function isExcludedBlockName(name)
    if type(name) ~= 'string' or name == '' then return false end
    local lower = name:lower()
    local list = (Config and Config.ExcludeDoorKeywords) or {}
    for _, kw in ipairs(list) do
        if type(kw) == 'string' and kw ~= '' and lower:find(kw:lower(), 1, true) then
            return true
        end
    end
    return false
end

-- =============================================================================
-- Auto-Close Door Handler
-- =============================================================================
AddEventHandler('doorToggled', function(src, x, y, z, open, blockName)
    if not hasDoorNatives() then return end
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return end

    local key = coordKey(x, y, z)
    if not open then
        pendingCloses[key] = nil
        -- If this door had a one-time unlock pending relock, relock immediately on close.
        if pendingRelocks[key] then
            local setLocked = rawget(_G, 'SetDoorLocked')
            pcall(setLocked, x, y, z, true)
            pendingRelocks[key] = nil
        end
        return
    end

    if src and not isAutoCloseEnabledFor(src) then return end
    -- Day8Core's doorToggled gives no block name: read it, so the keywords keep drawbridges, garage and vault doors
    -- from closing by themselves
    if blockName == nil then
        local getBlock = rawget(_G, 'GetBlock')
        if type(getBlock) == 'function' then
            local okB, b = pcall(getBlock, math.floor(x), math.floor(y), math.floor(z))
            if okB and type(b) == 'table' then blockName = b.name end
        end
    end
    if isExcludedBlockName(blockName) then return end

    if not Config or Config.IgnoreLockedDoors ~= false then
        local isLocked = rawget(_G, 'IsDoorLocked')
        local ok, locked = pcall(isLocked, x, y, z)
        if ok and locked then return end
    end

    local delaySec = math.max(1, tonumber(Config and Config.AutoCloseSeconds) or 5)
    pendingCloses[key] = {
        x = math.floor(x),
        y = math.floor(y),
        z = math.floor(z),
        closeAtMs = GetGameTimer() + math.floor(delaySec * 1000),
    }
end)

-- Tick loop for pending auto-closes and one-time relocks.
CreateThread(function()
    while true do
        Wait(500)
        if hasDoorNatives() then
            local now = GetGameTimer()
            local isDoor = rawget(_G, 'IsDoorBlock')
            local isOpen = rawget(_G, 'IsDoorOpen')
            local isLocked = rawget(_G, 'IsDoorLocked')
            local setOpen = rawget(_G, 'SetDoorOpen')
            local setLocked = rawget(_G, 'SetDoorLocked')

            for key, entry in pairs(pendingCloses) do
                if now >= entry.closeAtMs then
                    pendingCloses[key] = nil
                    local okD, door = pcall(isDoor, entry.x, entry.y, entry.z)
                    local okO, opened = pcall(isOpen, entry.x, entry.y, entry.z)
                    local okL, locked = pcall(isLocked, entry.x, entry.y, entry.z)
                    if okD and door and okO and opened then
                        if not (Config and Config.IgnoreLockedDoors ~= false and okL and locked) then
                            pcall(setOpen, entry.x, entry.y, entry.z, false)
                        end
                    end
                end
            end

            for key, entry in pairs(pendingRelocks) do
                if now >= entry.relockAtMs then
                    pendingRelocks[key] = nil
                    local okD, door = pcall(isDoor, entry.x, entry.y, entry.z)
                    if okD and door then
                        pcall(setOpen, entry.x, entry.y, entry.z, false)
                        pcall(setLocked, entry.x, entry.y, entry.z, true)
                    end
                end
            end
        end
    end
end)

-- /autoclose command to toggle per-player auto-close
RegisterCommand('autoclose', function(source)
    if not source or source == 0 then return end
    local nextState = not isAutoCloseEnabledFor(source)
    setAutoCloseFor(source, nextState)
    notifyPlayer(source, nextState and 'Auto-close doors enabled.' or 'Auto-close doors disabled.', nextState and 'success' or 'info')
end)

-- =============================================================================
-- Skill-based Lockpicking
-- =============================================================================
RegisterNetEvent('d8-doors:startLockpick', {
    rate = 2,
    burst = 4,
    maxBytes = 256,
    args = { 'number', 'number', 'number' },
}, function(x, y, z)
    local source = source
    local lp = (Config and Config.Lockpick) or {}
    if lp.Enabled == false then
        notifyPlayer(source, 'Lockpicking is disabled on this server.', 'error')
        return
    end
    if not hasDoorNatives() then
        notifyPlayer(source, 'Door lockpicking requires Day8Core 0.7.156+.', 'error')
        return
    end
    if activeSessions[source] then
        notifyPlayer(source, 'You are already picking a lock.', 'info')
        return
    end

    local now = GetGameTimer()
    local readyAt = playerCooldowns[source] or 0
    if now < readyAt then
        local rem = math.ceil((readyAt - now) / 1000)
        notifyPlayer(source, ('Lockpick cooldown: %ds remaining.'):format(rem), 'info')
        return
    end

    local bx, by, bz = math.floor(x), math.floor(y), math.floor(z)
    local ppos = getPlayerPos(source)
    local maxDist = lp.MaxServerDistance or 4.2
    if ppos and dist3(ppos, { x = bx + 0.5, y = by + 0.5, z = bz + 0.5 }) > maxDist then
        notifyPlayer(source, 'Move closer to the door.', 'error')
        return
    end

    local isDoor = rawget(_G, 'IsDoorBlock')
    local isLocked = rawget(_G, 'IsDoorLocked')
    local okD, door = pcall(isDoor, bx, by, bz)
    if not okD or not door then
        notifyPlayer(source, 'Target block is not a door.', 'error')
        return
    end

    local okL, locked = pcall(isLocked, bx, by, bz)
    if not okL or not locked then
        notifyPlayer(source, 'This door is already unlocked.', 'info')
        return
    end

    local owner = safeGetBlockOwner(bx, by, bz)
    local steamId = GetPlayerSteamId(source)
    if owner and owner ~= '' then
        if steamId and owner == steamId then
            notifyPlayer(source, 'You own this door.', 'info')
            return
        end
        if lp.AllowPickOwnedDoors == false then
            notifyPlayer(source, 'Player-owned doors cannot be lockpicked.', 'error')
            return
        end
    end

    tokenSeq = tokenSeq + 1
    local token = tostring(source) .. ':' .. tostring(tokenSeq) .. ':' .. tostring(now)
    local pins = math.max(2, math.min(5, tonumber(lp.Pins) or 3))
    local maxBreaks = math.max(1, tonumber(lp.MaxBreaks) or 2)

    activeSessions[source] = {
        token = token,
        x = bx,
        y = by,
        z = bz,
        owner = owner,
        pins = pins,
        breaks = 0,
        maxBreaks = maxBreaks,
        startedAt = now,
    }

    TriggerClientEvent('d8-doors:openLockpick', source, {
        token = token,
        pins = pins,
        sweetWidth = lp.SweetSpotWidth or 0.16,
        speed = lp.NeedleSpeed or 0.78,
        maxBreaks = maxBreaks,
        itemName = lp.ItemName or 'resourceLockPick',
        owned = (owner ~= nil and owner ~= ''),
    })
end)

RegisterNetEvent('d8-doors:pickBreak', {
    rate = 4,
    burst = 6,
    maxBytes = 128,
    args = { 'string' },
}, function(token)
    local source = source
    local sess = activeSessions[source]
    if not sess or sess.token ~= token then return end

    local lp = (Config and Config.Lockpick) or {}
    local itemName = lp.ItemName or 'resourceLockPick'
    sess.breaks = sess.breaks + 1

    TakeItem(source, itemName, 1, function(ok)
        if not ok then
            activeSessions[source] = nil
            playerCooldowns[source] = GetGameTimer() + ((lp.CooldownSeconds or 12) * 1000)
            TriggerClientEvent('d8-doors:closeLockpick', source, { reason = 'no_item' })
            notifyPlayer(source, 'You ran out of lockpicks.', 'error')
            return
        end

        if sess.breaks >= sess.maxBreaks then
            activeSessions[source] = nil
            playerCooldowns[source] = GetGameTimer() + ((lp.CooldownSeconds or 12) * 1000)
            TriggerClientEvent('d8-doors:closeLockpick', source, { reason = 'broken' })
            notifyPlayer(source, 'Your lockpick snapped.', 'error')
        end
    end)
end)

RegisterNetEvent('d8-doors:pickComplete', {
    rate = 2,
    burst = 3,
    maxBytes = 128,
    args = { 'string' },
}, function(token)
    local source = source
    local sess = activeSessions[source]
    if not sess or sess.token ~= token then return end
    activeSessions[source] = nil

    local lp = (Config and Config.Lockpick) or {}
    playerCooldowns[source] = GetGameTimer() + ((lp.CooldownSeconds or 12) * 1000)

    local function finishUnlock()
        if not hasDoorNatives() then return end
        local setLocked = rawget(_G, 'SetDoorLocked')
        local setOpen = rawget(_G, 'SetDoorOpen')
        pcall(setLocked, sess.x, sess.y, sess.z, false)
        pcall(setOpen, sess.x, sess.y, sess.z, true)

        if lp.OneTimeUnlock ~= false then
            local key = coordKey(sess.x, sess.y, sess.z)
            local relockSec = math.max(5, tonumber(lp.RelockSeconds) or 20)
            pendingRelocks[key] = {
                x = sess.x,
                y = sess.y,
                z = sess.z,
                relockAtMs = GetGameTimer() + math.floor(relockSec * 1000),
            }
        end

        notifyPlayer(source, 'Lock picked successfully.', 'success')

        -- Dispatch hook for orp-police or other alert listeners.
        TriggerEvent('d8-doors:lockpicked', {
            source = source,
            playerName = GetPlayerName(source) or 'Unknown',
            pos = { x = sess.x, y = sess.y, z = sess.z },
            owner = sess.owner,
            oneTimeUnlock = lp.OneTimeUnlock ~= false,
        })
    end

    if lp.ConsumeOnSuccess then
        TakeItem(source, lp.ItemName or 'resourceLockPick', 1, function(ok)
            if ok then
                finishUnlock()
            else
                notifyPlayer(source, 'No lockpick available to finish.', 'error')
            end
        end)
    else
        finishUnlock()
    end
end)

RegisterNetEvent('d8-doors:pickCancel', {
    rate = 4,
    burst = 6,
    maxBytes = 128,
    args = { 'string' },
}, function(token)
    local source = source
    local sess = activeSessions[source]
    if sess and sess.token == token then
        activeSessions[source] = nil
    end
end)

AddEventHandler('playerDropped', function(player)
    local src = type(player) == 'table' and player.source or player
    if src then
        activeSessions[src] = nil
        playerAutoClose[src] = nil
        playerCooldowns[src] = nil
    end
end)

-- Relock timers only live in memory: a picked door would stay unlocked forever if
-- this resource stops before its relock fires, so relock them all right now.
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() or not hasDoorNatives() then return end
    local isDoor = rawget(_G, 'IsDoorBlock')
    local setOpen = rawget(_G, 'SetDoorOpen')
    local setLocked = rawget(_G, 'SetDoorLocked')
    for key, entry in pairs(pendingRelocks) do
        pendingRelocks[key] = nil
        local okD, door = pcall(isDoor, entry.x, entry.y, entry.z)
        if okD and door then
            pcall(setOpen, entry.x, entry.y, entry.z, false)
            pcall(setLocked, entry.x, entry.y, entry.z, true)
        end
    end
end)

-- Public server exports
exports('SetAutoCloseEnabled', function(source, enabled)
    setAutoCloseFor(source, enabled)
end)

exports('IsAutoCloseEnabled', function(source)
    return isAutoCloseEnabledFor(source)
end)

exports('CancelAutoClose', function(x, y, z)
    pendingCloses[coordKey(x, y, z)] = nil
end)
