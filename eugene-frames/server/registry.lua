Registry = {
    ready = false,
}

local frames = {}
local ownedBy = {}
local ownedCount = {}
local cells = {}
local watchers = {}
local views = {}
local pendingSync = {}
local variantCursor = {}
local cellSize = math.max(160.0, Config.SpawnDistance + 100.0)
local variantLetters = { 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j' }

---@class FrameRecord
---@field id integer
---@field owner string
---@field kind string
---@field model string
---@field coords vector3
---@field rotation vector3
---@field bucket integer
---@field photo? string
---@field transform? table
---@field color? string
---@field glow? string
---@field createdAt string
---@field updatedAt string
---@field cell? integer
---@field carrier? integer
---@field lean? table

---@param value number
---@return integer
local function toCell(value)
    return math.max(-511, math.min(511, math.floor(value / cellSize)))
end

---@param cellX integer
---@param cellY integer
---@return integer
local function cellKey(cellX, cellY)
    return (cellX + 512) * 1024 + (cellY + 512)
end

---@param coords vector3
---@return integer
local function cellKeyAt(coords)
    return cellKey(toCell(coords.x), toCell(coords.y))
end

---@param cellX integer
---@param cellY integer
---@return table<integer, true>
local function neighborCells(cellX, cellY)
    local keys = {}
    for offsetX = -1, 1 do
        for offsetY = -1, 1 do
            keys[cellKey(cellX + offsetX, cellY + offsetY)] = true
        end
    end
    return keys
end

---@param map table
---@param bucket integer
---@param key integer
---@return table
local function ensureSet(map, bucket, key)
    local bucketMap = map[bucket]
    if not bucketMap then
        bucketMap = {}
        map[bucket] = bucketMap
    end

    local set = bucketMap[key]
    if not set then
        set = {}
        bucketMap[key] = set
    end
    return set
end

---@param map table
---@param bucket integer
---@param key integer
---@param member any
local function removeFromSet(map, bucket, key, member)
    local bucketMap = map[bucket]
    local set = bucketMap and bucketMap[key]
    if not set then
        return
    end

    set[member] = nil
    if next(set) then
        return
    end

    bucketMap[key] = nil
    if not next(bucketMap) then
        map[bucket] = nil
    end
end

---@param map table
---@param bucket integer
---@param key integer
---@return table?
local function getSet(map, bucket, key)
    local bucketMap = map[bucket]
    return bucketMap and bucketMap[key]
end

---@param record FrameRecord
function Registry.Index(record)
    record.cell = cellKeyAt(record.coords)
    ensureSet(cells, record.bucket, record.cell)[record.id] = true
end

---@param record FrameRecord
function Registry.Unindex(record)
    if record.cell then
        removeFromSet(cells, record.bucket, record.cell, record.id)
        record.cell = nil
    end
end

---@param record FrameRecord
local function insert(record)
    frames[record.id] = record

    local owned = ownedBy[record.owner]
    if not owned then
        owned = {}
        ownedBy[record.owner] = owned
    end
    owned[record.id] = true
    ownedCount[record.owner] = (ownedCount[record.owner] or 0) + 1

    Registry.Index(record)
end

---@param record FrameRecord
local function remove(record)
    frames[record.id] = nil

    local owned = ownedBy[record.owner]
    if owned and owned[record.id] then
        owned[record.id] = nil
        ownedCount[record.owner] = ownedCount[record.owner] - 1
        if not next(owned) then
            ownedBy[record.owner] = nil
            ownedCount[record.owner] = nil
        end
    end

    Registry.Unindex(record)
end

---@param id integer
---@return FrameRecord?
function Registry.Get(id)
    return frames[id]
end

---@return table<integer, FrameRecord>
function Registry.All()
    return frames
end

---@param owner string
---@return integer
function Registry.CountOwned(owner)
    return ownedCount[owner] or 0
end

---@param owner string
---@return table<integer, true>?
function Registry.Owned(owner)
    return ownedBy[owner]
end

---@param record FrameRecord
function Registry.Changed(record)
    record.lean = nil
    record.updatedAt = os.date('%Y-%m-%d %H:%M:%S')
end

---@param record FrameRecord
---@return table
function Registry.Lean(record)
    local lean = record.lean
    if not lean then
        lean = {
            id = record.id,
            kind = record.kind,
            model = record.model,
            coords = record.coords,
            rotation = record.rotation,
            photo = record.photo,
            transform = record.transform,
            color = record.color,
            glow = record.glow,
        }
        record.lean = lean
    end
    return lean
end

---@param bucket integer
---@param coords vector3
---@param eventName string
---@param payload any
function Registry.SendToCell(bucket, coords, eventName, payload)
    local set = getSet(watchers, bucket, cellKeyAt(coords))
    if not set then
        return
    end

    for playerId in pairs(set) do
        if GetPlayerRoutingBucket(playerId) == bucket then
            TriggerClientEvent(eventName, playerId, payload)
        end
    end
end

---@param record FrameRecord
---@param eventName string
---@param payload any
function Registry.Broadcast(record, eventName, payload)
    if record.carrier then
        Carry.Refresh(record)
        return
    end
    Registry.SendToCell(record.bucket, record.coords, eventName, payload)
end

---@param record FrameRecord
---@param playerId integer
---@return integer[]?
local function mineFor(record, playerId)
    local view = views[playerId]
    return view and view.identifier == record.owner and { record.id } or nil
end

---@param record FrameRecord
function Registry.Announce(record)
    local set = getSet(watchers, record.bucket, record.cell)
    if not set then
        return
    end

    local lean = { Registry.Lean(record) }
    for playerId in pairs(set) do
        if GetPlayerRoutingBucket(playerId) == record.bucket then
            TriggerClientEvent('eugene_frames:client:framesAdded', playerId, { frames = lean, mine = mineFor(record, playerId) })
        end
    end
end

---@param record FrameRecord
function Registry.Retract(record)
    Registry.SendToCell(record.bucket, record.coords, 'eugene_frames:client:framesRemoved', { ids = { record.id } })
end

---@param kindKey string
---@param coords vector3
---@param bucket integer
---@param ignoreId? integer
---@return string
function Registry.AssignVariant(kindKey, coords, bucket, ignoreId)
    local kind = Catalog.kinds[kindKey]
    local reach = Config.RenderDistance * 2.0
    if kind.colored then
        reach = math.max(reach, 2.0 * (Config.SpawnDistance + 10.0))
    end

    local reachSq = reach * reach
    local radius = math.ceil(reach / cellSize)
    local taken = {}
    local centerX, centerY = toCell(coords.x), toCell(coords.y)

    for offsetX = -radius, radius do
        for offsetY = -radius, radius do
            local set = getSet(cells, bucket, cellKey(centerX + offsetX, centerY + offsetY))
            if set then
                for id in pairs(set) do
                    local other = frames[id]
                    if id ~= ignoreId and other.kind == kindKey then
                        local delta = other.coords - coords
                        if delta.x * delta.x + delta.y * delta.y + delta.z * delta.z < reachSq then
                            taken[other.model] = true
                        end
                    end
                end
            end
        end
    end

    for index = 1, Catalog.variants do
        local model = Catalog.VariantModel(kindKey, variantLetters[index])
        if not taken[model] then
            return model
        end
    end

    local cursor = (variantCursor[kindKey] or 0) % Catalog.variants + 1
    variantCursor[kindKey] = cursor
    return Catalog.VariantModel(kindKey, variantLetters[cursor])
end

---@param view table
---@param keys table<integer, true>
---@return table[], integer[]
local function collect(view, keys)
    local found = {}
    local mine = {}

    for key in pairs(keys) do
        local set = getSet(cells, view.bucket, key)
        if set then
            for id in pairs(set) do
                local record = frames[id]
                found[#found + 1] = Registry.Lean(record)
                if view.identifier and record.owner == view.identifier then
                    mine[#mine + 1] = id
                end
            end
        end
    end

    return found, mine
end

---@param playerId integer
---@param view table
local function unwatch(playerId, view)
    for key in pairs(view.cells) do
        removeFromSet(watchers, view.bucket, key, playerId)
    end
end

---@param playerId integer
---@param coords? vector3
---@return table
function Registry.BuildSync(playerId, coords)
    if not coords then
        local ped = GetPlayerPed(playerId)
        coords = ped ~= 0 and GetEntityCoords(ped) or vector3(0.0, 0.0, 0.0)
    end

    local previous = views[playerId]
    if previous then
        unwatch(playerId, previous)
    end

    local cellX, cellY = toCell(coords.x), toCell(coords.y)
    local view = {
        bucket = GetPlayerRoutingBucket(playerId),
        cellX = cellX,
        cellY = cellY,
        cells = neighborCells(cellX, cellY),
        identifier = Bridge.GetIdentifier(playerId),
    }
    views[playerId] = view

    for key in pairs(view.cells) do
        ensureSet(watchers, view.bucket, key)[playerId] = true
    end

    local found, mine = collect(view, view.cells)

    return {
        bucket = view.bucket,
        frames = found,
        mine = mine,
        carries = Carry.Snapshot(view.bucket),
        admin = IsFrameAdmin(playerId),
        itemless = not Inventory.RequiresItem(),
        shopOpen = Shop.IsOpen(),
    }
end

---@param playerId integer
---@param coords? vector3
function Registry.Sync(playerId, coords)
    if Registry.ready then
        TriggerClientEvent('eugene_frames:client:synced', playerId, Registry.BuildSync(playerId, coords))
    end
end

---@param playerId integer
---@param view table
---@param cellX integer
---@param cellY integer
local function shiftView(playerId, view, cellX, cellY)
    local nextCells = neighborCells(cellX, cellY)
    local entered = {}
    local removedIds = {}

    for key in pairs(nextCells) do
        if not view.cells[key] then
            entered[key] = true
            ensureSet(watchers, view.bucket, key)[playerId] = true
        end
    end

    for key in pairs(view.cells) do
        if not nextCells[key] then
            removeFromSet(watchers, view.bucket, key, playerId)
            local set = getSet(cells, view.bucket, key)
            if set then
                for id in pairs(set) do
                    removedIds[#removedIds + 1] = id
                end
            end
        end
    end

    view.cellX, view.cellY, view.cells = cellX, cellY, nextCells

    local found, mine = collect(view, entered)
    if #found > 0 then
        TriggerClientEvent('eugene_frames:client:framesAdded', playerId, { frames = found, mine = mine })
    end
    if #removedIds > 0 then
        TriggerClientEvent('eugene_frames:client:framesRemoved', playerId, { ids = removedIds })
    end
end

---@param playerId integer
---@param view table
local function refreshView(playerId, view)
    local ped = GetPlayerPed(playerId)
    if ped == 0 then
        return
    end

    if GetPlayerRoutingBucket(playerId) ~= view.bucket then
        Carry.Rebroadcast(playerId)
        Registry.Sync(playerId)
        return
    end

    if Bridge.GetIdentifier(playerId) ~= view.identifier then
        Registry.Sync(playerId)
        return
    end

    local coords = GetEntityCoords(ped)
    local cellX, cellY = toCell(coords.x), toCell(coords.y)
    if cellX ~= view.cellX or cellY ~= view.cellY then
        shiftView(playerId, view, cellX, cellY)
    end
end

local function watchPlayers()
    while true do
        Wait(1000)

        for playerId in pairs(pendingSync) do
            if Bridge.IsLoaded(playerId) then
                pendingSync[playerId] = nil
                Registry.Sync(playerId)
            end
        end

        for playerId, view in pairs(views) do
            refreshView(playerId, view)
        end
    end
end

---@param record FrameRecord
---@param coords vector3
---@param rotation vector3
function Registry.Relocate(record, coords, rotation)
    local oldCell = record.cell
    local newCell = cellKeyAt(coords)
    record.coords = coords
    record.rotation = rotation
    Registry.Changed(record)

    local payload = { id = record.id, coords = coords, rotation = rotation }

    if oldCell == newCell then
        Registry.SendToCell(record.bucket, coords, 'eugene_frames:client:frameMoved', payload)
        return
    end

    removeFromSet(cells, record.bucket, oldCell, record.id)
    record.cell = newCell
    ensureSet(cells, record.bucket, newCell)[record.id] = true

    local oldWatchers = getSet(watchers, record.bucket, oldCell) or {}
    local newWatchers = getSet(watchers, record.bucket, newCell) or {}
    local lean = { Registry.Lean(record) }

    for playerId in pairs(newWatchers) do
        if oldWatchers[playerId] then
            TriggerClientEvent('eugene_frames:client:frameMoved', playerId, payload)
        else
            TriggerClientEvent('eugene_frames:client:framesAdded', playerId, { frames = lean, mine = mineFor(record, playerId) })
        end
    end

    for playerId in pairs(oldWatchers) do
        if not newWatchers[playerId] then
            TriggerClientEvent('eugene_frames:client:framesRemoved', playerId, { ids = { record.id } })
        end
    end
end

---@class NewFrame
---@field owner string
---@field kind string
---@field coords vector3
---@field rotation vector3
---@field bucket integer
---@field color? string
---@field glow? string
---@field placedBy integer

---@param data NewFrame
---@return FrameRecord?
function Registry.Create(data)
    local model = Registry.AssignVariant(data.kind, data.coords, data.bucket)
    local id = MySQL.insert.await([[
        INSERT INTO `eugene_frames` (`owner`, `size`, `model`, `x`, `y`, `z`, `rx`, `ry`, `rz`, `bucket`, `frame_color`, `frame_glow`)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        data.owner, data.kind, model,
        data.coords.x, data.coords.y, data.coords.z,
        data.rotation.x, data.rotation.y, data.rotation.z,
        data.bucket, data.color, data.glow,
    })

    if not id then
        return nil
    end

    local now = os.date('%Y-%m-%d %H:%M:%S')
    local record = {
        id = id,
        owner = data.owner,
        kind = data.kind,
        model = model,
        coords = data.coords,
        rotation = data.rotation,
        bucket = data.bucket,
        color = data.color,
        glow = data.glow,
        createdAt = now,
        updatedAt = now,
    }

    insert(record)
    Registry.Announce(record)
    return record
end

---@param record FrameRecord
function Registry.Delete(record)
    remove(record)

    if record.carrier then
        Carry.Forget(record.carrier)
    else
        Registry.Retract(record)
    end

    Photos.ForgetDeadLink(record.id)
    MySQL.query.await('DELETE FROM `eugene_frames` WHERE `id` = ?', { record.id })
end

---@param record FrameRecord
---@param photo? string
---@param transform? table
function Registry.SetPhoto(record, photo, transform)
    MySQL.update.await('UPDATE `eugene_frames` SET `photo_url` = ?, `photo_transform` = ? WHERE `id` = ?', {
        photo,
        transform and json.encode(transform) or nil,
        record.id,
    })

    record.photo = photo
    record.transform = transform
    Registry.Changed(record)
    Photos.ForgetDeadLink(record.id)
    Registry.Broadcast(record, 'eugene_frames:client:photoChanged', { id = record.id, photo = photo, transform = transform })
end

---@param value any
---@return string
local function formatTimestamp(value)
    if type(value) == 'number' then
        return os.date('%Y-%m-%d %H:%M:%S', math.floor(value / 1000))
    end
    return value and tostring(value) or ''
end

---@param row table
---@return FrameRecord?
local function recordFromRow(row)
    if not Catalog.kinds[row.size] then
        lib.print.warn(('frame %d has unknown kind %s, skipped'):format(row.id, tostring(row.size)))
        return nil
    end

    local transform
    if row.photo_transform then
        local decoded, value = pcall(json.decode, row.photo_transform)
        transform = decoded and type(value) == 'table' and value or nil
    end

    return {
        id = row.id,
        owner = row.owner,
        kind = row.size,
        model = row.model,
        coords = vector3(row.x, row.y, row.z),
        rotation = vector3(row.rx, row.ry, row.rz),
        bucket = row.bucket,
        photo = row.photo_url,
        transform = transform,
        color = Catalog.NormalizeHex(row.frame_color),
        glow = Catalog.glowModes[row.frame_glow] and row.frame_glow or nil,
        createdAt = formatTimestamp(row.created_at),
        updatedAt = formatTimestamp(row.updated_at),
    }
end

local function loadRegistry()
    if not Schema.Run() then
        return
    end

    local rows = MySQL.query.await('SELECT * FROM `eugene_frames`') or {}
    local loaded = 0

    for index = 1, #rows do
        local record = recordFromRow(rows[index])
        if record then
            insert(record)
            loaded = loaded + 1
        end
    end

    Registry.ready = true
    lib.print.info(('schema v%d ready, %d frame(s) loaded'):format(Schema.version, loaded))
    watchPlayers()
end

---@param playerId integer
---@return table
local function requestSync(playerId)
    if Registry.ready and Bridge.IsLoaded(playerId) then
        pendingSync[playerId] = nil
        return Registry.BuildSync(playerId)
    end

    pendingSync[playerId] = true
    return { pending = true }
end

local function forgetPlayer()
    local playerId = source
    pendingSync[playerId] = nil

    local view = views[playerId]
    if view then
        unwatch(playerId, view)
        views[playerId] = nil
    end
end

Api.Register('eugene_frames:frames:sync',{ allowUnloaded = true, rate = 'sync' }, requestSync)
AddEventHandler('playerDropped', forgetPlayer)
CreateThread(loadRegistry)
