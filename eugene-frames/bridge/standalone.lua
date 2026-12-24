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
---@return string?, string?
function Bridge.ReadPlayerInfo(playerId)
    return GetPlayerIdentifierByType(playerId, 'license'), GetPlayerName(playerId)
end
