World = {
    ---@type table<integer, table>
    frames = {},
    ---@type table<integer, true>
    mine = {},
    admin = false,
    itemless = false,
    shopOpen = false,
    bucket = 0,
    synced = false,
}

---@param id integer
---@return table?
function World.Get(id)
    return World.frames[id]
end

---@param id integer
---@return boolean
function World.CanManage(id)
    return World.mine[id] == true or World.admin
end

---@param record table
---@param incoming table
---@return boolean
local function hasMoved(record, incoming)
    return record.coords ~= incoming.coords or record.rotation ~= incoming.rotation
end

---@param frame table
function World.Put(frame)
    local existing = World.frames[frame.id]

    if existing and existing.model == frame.model and not existing.carrier then
        local moved = hasMoved(existing, frame)
        local photoChanged = existing.photo ~= frame.photo
        local styleChanged = existing.color ~= frame.color or existing.glow ~= frame.glow

        existing.coords, existing.rotation = frame.coords, frame.rotation
        existing.photo, existing.transform = frame.photo, frame.transform
        existing.color, existing.glow = frame.color, frame.glow

        if moved then
            Streamer.Track(existing)
        end
        if photoChanged then
            Render.PhotoChanged(frame.id)
        end
        if styleChanged then
            Tint.Refresh()
        end
        return
    end

    if existing then
        Streamer.Untrack(frame.id)
    end

    World.frames[frame.id] = frame
    Streamer.Track(frame)
end

---@param id integer
function World.Drop(id)
    if not World.frames[id] then
        return
    end

    Streamer.Untrack(id)
    World.frames[id] = nil
    World.mine[id] = nil
end

---@param ids? integer[]
local function markMine(ids)
    for _, id in ipairs(ids or {}) do
        World.mine[id] = true
    end
end

---@param payload table
local function applySync(payload)
    local incoming = {}
    for _, frame in ipairs(payload.frames or {}) do
        incoming[frame.id] = frame
    end

    for id, record in pairs(World.frames) do
        if not record.isLocal and not record.carrier and not incoming[id] then
            World.Drop(id)
        end
    end

    for _, frame in pairs(incoming) do
        World.Put(frame)
    end

    World.mine = {}
    markMine(payload.mine)
    World.admin = payload.admin == true
    World.itemless = payload.itemless == true
    World.shopOpen = payload.shopOpen == true
    World.bucket = payload.bucket or 0
    World.synced = true

    Carry.ApplySnapshot(payload.carries)
end

---@param payload table
local function addFrames(payload)
    for _, frame in ipairs(payload.frames or {}) do
        World.Put(frame)
    end
    markMine(payload.mine)
end

---@param payload table
local function removeFrames(payload)
    for _, id in ipairs(payload.ids or {}) do
        local record = World.frames[id]
        if record and not record.carrier then
            World.Drop(id)
        end
    end
end

---@param payload table
local function moveFrame(payload)
    local record = World.frames[payload.id]
    if not record or record.carrier then
        return
    end

    record.coords, record.rotation = payload.coords, payload.rotation
    Streamer.Track(record)
end

---@param payload table
local function changePhoto(payload)
    local record = World.frames[payload.id]
    if not record then
        return
    end

    record.photo, record.transform = payload.photo, payload.transform
    Render.PhotoChanged(payload.id)
    Editor.PhotoChanged(payload.id, payload.photo, payload.transform)
end

---@param payload table
local function changeTransform(payload)
    local record = World.frames[payload.id]
    if not record then
        return
    end

    record.transform = payload.transform
    Render.Push(payload.id)
end

---@param payload table
local function changeStyle(payload)
    local record = World.frames[payload.id]
    if not record then
        return
    end

    record.color, record.glow = payload.color, payload.glow
    Tint.Refresh()
    Editor.StyleChanged(payload.id, payload.color, payload.glow)
end

local function requestSync()
    local delay = 2000

    while not World.synced do
        local response = Nui.Call('eugene_frames:frames:sync')
        if response and response.ok and response.data and not response.data.pending then
            applySync(response.data)
            return
        end

        if response and response.ok then
            return
        end

        Wait(delay)
        delay = math.min(delay * 2, 30000)
    end
end

RegisterNetEvent('eugene_frames:client:synced', applySync)
RegisterNetEvent('eugene_frames:client:framesAdded', addFrames)
RegisterNetEvent('eugene_frames:client:framesRemoved', removeFrames)
RegisterNetEvent('eugene_frames:client:frameMoved', moveFrame)
RegisterNetEvent('eugene_frames:client:photoChanged', changePhoto)
RegisterNetEvent('eugene_frames:client:transformChanged', changeTransform)
RegisterNetEvent('eugene_frames:client:styleChanged', changeStyle)
CreateThread(requestSync)
