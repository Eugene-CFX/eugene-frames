Inventory = {}

local qbInventories = { 'qb-inventory', 'ps-inventory', 'lj-inventory', 'qs-inventory' }

---@param name string
---@return boolean
local function isStarted(name)
    return GetResourceState(name) == 'started'
end

---@return string?
local function startedQbInventory()
    for index = 1, #qbInventories do
        if isStarted(qbInventories[index]) then
            return qbInventories[index]
        end
    end
    return nil
end

---@return 'ox'|'qb'|'esx'|'none'|nil
local function detectKind()
    local configured = Config.Inventory

    if Bridge.framework == 'standalone' then
        return 'none'
    end

    if configured == 'none' then
        return 'none'
    end
    if configured == 'ox_inventory' then
        return 'ox'
    end
    if configured == 'qb-inventory' then
        return 'qb'
    end
    if configured == 'esx' then
        return 'esx'
    end

    if isStarted('ox_inventory') then
        return 'ox'
    end
    if Bridge.framework == 'esx' then
        return 'esx'
    end
    if Bridge.framework == 'qb' or Bridge.framework == 'qbox' then
        return 'qb'
    end
    return nil
end

Inventory.kind = detectKind()

---@return boolean
function Inventory.RequiresItem()
    return Inventory.kind ~= nil and Inventory.kind ~= 'none'
end

---@return boolean
function Inventory.SupportsMetadata()
    return Inventory.kind == 'ox' or Inventory.kind == 'qb'
end

local adapters = {}

adapters.ox = {
    getSlot = function(playerId, slot)
        local item = exports.ox_inventory:GetSlot(playerId, slot)
        return item and { name = item.name, metadata = item.metadata } or nil
    end,
    removeItem = function(playerId, item, slot)
        return exports.ox_inventory:RemoveItem(playerId, item, 1, nil, slot)
    end,
    addItem = function(playerId, item, count, metadata)
        return exports.ox_inventory:AddItem(playerId, item, count, metadata)
    end,
    canCarryAll = function(playerId, lines)
        local count, weight = 0, 0
        local lightest, lightestWeight = nil, math.huge

        for index = 1, #lines do
            local line = lines[index]
            local definition = exports.ox_inventory:Items(line.item)
            if type(definition) ~= 'table' then
                return false
            end

            local itemWeight = tonumber(definition.weight) or 0
            count = count + line.qty
            weight = weight + itemWeight * line.qty

            if itemWeight < lightestWeight then
                lightest, lightestWeight = line.item, itemWeight
            end
        end

        if count == 0 then
            return true
        end

        return exports.ox_inventory:CanCarryWeight(playerId, weight) and exports.ox_inventory:CanCarryItem(playerId, lightest, count)
    end,
}

adapters.qb = {
    getSlot = function(playerId, slot)
        local player = Bridge.GetPlayer(playerId)
        local item = player and slot and player.Functions.GetItemBySlot(slot)
        return item and { name = item.name, metadata = item.info } or nil
    end,
    removeItem = function(playerId, item, slot)
        local player = Bridge.GetPlayer(playerId)
        return player and player.Functions.RemoveItem(item, 1, slot)
    end,
    addItem = function(playerId, item, count, metadata)
        local player = Bridge.GetPlayer(playerId)
        return player and player.Functions.AddItem(item, count, nil, metadata)
    end,
    canCarryAll = function(playerId, lines)
        local resource = startedQbInventory()
        if not resource then
            return true
        end

        for index = 1, #lines do
            if not exports[resource]:CanAddItem(playerId, lines[index].item, lines[index].qty) then
                return false
            end
        end
        return true
    end,
}

adapters.esx = {
    getSlot = function(playerId, _, expectedItem)
        local player = Bridge.GetPlayer(playerId)
        local item = player and player.getInventoryItem(expectedItem)
        if not item or (item.count or 0) < 1 then
            return nil
        end
        return { name = expectedItem }
    end,
    removeItem = function(playerId, item)
        local player = Bridge.GetPlayer(playerId)
        local held = player and player.getInventoryItem(item)
        if not held or (held.count or 0) < 1 then
            return false
        end
        player.removeInventoryItem(item, 1)
        return true
    end,
    addItem = function(playerId, item, count)
        local player = Bridge.GetPlayer(playerId)
        if not player or (player.canCarryItem and not player.canCarryItem(item, count)) then
            return false
        end
        player.addInventoryItem(item, count)
        return true
    end,
    canCarryAll = function(playerId, lines)
        local player = Bridge.GetPlayer(playerId)
        if not player or not player.canCarryItem then
            return player ~= nil
        end

        for index = 1, #lines do
            if not player.canCarryItem(lines[index].item, lines[index].qty) then
                return false
            end
        end
        return true
    end,
}

local adapter = adapters[Inventory.kind]

---@param method string
---@param ... any
---@return any
local function call(method, ...)
    if not adapter then
        return nil
    end

    local ran, result = pcall(adapter[method], ...)
    if not ran then
        lib.print.error(('inventory %s failed: %s'):format(method, tostring(result)))
        return nil
    end
    return result
end

---@param playerId integer
---@param slot? integer
---@param expectedItem string
---@return { name: string, metadata?: table }?
function Inventory.GetSlotItem(playerId, slot, expectedItem)
    return call('getSlot', playerId, slot, expectedItem)
end

---@param playerId integer
---@param item string
---@param slot? integer
---@return boolean
function Inventory.RemoveItem(playerId, item, slot)
    return call('removeItem', playerId, item, slot) and true or false
end

---@param playerId integer
---@param item string
---@param count integer
---@param metadata? table
---@return boolean
function Inventory.AddItem(playerId, item, count, metadata)
    return call('addItem', playerId, item, count, metadata) and true or false
end

---@param playerId integer
---@param lines { item: string, qty: integer }[]
---@return boolean
function Inventory.CanCarryAll(playerId, lines)
    return call('canCarryAll', playerId, lines) and true or false
end

---@param item string
---@param onUse fun(playerId: integer, slot?: integer)
function Inventory.RegisterUsable(item, onUse)
    if Inventory.kind == 'qb' or Inventory.kind == 'esx' then
        Bridge.RegisterUsableItem(item, onUse)
    end
end

if not Inventory.kind then
    lib.print.error('no inventory found (ox_inventory, qb-inventory, ESX). Set Config.Inventory')
elseif Inventory.kind == 'none' then
    lib.print.info('inventory: itemless, frames are placed with /placecanvas or the StartPlacement export')
else
    lib.print.info(('inventory: %s'):format(Inventory.kind))
end

if Inventory.kind and not Inventory.SupportsMetadata() and not Config.WipeOnPickup then
    Config.WipeOnPickup = true
    lib.print.warn('this inventory cannot keep item metadata, so picking a frame up drops its photo (WipeOnPickup forced on)')
end
