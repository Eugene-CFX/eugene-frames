Carry = {}

local animDict = 'anim@heists@box_carry@'
local animName = 'idle'
local wideOffset = vector3(-0.285, 0.316, 0.093)
local narrowOffset = vector3(0.165, 0.315, 0.042)
local blockedControls = { 21, 22, 23, 24, 25, 37, 44, 140, 141, 142 }
local carriers = {}
local ownFrameId
local watching = false
local hanging = false

---@return boolean
function Carry.IsCarrying()
    return ownFrameId ~= nil
end

---@param width number
---@param height number
---@param depth number
---@return number, number, number
local function holdOffset(width, height, depth)
    local depthOffset = 0.19 * depth

    if width < 0.38 then
        return narrowOffset.x - width * 0.5, narrowOffset.y - depthOffset, narrowOffset.z + height * 0.15
    end

    local blendedX = (wideOffset.x + narrowOffset.x) * 0.5
    if width <= 0.52 then
        return blendedX, (wideOffset.y + narrowOffset.y) * 0.5 - depthOffset, (wideOffset.z + narrowOffset.z) * 0.5 + height * 0.17
    end

    local vertical = math.min(-0.02, math.max(-0.72, 0.45 - height))
    return blendedX, 0.48 - depthOffset, vertical + height * 0.5
end

---@param object integer
---@param record table
function Carry.Attach(object, record)
    local ped = record.ped
    if not ped or not DoesEntityExist(ped) then
        return
    end

    local minimum, maximum = GetModelDimensions(GetEntityModel(object))
    local x, y, z = holdOffset(maximum.x - minimum.x, maximum.z - minimum.z, maximum.y - minimum.y)

    SetEntityCollision(object, false, false)
    AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, 0),
        x + (minimum.x + maximum.x) * 0.5,
        y + (minimum.y + maximum.y) * 0.5,
        z - (minimum.z + maximum.z) * 0.5,
        0.0, 0.0, 180.0, true, true, false, false, 2, true)
end

---@param serverId integer
---@param record table
local function updateCarried(serverId, record)
    local player = GetPlayerFromServerId(serverId)
    local ped = player ~= -1 and GetPlayerPed(player) or 0

    if ped == 0 or not DoesEntityExist(ped) then
        record.ped, record.distance = nil, nil
        Streamer.Despawn(record.id)
        return
    end

    record.ped = ped
    record.distance = #(GetEntityCoords(cache.ped) - GetEntityCoords(ped))

    if record.distance > Config.SpawnDistance then
        Streamer.Despawn(record.id)
        return
    end

    local object = Streamer.Object(record.id)
    if not object then
        Streamer.Spawn(record.id)
    elseif not IsEntityAttachedToEntity(object, ped) then
        Carry.Attach(object, record)
    end
end

local function watchCarriers()
    while next(carriers) do
        for serverId, id in pairs(carriers) do
            local record = World.Get(id)
            if record then
                updateCarried(serverId, record)
            end
        end
        Wait(500)
    end
    watching = false
end

local function playAnim()
    if IsEntityPlayingAnim(cache.ped, animDict, animName, 3) then
        return
    end

    if pcall(lib.requestAnimDict, animDict, 3000) then
        TaskPlayAnim(cache.ped, animDict, animName, 8.0, -8.0, -1, 49, 0.0, false, false, false)
    end
end

local function showLegend()
    Nui.ShowLegend(locale('carry.title'), {
        { key = 'E', label = locale('carry.hang') },
        { key = 'X', label = locale('carry.put_back') },
    })
end

---@return boolean
local function cancelOwnCarry()
    local response = Nui.Call('eugene_frames:carry:cancel')
    if response and (response.ok or response.error == 'error.not_carrying') then
        return true
    end
    Nui.Unwrap(response)
    return false
end

---@param id integer
local function hangOwn(id)
    hanging = true

    local function hangNow()
        local record = World.Get(id)
        if record then
            Placement.HangCarried(record)
        end
        hanging = false
        if ownFrameId == id then
            showLegend()
        end
    end

    CreateThread(hangNow)
end

---@param id integer
local function holdLoop(id)
    local nextCheck = 0
    SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)
    showLegend()

    while ownFrameId == id do
        for index = 1, #blockedControls do
            DisableControlAction(0, blockedControls[index], true)
        end
        DisablePlayerFiring(cache.playerId, true)

        local now = GetGameTimer()
        if now >= nextCheck then
            nextCheck = now + 500
            if IsEntityDead(cache.ped) or IsPedInAnyVehicle(cache.ped, true) then
                cancelOwnCarry()
            elseif not hanging then
                playAnim()
            end
        end

        if not hanging then
            if IsControlJustPressed(0, 38) then
                hangOwn(id)
            elseif IsControlJustPressed(0, 73) then
                cancelOwnCarry()
            end
        end

        Wait(0)
    end

    StopAnimTask(cache.ped, animDict, animName, 2.0)
    if not hanging then
        Nui.HideLegend()
    end
end

---@param serverId integer
---@param frame table
local function startCarrying(serverId, frame)
    local existing = World.Get(frame.id)
    if existing and not existing.carrier then
        World.Drop(frame.id)
        existing = nil
    end

    frame.carrier = serverId
    frame.ped = existing and existing.ped
    frame.distance = existing and existing.distance

    if existing and existing.model ~= frame.model then
        Streamer.Despawn(frame.id)
    end

    World.frames[frame.id] = frame
    carriers[serverId] = frame.id
    Render.PhotoChanged(frame.id)
    Tint.Refresh()

    if serverId == cache.serverId and ownFrameId ~= frame.id then
        ownFrameId = frame.id

        local function hold()
            holdLoop(frame.id)
        end

        CreateThread(hold)
    end

    if not watching then
        watching = true
        CreateThread(watchCarriers)
    end
end

---@param serverId integer
---@param id integer
local function stopCarrying(serverId, id)
    if carriers[serverId] == id then
        carriers[serverId] = nil
    end

    local record = World.Get(id)
    if record and record.carrier then
        Streamer.Despawn(id)
        World.frames[id] = nil
    end

    if serverId == cache.serverId and ownFrameId == id then
        ownFrameId = nil
    end
end

---@param snapshot? table[]
function Carry.ApplySnapshot(snapshot)
    local live = {}
    for _, entry in ipairs(snapshot or {}) do
        live[entry.by] = true
        startCarrying(entry.by, entry.frame)
    end

    for serverId, id in pairs(carriers) do
        if not live[serverId] then
            stopCarrying(serverId, id)
        end
    end
end

---@param id integer
function Carry.Lift(id)
    if Carry.IsCarrying() or not Session.IsIdle() then
        Notify('error.placement_active', 'error')
        return
    end
    Nui.Unwrap(Nui.Call('eugene_frames:carry:lift', { id = id }))
end

---@param payload table
local function onStarted(payload)
    if payload and payload.by and payload.frame then
        startCarrying(payload.by, payload.frame)
    end
end

---@param payload table
local function onEnded(payload)
    if payload and payload.by and payload.id then
        stopCarrying(payload.by, payload.id)
    end
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource and ownFrameId then
        ownFrameId = nil
        StopAnimTask(cache.ped, animDict, animName, 2.0)
    end
end

RegisterNetEvent('eugene_frames:client:carryStarted', onStarted)
RegisterNetEvent('eugene_frames:client:carryEnded', onEnded)
AddEventHandler('onResourceStop', cleanup)
