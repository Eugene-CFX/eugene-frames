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

---@param _ integer
---@return string?
function Bridge.GetIdentifier(_)
    return nil
end

---@param _ integer
---@return string
function Bridge.GetCharName(_)
    return 'Unknown'
end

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
