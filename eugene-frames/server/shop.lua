Shop = {}

local shopReach = 8.0
local accounts = { cash = 'cash', card = 'bank' }
local busy = {}
local lastPurchase = {}

---@return boolean
function Shop.IsOpen()
    return Config.Shop.enabled and Bridge.supportsMoney == true and Inventory.RequiresItem() and #Config.Shop.locations > 0
end

---@param playerId integer
---@return string
local function buyerKey(playerId)
    return Bridge.GetIdentifier(playerId) or ('src:%d'):format(playerId)
end

---@param key string
---@return integer
local function cooldownLeft(key)
    local at = lastPurchase[key]
    if not at then
        return 0
    end

    local remaining = at + Config.Shop.cooldown * 1000 - GetGameTimer()
    if remaining <= 0 then
        lastPurchase[key] = nil
        return 0
    end
    return math.ceil(remaining / 1000)
end

---@param playerId integer
---@param shopIndex integer
---@return table?, ApiFailure?
local function reachShop(playerId, shopIndex)
    local location = Config.Shop.locations[shopIndex]
    if not location then
        return nil, Api.Fail('error.validation')
    end

    local failure = Frames.CheckPlayerState(playerId)
    if failure then
        return nil, failure
    end

    local distance = #(GetEntityCoords(GetPlayerPed(playerId)) - vector3(location.coords.x, location.coords.y, location.coords.z))
    if distance > shopReach then
        if distance > 40.0 then
            LogExploit(playerId, 'shop', ('used shop %d from %.1fm away'):format(shopIndex, distance))
        end
        return nil, Api.Fail('error.too_far')
    end

    return location
end

---@param playerId integer
---@return table
local function balanceOf(playerId)
    return {
        cash = math.floor(Bridge.GetMoney(playerId, 'cash') or 0),
        card = math.floor(Bridge.GetMoney(playerId, 'bank') or 0),
    }
end

---@return table[]
local function stock()
    local items = {}
    for _, key in ipairs(Catalog.keys) do
        local price = Config.Shop.prices[key]
        if price then
            items[#items + 1] = { key = key, price = price }
        end
    end
    return items
end

---@param cart any
---@return table[]?, integer, integer, string?
local function readCart(cart)
    if type(cart) ~= 'table' or #cart < 1 or #cart > #Catalog.keys then
        return nil, 0, 0, 'cart has a bad shape'
    end

    local lines, seen = {}, {}
    local quantity, total = 0, 0

    for index = 1, #cart do
        local line = cart[index]
        local key = type(line) == 'table' and line.key
        local qty = type(line) == 'table' and line.qty
        local price = type(key) == 'string' and Config.Shop.prices[key]

        if not price then
            return nil, 0, 0, ('%s is not for sale'):format(tostring(key))
        end
        if seen[key] then
            return nil, 0, 0, ('%s listed twice'):format(key)
        end
        if math.type(qty) ~= 'integer' or qty < 1 or qty > Config.Shop.maxItems then
            return nil, 0, 0, ('bad quantity %s for %s'):format(tostring(qty), key)
        end

        seen[key] = true
        quantity = quantity + qty
        total = total + price * qty
        lines[#lines + 1] = { key = key, item = Catalog.kinds[key].item, qty = qty, price = price }
    end

    if quantity > Config.Shop.maxItems then
        return nil, 0, 0, ('%d frames in one purchase, max %d'):format(quantity, Config.Shop.maxItems)
    end

    return lines, quantity, total
end

---@param playerId integer
---@param lines table[]
---@return integer, integer, string[]
local function deliver(playerId, lines)
    local delivered, owed = 0, 0
    local labels = {}

    for _, line in ipairs(lines) do
        local given = 0
        for _ = 1, line.qty do
            if Inventory.AddItem(playerId, line.item, 1, nil) then
                given = given + 1
            else
                owed = owed + line.price
            end
        end

        delivered = delivered + given
        if given > 0 then
            labels[#labels + 1] = ('%dx %s'):format(given, line.key)
        end
    end

    return delivered, owed, labels
end

---@param playerId integer
---@param account string
---@param owed integer
---@return integer, string
local function refund(playerId, account, owed)
    if owed <= 0 then
        return 0, account
    end
    if Bridge.AddMoney(playerId, account, owed, 'eugene-frames: frame shop refund') then
        return owed, account
    end
    if account ~= 'bank' and Bridge.AddMoney(playerId, 'bank', owed, 'eugene-frames: frame shop refund') then
        return owed, 'bank'
    end

    lib.print.error(('shop refund failed: %s (%d) is owed $%d (%s)'):format(GetPlayerName(playerId) or '?', playerId, owed, account))
    return 0, account
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function openShop(playerId, data)
    if not Shop.IsOpen() then
        return nil, Api.Fail('error.shop_closed')
    end

    local location, failure = reachShop(playerId, data.shop)
    if not location then
        return nil, failure
    end

    return {
        name = Config.Shop.name,
        items = stock(),
        methods = { cash = Config.Shop.payment.cash, card = Config.Shop.payment.card },
        maxItems = Config.Shop.maxItems,
        cooldown = Config.Shop.cooldown,
        wait = cooldownLeft(buyerKey(playerId)),
        balance = balanceOf(playerId),
    }
end

---@param playerId integer
---@param data table
---@param lines table[]
---@param ordered integer
---@param total integer
---@return table?, ApiFailure?
local function purchase(playerId, data, lines, ordered, total)
    local account = accounts[data.method]

    if not Inventory.CanCarryAll(playerId, lines) then
        return nil, Api.Fail('error.inventory_full')
    end

    if not Bridge.RemoveMoney(playerId, account, total, 'eugene-frames: frame shop') then
        return nil, Api.Fail('error.shop_no_money')
    end

    local delivered, owed, labels = deliver(playerId, lines)
    local refunded, refundAccount = refund(playerId, account, owed)
    lastPurchase[buyerKey(playerId)] = GetGameTimer()

    local refundNote = 'none'
    if owed > 0 then
        refundNote = refunded > 0 and ('$%d to %s'):format(refunded, refundAccount) or ('$%d owed, NOT refunded'):format(owed)
    end

    Log.Send({
        type = 'shop_purchase',
        title = owed > refunded and 'Frame Purchase, Refund Failed' or 'Frames Bought',
        playerId = playerId,
        color = owed > refunded and 'error' or 'success',
        fields = {
            { name = 'Frames', value = #labels > 0 and table.concat(labels, ', ') or 'nothing', inline = false },
            { name = 'Paid', value = ('$%d by %s'):format(total - refunded, data.method), inline = true },
            { name = 'Refunded', value = refundNote, inline = true },
            { name = 'Shop', value = ('#%d'):format(data.shop), inline = true },
        },
    })

    if delivered == 0 then
        return nil, Api.Fail(owed > refunded and 'error.shop_refund_failed' or 'error.inventory_full')
    end

    return {
        delivered = delivered,
        ordered = ordered,
        paid = total - refunded,
        refunded = refunded,
        cooldown = Config.Shop.cooldown,
        balance = balanceOf(playerId),
    }
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function checkout(playerId, data)
    if not Shop.IsOpen() then
        return nil, Api.Fail('error.shop_closed')
    end

    local location, failure = reachShop(playerId, data.shop)
    if not location then
        return nil, failure
    end

    if not Config.Shop.payment[data.method] then
        LogExploit(playerId, 'shop:checkout', ('paid by %s, which this shop does not take'):format(data.method))
        return nil, Api.Fail('error.validation')
    end

    local lines, ordered, total, cartFailure = readCart(data.items)
    if not lines then
        LogExploit(playerId, 'shop:checkout', cartFailure)
        return nil, Api.Fail('error.validation')
    end

    if busy[playerId] then
        return nil, Api.Fail('error.shop_busy')
    end

    local wait = cooldownLeft(buyerKey(playerId))
    if wait > 0 then
        return nil, Api.Fail('error.cooldown', wait)
    end

    busy[playerId] = true
    local ran, result, purchaseFailure = pcall(purchase, playerId, data, lines, ordered, total)
    busy[playerId] = nil

    if not ran then
        lib.print.error(('shop checkout failed for %d: %s'):format(playerId, tostring(result)))
        return nil, Api.Fail('error.internal')
    end
    return result, purchaseFailure
end

local function clearBusy()
    busy[source] = nil
end

if Config.Shop.enabled and not Shop.IsOpen() then
    lib.print.warn('the frame shop is enabled but closed: it needs a framework with money, an item inventory and at least one location')
end

Api.Register('eugene_frames:shop:open', {
    rate = 'shopOpen',
    schema = { shop = { type = 'integer', min = 1, max = 500 } },
}, openShop)

Api.Register('eugene_frames:shop:checkout', {
    rate = 'shopCheckout',
    schema = {
        shop = { type = 'integer', min = 1, max = 500 },
        method = { type = 'string', enum = { cash = true, card = true } },
        items = { type = 'table' },
    },
}, checkout)

AddEventHandler('playerDropped', clearBusy)
