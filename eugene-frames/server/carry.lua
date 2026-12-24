Carry = {}

local carrying = {}
local monitorRunning = false

---@param playerId integer
---@return boolean
function Carry.IsCarrying(playerId)
    return carrying[playerId] ~= nil
end

---@param bucket integer
---@return table[]?
function Carry.Snapshot(bucket)
    if not next(carrying) then
        return nil
    end

    local snapshot = {}
    for playerId, frameId in pairs(carrying) do
        local record = Registry.Get(frameId)
        if record and GetPlayerRoutingBucket(playerId) == bucket then
            snapshot[#snapshot + 1] = { by = playerId, frame = Registry.Lean(record) }
        end
    end
    return #snapshot > 0 and snapshot or nil
end

---@param record FrameRecord
function Carry.Refresh(record)
    local bucket = GetPlayerRoutingBucket(record.carrier)
    local payload = { by = record.carrier, frame = Registry.Lean(record) }
    local players = GetPlayers()

    for index = 1, #players do
        local playerId = tonumber(players[index])
        if playerId and GetPlayerRoutingBucket(playerId) == bucket then
            TriggerClientEvent('eugene_frames:client:carryStarted', playerId, payload)
        end
    end
end

---@param playerId integer
function Carry.Rebroadcast(playerId)
    local frameId = carrying[playerId]
    local record = frameId and Registry.Get(frameId)
    if record then
        Carry.Refresh(record)
    end
end

---@param playerId integer
---@param frameId integer
local function announceEnded(playerId, frameId)
    TriggerClientEvent('eugene_frames:client:carryEnded', -1, { by = playerId, id = frameId })
end

---@param playerId integer
function Carry.Forget(playerId)
    local frameId = carrying[playerId]
    if frameId then
        carrying[playerId] = nil
        announceEnded(playerId, frameId)
    end
end

---@param record FrameRecord
local function hang(record)
    record.carrier = nil

    local model = Registry.AssignVariant(record.kind, record.coords, record.bucket, record.id)
    if model ~= record.model then
        record.model = model
        MySQL.update('UPDATE `eugene_frames` SET `model` = ? WHERE `id` = ?', { model, record.id })
    end

    Registry.Changed(record)
    Registry.Index(record)
    Registry.Announce(record)
end

---@param playerId integer
---@return boolean
function Carry.PutBack(playerId)
    local frameId = carrying[playerId]
    if not frameId then
        return false
    end

    carrying[playerId] = nil
    announceEnded(playerId, frameId)

    local record = Registry.Get(frameId)
    if record then
        hang(record)
    end
    return true
end

---@param playerId integer
---@return boolean
local function canKeepCarrying(playerId)
    local ped = GetPlayerPed(playerId)
    return ped ~= 0 and GetEntityHealth(ped) > 0 and GetVehiclePedIsIn(ped, false) == 0
end

local function monitorCarriers()
    while next(carrying) do
        Wait(2000)

        for playerId in pairs(carrying) do
            if not canKeepCarrying(playerId) and Carry.PutBack(playerId) then
                Api.Notify(playerId, 'info.carry_returned', 'inform')
            end
        end
    end
    monitorRunning = false
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function liftFrame(playerId, data)
    if not Config.AllowCarrying then
        return nil, Api.Fail('error.no_permission')
    end

    if carrying[playerId] then
        return nil, Api.Fail('error.carrying')
    end

    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    failure = Frames.CheckPlayerState(playerId)
    if failure then
        return nil, failure
    end

    Registry.Retract(record)
    Registry.Unindex(record)
    record.carrier = playerId
    carrying[playerId] = record.id
    Carry.Refresh(record)

    if not monitorRunning then
        monitorRunning = true
        CreateThread(monitorCarriers)
    end

    Log.Send({
        type = 'frame_carried',
        title = 'Frame Lifted',
        playerId = playerId,
        image = record.photo,
        fields = { Log.FrameField(record), Log.CoordsField(record.coords) },
    })

    return {}
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function hangCarried(playerId, data)
    local frameId = carrying[playerId]
    local record = frameId and Registry.Get(frameId)
    if not record then
        return nil, Api.Fail('error.not_carrying')
    end

    local failure = Frames.CheckPlayerState(playerId) or Frames.CheckReach(playerId, data.coords, 'frames:carryPlace')
    if failure then
        return nil, failure
    end

    carrying[playerId] = nil
    announceEnded(playerId, frameId)

    record.coords = data.coords
    record.rotation = data.rotation
    record.bucket = GetPlayerRoutingBucket(playerId)
    hang(record)

    MySQL.update.await('UPDATE `eugene_frames` SET `x` = ?, `y` = ?, `z` = ?, `rx` = ?, `ry` = ?, `rz` = ?, `bucket` = ? WHERE `id` = ?', {
        data.coords.x, data.coords.y, data.coords.z, data.rotation.x, data.rotation.y, data.rotation.z, record.bucket, record.id,
    })

    Log.Send({
        type = 'frame_moved',
        title = 'Carried Frame Hung',
        playerId = playerId,
        fields = { Log.FrameField(record), { name = 'Bucket', value = tostring(record.bucket), inline = true }, Log.CoordsField(record.coords) },
    })

    return { id = record.id }
end

---@param playerId integer
---@return table?, ApiFailure?
local function cancelCarry(playerId)
    if not Carry.PutBack(playerId) then
        return nil, Api.Fail('error.not_carrying')
    end
    return {}
end

local function putBackDropped()
    Carry.PutBack(source)
end

Api.Register('eugene_frames:carry:lift', {
    rate = 'carry',
    schema = { id = { type = 'integer', min = 1 } },
}, liftFrame)

Api.Register('eugene_frames:carry:hang', {
    rate = 'carryPlace',
    schema = {
        coords = { type = 'coords' },
        rotation = { type = 'rotation' },
    },
}, hangCarried)

Api.Register('eugene_frames:carry:cancel', { rate = 'carryCancel' }, cancelCarry)

AddEventHandler('playerDropped', putBackDropped)
