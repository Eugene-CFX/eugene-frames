local perPage = 50
local statsTtl = 2000
local namesTtl = 5000
local sortable = { id = true, kind = true, bucket = true, createdAt = true }
local statsCache, statsAt = nil, 0
local namesCache, namesAt = nil, 0

---@return table
local function computeStats()
    local total, withPhotos, owners, buckets = 0, 0, 0, 0
    local seenOwners, seenBuckets = {}, {}

    for _, record in pairs(Registry.All()) do
        total = total + 1
        if record.photo then
            withPhotos = withPhotos + 1
        end
        if not seenOwners[record.owner] then
            seenOwners[record.owner] = true
            owners = owners + 1
        end
        if not seenBuckets[record.bucket] then
            seenBuckets[record.bucket] = true
            buckets = buckets + 1
        end
    end

    return { total = total, withPhotos = withPhotos, owners = owners, buckets = buckets }
end

---@return table
local function getStats()
    local now = GetGameTimer()
    if not statsCache or now - statsAt > statsTtl then
        statsCache, statsAt = computeStats(), now
    end
    return statsCache
end

---@return table<string, string>
local function getOnlineNames()
    local now = GetGameTimer()
    if namesCache and now - namesAt <= namesTtl then
        return namesCache
    end

    local names = {}
    for _, player in ipairs(GetPlayers()) do
        local playerId = tonumber(player)
        local identifier = Bridge.GetIdentifier(playerId)
        if identifier then
            names[identifier] = Bridge.GetCharName(playerId)
        end
    end

    namesCache, namesAt = names, now
    return names
end

---@param filters table
---@return table
local function readFilters(filters)
    return {
        owner = type(filters.owner) == 'string' and filters.owner ~= '' and filters.owner:lower():sub(1, 64) or nil,
        kind = type(filters.kind) == 'string' and Catalog.kinds[filters.kind] and filters.kind or nil,
        bucket = type(filters.bucket) == 'number' and math.floor(filters.bucket) or nil,
        hasPhoto = type(filters.hasPhoto) == 'boolean' and filters.hasPhoto or nil,
    }
end

---@param record FrameRecord
---@param filters table
---@param names table<string, string>
---@return boolean
local function matches(record, filters, names)
    if filters.kind and record.kind ~= filters.kind then
        return false
    end
    if filters.bucket and record.bucket ~= filters.bucket then
        return false
    end
    if filters.hasPhoto ~= nil and (record.photo ~= nil) ~= filters.hasPhoto then
        return false
    end
    if not filters.owner then
        return true
    end

    local name = names[record.owner]
    return record.owner:lower():find(filters.owner, 1, true) ~= nil or (name ~= nil and name:lower():find(filters.owner, 1, true) ~= nil)
end

---@param record FrameRecord
---@param names table<string, string>
---@return table
local function toRow(record, names)
    return {
        id = record.id,
        owner = record.owner,
        ownerName = names[record.owner],
        kind = record.kind,
        model = record.model,
        bucket = record.bucket,
        x = record.coords.x,
        y = record.coords.y,
        z = record.coords.z,
        photo = record.photo,
        carried = record.carrier ~= nil,
        createdAt = record.createdAt,
        updatedAt = record.updatedAt,
    }
end

---@param playerId integer
local function openCommand(playerId)
    if playerId <= 0 then
        return
    end

    if not IsFrameAdmin(playerId) then
        Api.Notify(playerId, 'error.no_permission', 'error')
        return
    end

    TriggerClientEvent('eugene_frames:client:adminOpened', playerId)
end

---@return table
local function openPanel()
    return { stats = getStats(), perPage = perPage, kinds = Catalog.keys }
end

---@param _ integer
---@param data table
---@return table
local function listFrames(_, data)
    local filters = readFilters(type(data.filters) == 'table' and data.filters or {})
    local sort = type(data.sort) == 'table' and data.sort or {}
    local column = sortable[sort.column] and sort.column or 'id'
    local descending = sort.direction == 'desc'
    local names = getOnlineNames()
    local rows = {}

    for _, record in pairs(Registry.All()) do
        if matches(record, filters, names) then
            rows[#rows + 1] = toRow(record, names)
        end
    end

    local function compareRows(first, second)
        local a, b = first[column], second[column]
        if column == 'kind' then
            a, b = Catalog.order[a] or math.huge, Catalog.order[b] or math.huge
        end
        if a == b then
            return first.id < second.id
        end
        if descending then
            return a > b
        end
        return a < b
    end

    table.sort(rows, compareRows)

    local page = data.page or 1
    local first = (page - 1) * perPage + 1
    local pageRows = table.move(rows, first, math.min(first + perPage - 1, #rows), 1, {})

    return { rows = pageRows, total = #rows, page = page, perPage = perPage, stats = getStats() }
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function teleportTo(playerId, data)
    local record = Registry.Get(data.id)
    if not record or record.carrier then
        return nil, Api.Fail('error.frame_not_found')
    end

    SetPlayerRoutingBucket(playerId, record.bucket)
    SetEntityCoords(GetPlayerPed(playerId), record.coords.x, record.coords.y, record.coords.z + 0.5, false, false, false, false)
    Registry.Sync(playerId, record.coords)

    Log.Send({
        type = 'admin_tp',
        title = 'Admin Teleported To Frame',
        playerId = playerId,
        fields = { Log.FrameField(record), { name = 'Bucket', value = tostring(record.bucket), inline = true }, { name = 'Frame Owner', value = record.owner, inline = false } },
    })

    return {}
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function wipePhoto(playerId, data)
    local record = Registry.Get(data.id)
    if not record then
        return nil, Api.Fail('error.frame_not_found')
    end

    local previous = record.photo
    if not previous then
        return nil, Api.Fail('error.validation')
    end

    Registry.SetPhoto(record, nil, nil)
    statsCache = nil

    Log.Send({
        type = 'admin_wipe',
        title = 'Admin Wiped Photo',
        playerId = playerId,
        color = 'warning',
        image = previous,
        fields = { Log.FrameField(record), { name = 'Frame Owner', value = record.owner, inline = false }, { name = 'URL', value = previous, inline = false } },
    })

    return {}
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function deleteFrame(playerId, data)
    local record = Registry.Get(data.id)
    if not record then
        return nil, Api.Fail('error.frame_not_found')
    end

    Registry.Delete(record)
    statsCache = nil

    Log.Send({
        type = 'admin_delete',
        title = 'Admin Deleted Frame',
        playerId = playerId,
        color = 'error',
        image = record.photo,
        fields = {
            Log.FrameField(record),
            { name = 'Bucket', value = tostring(record.bucket), inline = true },
            Log.CoordsField(record.coords),
            { name = 'Frame Owner', value = record.owner, inline = false },
        },
    })

    return {}
end

local idSchema = { id = { type = 'integer', min = 1 } }

lib.addCommand('frameadmin', { help = 'Open the frame registry' }, openCommand)

Api.Register('eugene_frames:admin:open', { admin = true, rate = 'adminOpen' }, openPanel)

Api.Register('eugene_frames:admin:list', {
    admin = true,
    rate = 'adminList',
    schema = {
        page = { type = 'integer', min = 1, max = 100000, optional = true },
        filters = { type = 'table', optional = true },
        sort = { type = 'table', optional = true },
    },
}, listFrames)

Api.Register('eugene_frames:admin:teleport', { admin = true, rate = 'adminAction', schema = idSchema }, teleportTo)
Api.Register('eugene_frames:admin:wipe', { admin = true, rate = 'adminAction', schema = idSchema }, wipePhoto)
Api.Register('eugene_frames:admin:delete', { admin = true, rate = 'adminAction', schema = idSchema }, deleteFrame)
