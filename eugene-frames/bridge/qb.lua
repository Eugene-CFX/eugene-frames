if Bridge.framework ~= 'qb' and Bridge.framework ~= 'qbox' then return end

local isQbox = Bridge.framework == 'qbox'
local QBCore = not isQbox and exports['qb-core']:GetCoreObject() or nil

Bridge.supportsMoney = true

---@param playerId integer
---@param group string
---@return boolean
local function hasGroup(playerId, group)
    if isQbox then
        return IsPlayerAceAllowed(playerId, 'group.' .. group)
    end
    return QBCore.Functions.HasPermission(playerId, group) == true
end

---@param playerId integer
---@return table?
function Bridge.GetPlayer(playerId)
    if isQbox then
        return exports.qbx_core:GetPlayer(playerId)
    end
    return QBCore.Functions.GetPlayer(playerId)
end

---@param playerId integer
---@return string?
function Bridge.GetIdentifier(playerId)
    local player = Bridge.GetPlayer(playerId)
    return player and player.PlayerData.citizenid or nil
end

---@param playerId integer
---@return string
function Bridge.GetCharName(playerId)
    local player = Bridge.GetPlayer(playerId)
    local charinfo = player and player.PlayerData.charinfo
    if not charinfo then
        return 'Unknown'
    end
    return ('%s %s'):format(charinfo.firstname or 'Unknown', charinfo.lastname or '')
end

---@param playerId integer
---@return boolean
function Bridge.IsAdminGroup(playerId)
    local groups = isQbox and (Config.Admin.groups.qbox or Config.Admin.groups.qb) or Config.Admin.groups.qb

    for _, group in ipairs(groups or {}) do
        if hasGroup(playerId, group) then
            return true
        end
    end
    return false
end

---@param playerId integer
---@param account 'cash'|'bank'
---@return integer
function Bridge.GetMoney(playerId, account)
    local player = Bridge.GetPlayer(playerId)
    local money = player and player.PlayerData.money
    return money and money[account] or 0
end

---@param playerId integer
---@param account 'cash'|'bank'
---@param amount integer
---@param reason string
---@return boolean
function Bridge.RemoveMoney(playerId, account, amount, reason)
    local player = Bridge.GetPlayer(playerId)
    if not player or amount <= 0 or Bridge.GetMoney(playerId, account) < amount then
        return false
    end

    local ran, removed = pcall(player.Functions.RemoveMoney, account, amount, reason)
    return ran and removed == true
end

---@param playerId integer
---@param account 'cash'|'bank'
---@param amount integer
---@param reason string
---@return boolean
function Bridge.AddMoney(playerId, account, amount, reason)
    local player = Bridge.GetPlayer(playerId)
    if not player or amount <= 0 then
        return false
    end

    local ran, added = pcall(player.Functions.AddMoney, account, amount, reason)
    return ran and added == true
end

---@param item string
---@param onUse fun(playerId: integer, slot?: integer)
function Bridge.RegisterUsableItem(item, onUse)
    local function useItem(playerId, used)
        onUse(playerId, used and used.slot or nil)
    end

    if isQbox then
        exports.qbx_core:CreateUseableItem(item, useItem)
        return
    end

    QBCore.Functions.CreateUseableItem(item, useItem)
end
