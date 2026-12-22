if Bridge.framework ~= 'standalone' then return end

---@param playerId integer
---@return table?
function Bridge.GetPlayer(playerId)
    if not playerId or playerId <= 0 or not GetPlayerName(playerId) then
        return nil
    end
    return { source = playerId }
end

---@param playerId integer
---@return string?
function Bridge.GetIdentifier(playerId)
    return GetPlayerIdentifierByType(playerId, 'license')
end

---@param playerId integer
---@return string
function Bridge.GetCharName(playerId)
    return GetPlayerName(playerId) or 'Unknown'
end
