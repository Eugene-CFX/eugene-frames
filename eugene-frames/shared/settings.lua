local isServer = IsDuplicityVersion()

---@param message string
---@param ... any
local function warnConfig(message, ...)
    if isServer then
        lib.print.warn(('config: ' .. message):format(...))
    end
end

---@param value any
---@param name string
---@param fallback number
---@param min number
---@param max number
---@return number
local function readNumber(value, name, fallback, min, max)
    if type(value) ~= 'number' or value ~= value then
        warnConfig('Config.%s must be a number, using %s', name, fallback)
        return fallback
    end

    if value < min or value > max then
        local clamped = math.min(math.max(value, min), max)
        warnConfig('Config.%s = %s is outside %s - %s, using %s', name, value, min, max, clamped)
        return clamped
    end

    return value
end

---@param value any
---@param name string
---@param allowed table<string, true>
---@param fallback string
---@return string
local function readEnum(value, name, allowed, fallback)
    if allowed[value] then
        return value
    end
    warnConfig('Config.%s = %q is not valid, using %q', name, tostring(value), fallback)
    return fallback
end

---@param value any
---@return boolean
local function isVector(value)
    local valueType = type(value)
    return (valueType == 'vector3' or valueType == 'vector4' or valueType == 'table') and type(value.x) == 'number'
end

local function normalizeShop()
    local shop = type(Config.Shop) == 'table' and Config.Shop or {}
    Config.Shop = shop

    shop.enabled = shop.enabled == true
    shop.name = type(shop.name) == 'string' and shop.name ~= '' and shop.name or 'Frame Shop'
    shop.ped = type(shop.ped) == 'string' and shop.ped ~= '' and shop.ped or 'a_f_y_business_01'
    shop.scenario = type(shop.scenario) == 'string' and shop.scenario ~= '' and shop.scenario or false
    shop.blip = type(shop.blip) == 'table' and shop.blip or {}
    shop.blip.enabled = shop.blip.enabled == true
    shop.payment = type(shop.payment) == 'table' and shop.payment or {}
    shop.payment.cash = shop.payment.cash ~= false
    shop.payment.card = shop.payment.card ~= false

    if not shop.payment.cash and not shop.payment.card then
        warnConfig('Config.Shop.payment turns off both cash and card, allowing cash')
        shop.payment.cash = true
    end

    shop.maxItems = math.floor(readNumber(shop.maxItems or 10, 'Shop.maxItems', 10, 1, 50))
    shop.cooldown = math.floor(readNumber(shop.cooldown or 3, 'Shop.cooldown', 3, 0, 600))

    local locations = {}
    for index, location in ipairs(type(shop.locations) == 'table' and shop.locations or {}) do
        if type(location) == 'table' and isVector(location.coords) then
            if location.display ~= nil and not isVector(location.display) then
                warnConfig('Config.Shop.locations[%d].display is not a vector4, using the default spot', index)
                location.display = nil
            end
            locations[#locations + 1] = location
        else
            warnConfig('Config.Shop.locations[%d] has no usable coords, ignoring it', index)
        end
    end
    shop.locations = locations

    local prices = {}
    for key, price in pairs(type(shop.prices) == 'table' and shop.prices or {}) do
        if not Catalog.kinds[key] then
            warnConfig('Config.Shop.prices has %q, which is not a frame, ignoring it', tostring(key))
        elseif price ~= false then
            if type(price) == 'number' and price >= 1 and price <= 100000000 and price == math.floor(price) then
                prices[key] = price
            else
                warnConfig('Config.Shop.prices[%q] = %s is not a whole price of 1 or more, not for sale', key, tostring(price))
            end
        end
    end
    shop.prices = prices
end

local function normalizeColors()
    local colors = type(Config.Colors) == 'table' and Config.Colors or {}
    Config.Colors = colors

    local presets = {}
    for _, preset in ipairs(type(colors.presets) == 'table' and colors.presets or {}) do
        local color = Catalog.NormalizeHex(preset)
        if color then
            presets[#presets + 1] = color
        else
            warnConfig('Config.Colors.presets has %q, which is not a #rrggbb color, ignoring it', tostring(preset))
        end
    end

    if #presets == 0 then
        presets[1] = '#f2f2ee'
    end

    colors.presets = presets
    colors.allowCustom = colors.allowCustom ~= false
    colors.allowGlow = colors.allowGlow ~= false
end

local function normalizeAccess()
    local limit = type(Config.PlacementLimit) == 'table' and Config.PlacementLimit or {}
    Config.PlacementLimit = limit
    limit.default = math.floor(readNumber(limit.default or 10, 'PlacementLimit.default', 10, 0, 10000))
    limit.adminBypass = limit.adminBypass ~= false

    local admin = type(Config.Admin) == 'table' and Config.Admin or {}
    Config.Admin = admin
    admin.ace = type(admin.ace) == 'string' and admin.ace ~= '' and admin.ace or 'eugene.frames.admin'
    admin.groups = type(admin.groups) == 'table' and admin.groups or {}

    local hosts = {}
    for _, host in ipairs(type(Config.AllowedHosts) == 'table' and Config.AllowedHosts or {}) do
        if type(host) == 'string' and host ~= '' then
            hosts[#hosts + 1] = host:lower()
        end
    end

    if #hosts == 0 then
        warnConfig('Config.AllowedHosts is empty, no photo link can be accepted until you add a host')
    end

    Config.AllowedHosts = hosts
end

Config.Framework = readEnum(Config.Framework, 'Framework', { auto = true, esx = true, qb = true, qbox = true, standalone = true }, 'auto')
Config.Interaction = readEnum(Config.Interaction, 'Interaction', { auto = true, ox_target = true, ['qb-target'] = true, textui = true }, 'auto')
Config.Inventory = readEnum(Config.Inventory, 'Inventory', { auto = true, ox_inventory = true, ['qb-inventory'] = true, esx = true, none = true }, 'auto')
Config.Locale = type(Config.Locale) == 'string' and Config.Locale or ''
Config.Debug = Config.Debug == true
Config.WipeOnPickup = Config.WipeOnPickup == true
Config.AllowViewing = Config.AllowViewing ~= false
Config.AllowCarrying = Config.AllowCarrying ~= false
Config.AllowText = Config.AllowText ~= false
Config.AllowStickers = Config.AllowStickers ~= false
Config.SpawnDistance = readNumber(Config.SpawnDistance or 60.0, 'SpawnDistance', 60.0, 20.0, 150.0)
Config.RenderDistance = readNumber(Config.RenderDistance or 25.0, 'RenderDistance', 25.0, 5.0, Config.SpawnDistance)
Config.MaxActiveDuis = math.floor(readNumber(Config.MaxActiveDuis or 8, 'MaxActiveDuis', 8, 1, 32))
Config.GalleryCap = math.floor(readNumber(Config.GalleryCap or 50, 'GalleryCap', 50, 1, 500))

normalizeShop()
normalizeColors()
normalizeAccess()
