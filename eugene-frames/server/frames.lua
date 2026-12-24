Frames = {}

local propsResource = 'eugene-frames-props'
local placementOverrides = {}
local pendingPlacements = {}
local presetColors = {}
local kindByItem = {}

for key, kind in pairs(Catalog.kinds) do
    kindByItem[kind.item] = key
end

for _, preset in ipairs(Config.Colors.presets) do
    presetColors[preset] = true
end

for identifier, limit in pairs(type(Config_SV) == 'table' and type(Config_SV.PlacementOverrides) == 'table' and Config_SV.PlacementOverrides or {}) do
    if type(identifier) == 'string' and type(limit) == 'number' and limit >= 0 then
        placementOverrides[identifier] = math.floor(limit)
    else
        lib.print.warn(('config: Config_SV.PlacementOverrides[%s] is not a number of 0 or more, ignored'):format(tostring(identifier)))
    end
end

if GetResourceState(propsResource) == 'missing' then
    lib.print.error(('%s is missing. Install it next to this resource'):format(propsResource))
end

---@param playerId integer
---@return ApiFailure?
function Frames.CheckPlayerState(playerId)
    local ped = GetPlayerPed(playerId)
    if ped == 0 or GetEntityHealth(ped) <= 0 then
        return Api.Fail('error.dead')
    end
    if GetVehiclePedIsIn(ped, false) ~= 0 then
        return Api.Fail('error.in_vehicle')
    end
    return nil
end

---@param playerId integer
---@param coords vector3
---@param action string
---@return ApiFailure?
function Frames.CheckReach(playerId, coords, action)
    local distance = #(GetEntityCoords(GetPlayerPed(playerId)) - coords)
    if distance <= Catalog.maxPlaceDistance + 2.0 then
        return nil
    end

    if distance > 55.0 then
        LogExploit(playerId, action, ('target %.1fm away, max %.1f'):format(distance, Catalog.maxPlaceDistance))
    end
    return Api.Fail('error.too_far')
end

---@param playerId integer
---@param frameId integer
---@return FrameRecord?, ApiFailure?, boolean?
function Frames.Authorize(playerId, frameId)
    local record = Registry.Get(frameId)
    if not record then
        return nil, Api.Fail('error.frame_not_found')
    end

    if record.carrier then
        return nil, Api.Fail('error.frame_carried')
    end

    if GetPlayerRoutingBucket(playerId) ~= record.bucket then
        Registry.Sync(playerId)
        return nil, Api.Fail('error.wrong_bucket')
    end

    local isAdmin = IsFrameAdmin(playerId)
    if not isAdmin and Bridge.GetIdentifier(playerId) ~= record.owner then
        LogExploit(playerId, 'frames:authorize', ('acted on frame %d without owning it'):format(frameId))
        return nil, Api.Fail('error.not_owner')
    end

    if #(GetEntityCoords(GetPlayerPed(playerId)) - record.coords) > Catalog.maxInteractDistance then
        return nil, Api.Fail('error.too_far')
    end

    return record, nil, isAdmin
end

---@param playerId integer
---@param identifier string
---@return integer?
function Frames.LimitFor(playerId, identifier)
    if Config.PlacementLimit.adminBypass and IsFrameAdmin(playerId) then
        return nil
    end

    local best = placementOverrides[identifier]
    if best ~= 0 then
        for _, playerIdentifier in ipairs(GetPlayerIdentifiers(playerId) or {}) do
            local override = placementOverrides[playerIdentifier]
            if override == 0 then
                best = 0
                break
            end
            if override and (not best or override > best) then
                best = override
            end
        end
    end

    local limit = best or Config.PlacementLimit.default
    return limit > 0 and limit or nil
end

---@param playerId integer
---@param identifier string
---@return ApiFailure?, integer, integer?
local function checkLimit(playerId, identifier)
    local placed = Registry.CountOwned(identifier) + (pendingPlacements[identifier] or 0)
    local limit = Frames.LimitFor(playerId, identifier)
    if limit and placed >= limit then
        return Api.Fail('error.frame_limit', placed, limit), placed, limit
    end
    return nil, placed, limit
end

---@param identifier string
local function reservePlacement(identifier)
    pendingPlacements[identifier] = (pendingPlacements[identifier] or 0) + 1
end

---@param identifier string
local function releasePlacement(identifier)
    local pending = (pendingPlacements[identifier] or 1) - 1
    pendingPlacements[identifier] = pending > 0 and pending or nil
end

---@param playerId integer
---@param kindKey string
---@param slot? integer
---@return boolean
function Frames.BeginPlacement(playerId, kindKey, slot)
    if not Registry.ready or not Bridge.IsLoaded(playerId) or not Catalog.kinds[kindKey] then
        return false
    end

    local failure
    if Carry.IsCarrying(playerId) then
        failure = Api.Fail('error.carrying')
    elseif not Api.RateLimit(playerId, 'placeStart') then
        failure = Api.Fail('error.rate_limited')
    else
        failure = Frames.CheckPlayerState(playerId)
    end

    local identifier = Bridge.GetIdentifier(playerId)
    if not failure and not identifier then
        return false
    end

    local placed, limit
    if not failure then
        failure, placed, limit = checkLimit(playerId, identifier)
    end

    if failure then
        Api.Notify(playerId, failure.error, 'error', table.unpack(failure.args or {}))
        return false
    end

    TriggerClientEvent('eugene_frames:client:placementStarted', playerId, {
        kind = kindKey,
        slot = slot or 0,
        placed = placed,
        limit = limit or 0,
    })
    return true
end

---@param metadata any
---@return string?, string?
local function styleFromMetadata(metadata)
    if type(metadata) ~= 'table' then
        return nil, nil
    end
    local color = Catalog.NormalizeHex(metadata.frame_color)
    local glow = Catalog.glowModes[metadata.frame_glow] and metadata.frame_glow or nil
    return color, glow
end

---@param playerId integer
---@param record FrameRecord
---@param metadata any
local function restorePhoto(playerId, record, metadata)
    if Config.WipeOnPickup or type(metadata) ~= 'table' or not Photos.CheckUrl(metadata.photo_url) then
        return
    end

    local photo = metadata.photo_url
    local transform = Photos.ClampTransform(metadata.transform)
    local reachable = Photos.Probe(photo)

    if not Registry.Get(record.id) then
        return
    end

    if reachable then
        Registry.SetPhoto(record, photo, transform)
    end

    Log.Send({
        type = reachable and 'photo_set' or 'photo_dead_link',
        title = reachable and 'Photo Restored From Item' or 'Restored Photo Is A Dead Link',
        playerId = playerId,
        color = reachable and 'info' or 'warning',
        image = reachable and photo or nil,
        fields = { Log.FrameField(record), { name = 'URL', value = photo, inline = false } },
    })
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function placeFrame(playerId, data)
    local kind = Catalog.kinds[data.kind]
    if not kind then
        return nil, Api.Fail('error.invalid_size')
    end

    if Carry.IsCarrying(playerId) then
        return nil, Api.Fail('error.carrying')
    end

    local identifier = Bridge.GetIdentifier(playerId)
    if not identifier then
        return nil, Api.Fail('error.internal')
    end

    local failure = checkLimit(playerId, identifier) or Frames.CheckPlayerState(playerId) or Frames.CheckReach(playerId, data.coords, 'frames:place')
    if failure then
        return nil, failure
    end

    local slotItem
    if Inventory.RequiresItem() then
        slotItem = Inventory.GetSlotItem(playerId, data.slot, kind.item)
        if not slotItem or slotItem.name ~= kind.item then
            return nil, Api.Fail('error.item_missing')
        end
    end

    local metadata = slotItem and slotItem.metadata
    local color, glow
    if kind.colored then
        color, glow = styleFromMetadata(metadata)
    end

    reservePlacement(identifier)
    local created, record = pcall(Registry.Create, {
        owner = identifier,
        kind = data.kind,
        coords = data.coords,
        rotation = data.rotation,
        bucket = GetPlayerRoutingBucket(playerId),
        color = color,
        glow = glow,
        placedBy = playerId,
    })
    releasePlacement(identifier)
    assert(created, record)

    if not record then
        return nil, Api.Fail('error.internal')
    end

    if Inventory.RequiresItem() and not Inventory.RemoveItem(playerId, kind.item, data.slot) then
        Registry.Delete(record)
        return nil, Api.Fail('error.item_missing')
    end

    Log.Send({
        type = 'frame_placed',
        title = 'Frame Placed',
        playerId = playerId,
        color = 'success',
        fields = { Log.FrameField(record), { name = 'Bucket', value = tostring(record.bucket), inline = true }, Log.CoordsField(record.coords) },
    })

    local function restoreLater()
        restorePhoto(playerId, record, metadata)
    end

    CreateThread(restoreLater)

    return { id = record.id }
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function moveFrame(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    failure = Frames.CheckPlayerState(playerId) or Frames.CheckReach(playerId, data.coords, 'frames:move')
    if failure then
        return nil, failure
    end

    Registry.Relocate(record, data.coords, data.rotation)
    MySQL.update.await('UPDATE `eugene_frames` SET `x` = ?, `y` = ?, `z` = ?, `rx` = ?, `ry` = ?, `rz` = ? WHERE `id` = ?', {
        data.coords.x, data.coords.y, data.coords.z, data.rotation.x, data.rotation.y, data.rotation.z, record.id,
    })

    Log.Send({
        type = 'frame_moved',
        title = 'Frame Moved',
        playerId = playerId,
        fields = { Log.FrameField(record), Log.CoordsField(data.coords) },
    })

    return {}
end

---@param record FrameRecord
---@return table?
local function pickupMetadata(record)
    if not Inventory.SupportsMetadata() then
        return nil
    end

    local metadata
    if record.photo and not Config.WipeOnPickup then
        metadata = { photo_url = record.photo, transform = record.transform, description = locale('info.contains_photo') }
    end

    if record.color or record.glow then
        metadata = metadata or { description = locale('info.custom_colour') }
        metadata.frame_color = record.color
        metadata.frame_glow = record.glow
    end

    return metadata
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function pickupFrame(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    if Inventory.RequiresItem() and not Inventory.AddItem(playerId, Catalog.kinds[record.kind].item, 1, pickupMetadata(record)) then
        return nil, Api.Fail('error.inventory_full')
    end

    Registry.Delete(record)

    Log.Send({
        type = 'frame_pickup',
        title = 'Frame Picked Up',
        playerId = playerId,
        image = record.photo,
        fields = {
            Log.FrameField(record),
            Log.CoordsField(record.coords),
            { name = 'Photo', value = record.photo and (Config.WipeOnPickup and 'dropped' or 'kept on the item') or 'none', inline = true },
        },
    })

    return {}
end

---@param record FrameRecord
---@param value? string
---@return string?, ApiFailure?
local function readColor(record, value)
    if value == nil then
        return nil
    end

    local color = Catalog.NormalizeHex(value)
    if not color then
        return nil, Api.Fail('error.validation')
    end

    if color == Catalog.atlas.default then
        return nil
    end

    if not Config.Colors.allowCustom and not presetColors[color] and color ~= record.color then
        return nil, Api.Fail('error.colour_not_allowed')
    end

    return color
end

---@param value? string
---@return string?, ApiFailure?
local function readGlow(value)
    if value == nil or value == 'off' then
        return nil
    end
    if not Catalog.glowModes[value] then
        return nil, Api.Fail('error.validation')
    end
    if not Config.Colors.allowGlow then
        return nil, Api.Fail('error.glow_disabled')
    end
    return value
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function styleFrame(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    if not Catalog.kinds[record.kind].colored then
        return nil, Api.Fail('error.not_colourable')
    end

    local color, colorFailure = readColor(record, data.color)
    local glow, glowFailure = readGlow(data.glow)
    if colorFailure or glowFailure then
        return nil, colorFailure or glowFailure
    end

    MySQL.update.await('UPDATE `eugene_frames` SET `frame_color` = ?, `frame_glow` = ? WHERE `id` = ?', { color, glow, record.id })
    record.color = color
    record.glow = glow
    Registry.Changed(record)
    Registry.Broadcast(record, 'eugene_frames:client:styleChanged', { id = record.id, color = color, glow = glow })

    Log.Send({
        type = 'frame_style',
        title = 'Frame Color Changed',
        playerId = playerId,
        fields = {
            Log.FrameField(record),
            { name = 'Color', value = color or 'default', inline = true },
            { name = 'Glow', value = glow or 'off', inline = true },
        },
    })

    return { color = color, glow = glow }
end

---@param event string
---@param item table
---@param inventory table
---@param slot integer
local function useFrameItem(event, item, inventory, slot)
    if event ~= 'usingItem' then
        return
    end

    local playerId = type(inventory) == 'table' and tonumber(inventory.id)
    local kindKey = item and kindByItem[item.name]
    if playerId and playerId > 0 and kindKey then
        Frames.BeginPlacement(playerId, kindKey, slot)
    end
end

---@param playerId any
---@param kindKey any
---@return boolean
local function startPlacement(playerId, kindKey)
    playerId = tonumber(playerId)
    if not playerId or type(kindKey) ~= 'string' or not Catalog.kinds[kindKey] then
        return false
    end
    return Frames.BeginPlacement(playerId, kindKey, nil)
end

---@param playerId integer
---@param args table
local function placeCanvasCommand(playerId, args)
    if playerId <= 0 then
        return
    end

    if not Catalog.kinds[args.kind] then
        Api.Notify(playerId, 'error.invalid_size', 'error')
        return
    end
    Frames.BeginPlacement(playerId, args.kind, nil)
end

---@param item string
local function registerUsableItem(item)
    local kindKey = kindByItem[item]

    local function onUse(playerId, slot)
        Frames.BeginPlacement(playerId, kindKey, slot)
    end

    Inventory.RegisterUsable(item, onUse)
end

for _, kindKey in ipairs(Catalog.keys) do
    registerUsableItem(Catalog.kinds[kindKey].item)
end

exports('useFrame', useFrameItem)
exports('StartPlacement', startPlacement)

if not Inventory.RequiresItem() then
    lib.addCommand('placecanvas', {
        help = 'Place a frame',
        params = { { name = 'kind', type = 'string', help = 'Frame kind, e.g. 16x20 or gold_8x10' } },
    }, placeCanvasCommand)
end

Api.Register('eugene_frames:frames:place', {
    rate = 'place',
    schema = {
        kind = { type = 'string', maxLength = 24 },
        slot = { type = 'integer', min = 0, max = 500 },
        coords = { type = 'coords' },
        rotation = { type = 'rotation' },
    },
}, placeFrame)

Api.Register('eugene_frames:frames:move', {
    rate = 'move',
    schema = {
        id = { type = 'integer', min = 1 },
        coords = { type = 'coords' },
        rotation = { type = 'rotation' },
    },
}, moveFrame)

Api.Register('eugene_frames:frames:pickup', {
    rate = 'pickup',
    schema = { id = { type = 'integer', min = 1 } },
}, pickupFrame)

Api.Register('eugene_frames:frames:style', {
    rate = 'frameStyle',
    schema = {
        id = { type = 'integer', min = 1 },
        color = { type = 'string', maxLength = 7, optional = true },
        glow = { type = 'string', maxLength = 8, optional = true },
    },
}, styleFrame)
