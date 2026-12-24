---@return string?
local function detectFramework()
    if Config.Framework ~= 'auto' then
        return Config.Framework
    end
    if GetResourceState('es_extended') == 'started' then
        return 'esx'
    end
    if GetResourceState('qbx_core') == 'started' then
        return 'qbox'
    end
    if GetResourceState('qb-core') == 'started' then
        return 'qb'
    end
    return nil
end

Bridge = {
    framework = detectFramework(),
}

if not Bridge.framework then
    lib.print.error('no framework found (es_extended, qb-core, qbx_core). Set Config.Framework, or "standalone" to run without one')
end

---@param _ integer
---@return table?
function Bridge.GetPlayer(_)
    return nil
end

---@class PlayerInfo
---@field identifier string
---@field name string

local playerInfo = {}

---@param _ integer
---@return string?, string?
function Bridge.ReadPlayerInfo(_)
    return nil, nil
end

---@param playerId integer
---@param identifier? string
---@param name? string
function Bridge.RememberPlayer(playerId, identifier, name)
    if not identifier or not GetPlayerName(playerId) then
        return
    end
    playerInfo[playerId] = { identifier = identifier, name = name or 'Unknown' }
end

---@param playerId integer
function Bridge.ForgetPlayer(playerId)
    playerInfo[playerId] = nil
end

---@param playerId integer
---@return PlayerInfo?
local function lookupPlayer(playerId)
    local info = playerInfo[playerId]
    if info then
        return info
    end

    local ran, identifier, name = pcall(Bridge.ReadPlayerInfo, playerId)
    if not ran then
        lib.print.error(('player lookup failed for %s: %s'):format(tostring(playerId), tostring(identifier)))
        return nil
    end

    Bridge.RememberPlayer(playerId, identifier, name)
    return playerInfo[playerId]
end

---@param playerId integer
---@return string?
function Bridge.GetIdentifier(playerId)
    local info = lookupPlayer(playerId)
    return info and info.identifier
end

---@param playerId integer
---@return string
function Bridge.GetCharName(playerId)
    local info = lookupPlayer(playerId)
    return info and info.name or 'Unknown'
end

---@param playerId integer
---@return boolean
function Bridge.IsLoaded(playerId)
    return lookupPlayer(playerId) ~= nil
end

local function forgetDropped()
    Bridge.ForgetPlayer(source)
end

AddEventHandler('playerDropped', forgetDropped)

---@param _ integer
---@return boolean
function Bridge.IsAdminGroup(_)
    return false
end

---@param _ integer
---@param _ 'cash'|'bank'
---@return integer
function Bridge.GetMoney(_, _)
    return 0
end

---@param _ integer
---@param _ 'cash'|'bank'
---@param _ integer
---@param _ string
---@return boolean
function Bridge.RemoveMoney(_, _, _, _)
    return false
end

---@param _ integer
---@param _ 'cash'|'bank'
---@param _ integer
---@param _ string
---@return boolean
function Bridge.AddMoney(_, _, _, _)
    return false
end

---@param _ string
---@param _ fun(playerId: integer, slot?: integer)
function Bridge.RegisterUsableItem(_, _) end

---@param playerId integer
---@return boolean
function IsFrameAdmin(playerId)
    return IsPlayerAceAllowed(playerId, Config.Admin.ace) or Bridge.IsAdminGroup(playerId)
end
