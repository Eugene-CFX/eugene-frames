Render = {}

local runtimeTxd = ('eugene_frames_rt_%d'):format(GetGameTimer())
local txdHandle = CreateRuntimeTxd(runtimeTxd)
local pageUrl = ('nui://%s/web/dui/index.html'):format(cache.resource)
local baseSize = 1024
local evaluateMs = 500
local slotIdleMs = 90000
local renderDistance = Config.RenderDistance
local slots = {}
local active = {}
local applied = {}
local dead = {}
local textureSeq = 0
local forcedId
local running = false

---@param kindKey string
---@return integer, integer
local function textureSize(kindKey)
    local aspect = Catalog.kinds[kindKey].aspect
    if aspect > 1.0 then
        return baseSize, math.floor(baseSize / aspect + 0.5)
    end
    return math.floor(baseSize * aspect + 0.5), baseSize
end

---@param slot table
---@param payload table
local function sendToSlot(slot, payload)
    local message = json.encode(payload)
    if slot.ready then
        SendDuiMessage(slot.dui, message)
    else
        slot.pending = message
    end
end

---@param slot table
local function openSlot(slot)
    slot.ready = false
    slot.dui = CreateDui(pageUrl, slot.width, slot.height)

    local dui = slot.dui

    local function waitReady()
        local deadline = GetGameTimer() + 5000
        while not IsDuiAvailable(dui) and GetGameTimer() < deadline do
            Wait(50)
        end

        if slot.dui ~= dui then
            return
        end

        if not IsDuiAvailable(dui) then
            lib.print.warn('a photo renderer did not start, retrying')
            DestroyDui(dui)
            openSlot(slot)
            return
        end

        textureSeq = textureSeq + 1
        slot.texture = ('photo_%d'):format(textureSeq)
        CreateRuntimeTextureFromDuiHandle(txdHandle, slot.texture, GetDuiHandle(dui))
        slot.ready = true

        if slot.pending then
            SendDuiMessage(dui, slot.pending)
            slot.pending = nil
        end
    end

    CreateThread(waitReady)
end

---@param slot table
local function closeSlot(slot)
    if slot.dui then
        DestroyDui(slot.dui)
        slot.dui = nil
    end
end

---@param kindKey string
---@return table?
local function acquireSlot(kindKey)
    local width, height = textureSize(kindKey)

    for index = 1, #slots do
        local slot = slots[index]
        if not slot.frameId and slot.width == width and slot.height == height then
            return slot
        end
    end

    if #slots < Config.MaxActiveDuis then
        local slot = { width = width, height = height }
        openSlot(slot)
        slots[#slots + 1] = slot
        return slot
    end

    for index = 1, #slots do
        local slot = slots[index]
        if not slot.frameId then
            closeSlot(slot)
            slot.width, slot.height, slot.texture, slot.pending = width, height, nil, nil
            openSlot(slot)
            return slot
        end
    end

    return nil
end

---@param model string
local function removeReplacement(model)
    if applied[model] then
        RemoveReplaceTexture(Catalog.pictureTxd, Catalog.pictureTextures[model])
        applied[model] = nil
    end
end

---@param id integer
function Render.Push(id)
    local entry = active[id]
    local record = World.Get(id)
    if not entry or not record then
        return
    end

    if applied[entry.model] and applied[entry.model] ~= record.photo then
        removeReplacement(entry.model)
    end

    sendToSlot(entry.slot, {
        action = 'set',
        frameId = id,
        url = record.photo,
        t = record.transform,
        resource = cache.resource,
    })
end

---@param id integer
local function activate(id)
    local record = World.Get(id)
    local slot = record and acquireSlot(record.kind)
    if not slot then
        return
    end

    slot.frameId = id
    slot.freedAt = nil
    active[id] = { slot = slot, model = record.model }
    Render.Push(id)
end

---@param id integer
function Render.Release(id)
    local entry = active[id]
    if not entry then
        dead[id] = nil
        return
    end

    active[id] = nil
    removeReplacement(entry.model)

    local slot = entry.slot
    slot.pending = nil
    slot.frameId = nil
    slot.freedAt = GetGameTimer()
    if slot.ready then
        SendDuiMessage(slot.dui, '{"action":"clear"}')
    end
end

---@param now integer
local function sweepSlots(now)
    for index = #slots, 1, -1 do
        local slot = slots[index]
        if not slot.frameId and slot.freedAt and now - slot.freedAt > slotIdleMs then
            closeSlot(slot)
            table.remove(slots, index)
        end
    end
end

---@param first table
---@param second table
---@return boolean
local function nearestFirst(first, second)
    return first.distance < second.distance
end

---@return table[]
local function collectCandidates()
    local candidates = {}

    for id in pairs(Streamer.Spawned()) do
        local record = World.Get(id)
        if record and record.photo then
            if id == forcedId then
                candidates[#candidates + 1] = { id = id, model = record.model, distance = -1.0 }
            elseif not dead[id] then
                local distance = Streamer.Distance(id)
                if distance and distance < renderDistance then
                    candidates[#candidates + 1] = { id = id, model = record.model, distance = distance }
                end
            end
        end
    end

    if #candidates > 1 then
        table.sort(candidates, nearestFirst)
    end
    return candidates
end

local function evaluate()
    local candidates = collectCandidates()
    local wanted = {}
    local models = {}
    local count = 0

    for index = 1, #candidates do
        local candidate = candidates[index]
        if count >= Config.MaxActiveDuis then
            break
        end
        if not models[candidate.model] then
            models[candidate.model] = true
            wanted[candidate.id] = true
            count = count + 1
        end
    end

    for id in pairs(active) do
        if not wanted[id] then
            Render.Release(id)
        end
    end

    for id in pairs(wanted) do
        if not active[id] then
            activate(id)
        end
    end

    sweepSlots(GetGameTimer())
end

local function run()
    while next(Streamer.Spawned()) or next(active) or #slots > 0 do
        evaluate()
        Wait(evaluateMs)
    end
    running = false
end

function Render.Wake()
    if not running then
        running = true
        CreateThread(run)
    end
end

---@param id integer
function Render.PhotoChanged(id)
    dead[id] = nil
    local record = World.Get(id)

    if active[id] then
        if record and record.photo then
            Render.Push(id)
        else
            Render.Release(id)
        end
        return
    end

    if record and record.photo then
        evaluate()
    end
end

---@param id? integer
function Render.Force(id)
    forcedId = id
    evaluate()
    Render.Wake()
end

---@param id integer
---@param transform table
function Render.Preview(id, transform)
    local entry = active[id]
    if entry and entry.slot.ready then
        SendDuiMessage(entry.slot.dui, json.encode({ action = 'transform', t = transform }))
    end
end

---@param data table
---@param respond fun(result: any)
local function onImageLoaded(data, respond)
    respond(1)

    local id = tonumber(data and data.frameId)
    local entry = id and active[id]
    local record = id and World.Get(id)
    if not entry or not record or not record.photo or not entry.slot.ready or entry.slot.frameId ~= id then
        return
    end

    AddReplaceTexture(Catalog.pictureTxd, Catalog.pictureTextures[entry.model], runtimeTxd, entry.slot.texture)
    applied[entry.model] = record.photo
end

---@param data table
---@param respond fun(result: any)
local function onImageFailed(data, respond)
    respond(1)

    local id = tonumber(data and data.frameId)
    local record = id and World.Get(id)
    if not record or not record.photo or dead[id] then
        return
    end

    dead[id] = true
    Render.Release(id)

    if id > 0 and not record.isLocal then
        TriggerServerEvent('eugene_frames:server:deadLinkFound', id)
    end
end

---@param resource string
local function cleanup(resource)
    if resource ~= cache.resource then
        return
    end

    for model in pairs(applied) do
        RemoveReplaceTexture(Catalog.pictureTxd, Catalog.pictureTextures[model])
    end

    for index = 1, #slots do
        closeSlot(slots[index])
    end
end

RegisterNUICallback('duiImageLoaded', onImageLoaded)
RegisterNUICallback('duiImageError', onImageFailed)
AddEventHandler('onResourceStop', cleanup)
