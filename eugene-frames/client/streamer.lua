Streamer = {}

local objects = {}
local entityFrame = {}
local points = {}
local loading = {}
local retryAt = {}
local warned = {}
local modelRetryMs = 30000
local spawnSeq = 0

---@param id integer
---@return integer?
function Streamer.Object(id)
    return objects[id]
end

---@param entity integer
---@return integer?
function Streamer.FrameAt(entity)
    return entityFrame[entity]
end

---@return table<integer, integer>
function Streamer.Spawned()
    return objects
end

---@param id integer
---@return number?
function Streamer.Distance(id)
    local point = points[id]
    if point then
        return point.currentDistance
    end

    local record = World.Get(id)
    return record and record.distance
end

---@param object integer
---@param kindKey string
---@return vector3, vector3, number, number
function Streamer.PictureGeometry(object, kindKey)
    local minimum, maximum = GetModelDimensions(GetEntityModel(object))
    local forward, _, up, position = GetEntityMatrix(object)
    local normal = -forward
    local kind = Catalog.kinds[kindKey]
    local tilt = kind and kind.tilt or 0.0

    if tilt ~= 0.0 then
        local radians = math.rad(tilt)
        normal = normal * math.cos(radians) + up * math.sin(radians)
    end

    return position, normal, maximum.x - minimum.x, maximum.z - minimum.z
end

---@param object integer
---@param record table
local function placeObject(object, record)
    if record.carrier then
        Carry.Attach(object, record)
        return
    end

    SetEntityCoordsNoOffset(object, record.coords.x, record.coords.y, record.coords.z, false, false, false)
    SetEntityRotation(object, record.rotation.x, record.rotation.y, record.rotation.z, 2, true)
    FreezeEntityPosition(object, true)
end

---@param id integer
---@param object integer
local function adopt(id, object)
    objects[id] = object
    entityFrame[object] = id

    local record = World.Get(id)
    if record and Catalog.kinds[record.kind].colored then
        Tint.Refresh()
    end
    Render.Wake()
    Interact.Wake()
end

---@param id integer
function Streamer.Spawn(id)
    local record = World.Get(id)
    if not record or objects[id] or loading[id] then
        return
    end

    local model = record.model
    if retryAt[model] and retryAt[model] > GetGameTimer() then
        return
    end

    spawnSeq = spawnSeq + 1
    local token = spawnSeq
    loading[id] = token

    local function releaseLoading()
        if loading[id] == token then
            loading[id] = nil
        end
    end

    local function load()
        local loaded, hash = pcall(lib.requestModel, model, 10000)
        local current = World.Get(id)

        if not loaded or not HasModelLoaded(hash) then
            releaseLoading()
            retryAt[model] = GetGameTimer() + modelRetryMs
            if not warned[model] then
                warned[model] = true
                lib.print.warn(('model %s did not load, is eugene-frames-props started?'):format(model))
            end
            return
        end

        if loading[id] ~= token or current ~= record or current.model ~= model then
            releaseLoading()
            SetModelAsNoLongerNeeded(hash)
            return
        end

        loading[id] = nil
        local spawnAt = record.coords or GetEntityCoords(cache.ped)
        local object = CreateObjectNoOffset(hash, spawnAt.x, spawnAt.y, spawnAt.z, false, false, false)
        SetModelAsNoLongerNeeded(hash)

        if object == 0 then
            return
        end

        placeObject(object, record)
        adopt(id, object)
    end

    CreateThread(load)
end

---@param id integer
function Streamer.Despawn(id)
    loading[id] = nil

    local object = objects[id]
    if not object then
        return
    end

    Render.Release(id)
    objects[id] = nil
    entityFrame[object] = nil

    if DoesEntityExist(object) then
        DeleteObject(object)
    end

    local record = World.Get(id)
    if not record or Catalog.kinds[record.kind].colored then
        Tint.Refresh()
    end
end

---@param point table
local function enterRange(point)
    Streamer.Spawn(point.frameId)
end

---@param point table
local function leaveRange(point)
    Streamer.Despawn(point.frameId)
end

---@param record table
function Streamer.Track(record)
    local previous = points[record.id]
    if previous then
        previous:remove()
    end

    local object = objects[record.id]
    if object then
        placeObject(object, record)
    end

    points[record.id] = lib.points.new({
        coords = record.coords,
        distance = Config.SpawnDistance,
        frameId = record.id,
        onEnter = enterRange,
        onExit = leaveRange,
    })
end

---@param id integer
function Streamer.Untrack(id)
    local point = points[id]
    if point then
        point:remove()
        points[id] = nil
    end
    Streamer.Despawn(id)
end

---@param resource string
local function cleanup(resource)
    if resource ~= cache.resource then
        return
    end

    for _, object in pairs(objects) do
        if DoesEntityExist(object) then
            DeleteObject(object)
        end
    end
end

AddEventHandler('onResourceStop', cleanup)
