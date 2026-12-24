if Bridge.framework ~= 'esx' then return end

local esx = exports.es_extended:getSharedObject()

Bridge.supportsMoney = true

---@param playerId integer
---@param amount integer
---@return boolean
local function addCashItem(playerId, amount)
    return exports.ox_inventory:AddItem(playerId, 'money', amount)
end

---@param playerId integer
---@return table?
function Bridge.GetPlayer(playerId)
    return esx.GetPlayerFromId(playerId)
end

---@param player table
---@return string?, string?
local function infoFrom(player)
    return player.identifier, player.getName()
end

---@param playerId integer
---@return string?, string?
function Bridge.ReadPlayerInfo(playerId)
    local player = esx.GetPlayerFromId(playerId)
    if not player then
        return nil, nil
    end
    return infoFrom(player)
end

---@param playerId integer
---@param player table
local function rememberLoaded(playerId, player)
    Bridge.ForgetPlayer(playerId)
    if type(player) ~= 'table' then
        return
    end

    local ran, identifier, name = pcall(infoFrom, player)
    if ran then
        Bridge.RememberPlayer(playerId, identifier, name)
    end
end

---@param playerId integer
local function forgetPlayer(playerId)
    Bridge.ForgetPlayer(playerId)
end

AddEventHandler('esx:playerLoaded', rememberLoaded)
AddEventHandler('esx:playerLogout', forgetPlayer)
AddEventHandler('esx:playerDropped', forgetPlayer)

---@param playerId integer
---@return boolean
function Bridge.IsAdminGroup(playerId)
    local player = esx.GetPlayerFromId(playerId)
    if not player then
        return false
    end

    local group = player.getGroup()
    for _, allowed in ipairs(Config.Admin.groups.esx or {}) do
        if group == allowed then
            return true
        end
    end
    return false
end

---@param playerId integer
---@param account 'cash'|'bank'
---@return integer
function Bridge.GetMoney(playerId, account)
    local player = esx.GetPlayerFromId(playerId)
    if not player then
        return 0
    end

    if account == 'cash' then
        return player.getMoney() or 0
    end

    local bank = player.getAccount('bank')
    return bank and bank.money or 0
end

---@param playerId integer
---@param account 'cash'|'bank'
---@param amount integer
---@param reason string
---@return boolean
function Bridge.RemoveMoney(playerId, account, amount, reason)
    local player = esx.GetPlayerFromId(playerId)
    if not player or amount <= 0 or Bridge.GetMoney(playerId, account) < amount then
        return false
    end

    if account == 'cash' then
        return (pcall(player.removeMoney, amount, reason))
    end

    return (pcall(player.removeAccountMoney, 'bank', amount, reason))
end

---@param playerId integer
---@param account 'cash'|'bank'
---@param amount integer
---@param reason string
---@return boolean
function Bridge.AddMoney(playerId, account, amount, reason)
    local player = esx.GetPlayerFromId(playerId)
    if not player or amount <= 0 then
        return false
    end

    if account == 'cash' and GetResourceState('ox_inventory') == 'started' then
        local ran, added = pcall(addCashItem, playerId, amount)
        return ran and added == true
    end

    if account == 'cash' then
        return (pcall(player.addMoney, amount, reason))
    end

    return (pcall(player.addAccountMoney, 'bank', amount, reason))
end

---@param item string
---@param onUse fun(playerId: integer, slot?: integer)
function Bridge.RegisterUsableItem(item, onUse)
    local function useItem(playerId)
        onUse(playerId, nil)
    end

    esx.RegisterUsableItem(item, useItem)
end
