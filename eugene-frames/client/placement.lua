Placement = {}

local rotationStep = 1.0
local heightStep = 0.01
local wallOffset = 0.005
local wallNormalLimit = 0.4
local ghost

---@return { key: string, label: string }[]
local function aimKeys()
    return {
        { key = 'E', label = locale('legend.place') },
        { key = 'G', label = locale('legend.gizmo') },
        { key = locale('legend.arrows'), label = locale('legend.rotate_height') },
        { key = 'Backspace', label = locale('legend.cancel') },
    }
end

---@param confirmLabel string
---@param cancelLabel string
---@return { key: string, label: string }[]
local function gizmoKeys(confirmLabel, cancelLabel)
    return {
        { key = 'W', label = locale('legend.move') },
        { key = 'R', label = locale('legend.rotate') },
        { key = 'Q', label = locale('legend.world_local') },
        { key = 'LMB', label = locale('legend.drag') },
        { key = 'Alt', label = locale('legend.snap') },
        { key = 'Enter', label = confirmLabel },
        { key = 'Backspace', label = cancelLabel },
    }
end

---@param control integer
---@return boolean
local function isHeld(control)
    return IsControlPressed(0, control) or IsDisabledControlPressed(0, control)
end

---@param control integer
---@return boolean
local function isTapped(control)
    return IsControlJustPressed(0, control) or IsDisabledControlJustPressed(0, control)
end

---@param kindKey string
---@return string
local function pickGhostModel(kindKey)
    local used = {}
    local origin = GetEntityCoords(cache.ped)
    local reach = Config.RenderDistance * 2.0

    for _, record in pairs(World.frames) do
        if record.kind == kindKey and record.coords and #(origin - record.coords) < reach then
            used[record.model] = true
        end
    end

    for index = Catalog.variants, 1, -1 do
        local model = Catalog.VariantModel(kindKey, string.char(96 + index))
        if not used[model] then
            return model
        end
    end
    return Catalog.VariantModel(kindKey, 'j')
end

---@param target integer
---@return boolean
local function inReach(target)
    return #(GetEntityCoords(cache.ped) - GetEntityCoords(target)) <= Catalog.maxPlaceDistance
end

local function deleteGhost()
    if ghost and DoesEntityExist(ghost) then
        DeleteObject(ghost)
    end
    ghost = nil
end

---@param kindKey string
---@return integer?, vector3?
local function createGhost(kindKey)
    local loaded, hash = pcall(lib.requestModel, pickGhostModel(kindKey), 10000)
    if not loaded then
        return nil
    end

    local minimum, maximum = GetModelDimensions(hash)
    local origin = GetEntityCoords(cache.ped)
    local object = CreateObject(hash, origin.x, origin.y, origin.z, false, false, false)
    SetModelAsNoLongerNeeded(hash)

    if object == 0 then
        return nil
    end

    SetEntityAlpha(object, 200, false)
    SetEntityCollision(object, false, false)
    FreezeEntityPosition(object, true)
    return object, maximum - minimum
end

---@class AimState
---@field kind table
---@field size vector3
---@field height number
---@field rotation number

---@param state AimState
---@param surface vector3
---@param normal vector3
local function followSurface(state, surface, normal)
    local isWall = math.abs(normal.z) < wallNormalLimit

    if isWall and not state.kind.tabletop then
        local heading = math.deg(math.atan(normal.x, -normal.y))
        local depth = state.size.y * 0.5 + wallOffset
        SetEntityCoordsNoOffset(ghost, surface.x + normal.x * depth, surface.y + normal.y * depth, surface.z + normal.z * depth, false, false, false)
        SetEntityRotation(ghost, 0.0, 0.0, heading + state.rotation, 2, true)
        return
    end

    if isWall then
        return
    end

    if isHeld(172) then
        state.height = state.height + heightStep
    end
    if isHeld(173) then
        state.height = state.height - heightStep
    end

    SetEntityCoordsNoOffset(ghost, surface.x, surface.y, surface.z + state.height + state.size.z * 0.5, false, false, false)
    SetEntityRotation(ghost, 0.0, 0.0, GetFinalRenderedCamRot(2).z + state.rotation, 2, true)
end

---@param title string
---@param state AimState
---@return boolean confirmed
local function aimLoop(title, state)
    Nui.ShowLegend(title, aimKeys())

    while ghost and DoesEntityExist(ghost) do
        local hit, _, surface, normal = lib.raycast.fromCamera(511, 4, 50.0)
        if hit then
            followSurface(state, surface, normal)
        end

        if isHeld(174) then
            state.rotation = state.rotation + rotationStep
        end
        if isHeld(175) then
            state.rotation = state.rotation - rotationStep
        end

        local reachable = inReach(ghost)
        SetEntityAlpha(ghost, reachable and 200 or 90, false)

        if isTapped(38) then
            if reachable then
                return true
            end
            Notify('error.too_far', 'error')
        elseif isTapped(47) then
            Nui.ShowLegend(locale('placement.gizmo_title'), gizmoKeys(locale('legend.place'), locale('legend.back_to_aim')))
            if Gizmo.Run(ghost) then
                if inReach(ghost) then
                    return true
                end
                Notify('error.too_far', 'error')
            end
            Nui.ShowLegend(title, aimKeys())
        elseif isTapped(177) then
            return false
        end

        Wait(0)
    end

    return false
end

---@param target integer
---@return table, table
local function transformOf(target)
    local coords = GetEntityCoords(target)
    local rotation = GetEntityRotation(target, 2)
    return { x = coords.x, y = coords.y, z = coords.z }, { x = rotation.x, y = rotation.y, z = rotation.z }
end

---@class AimOptions
---@field session SessionKind
---@field kind string
---@field title string
---@field callback string
---@field payload table

---@param options AimOptions
local function aim(options)
    local kind = Catalog.kinds[options.kind]
    if not kind then
        Notify('error.invalid_size', 'error')
        return
    end

    if not Session.Begin(options.session) then
        return
    end

    local object, size = createGhost(options.kind)
    if not object then
        Session.End(options.session)
        Notify('error.internal', 'error')
        return
    end

    ghost = object
    SetNuiFocus(false, false)

    local state = { kind = kind, size = size, height = 0.0, rotation = 0.0 }
    local ran, confirmed = pcall(aimLoop, options.title, state)
    Nui.HideLegend()

    if ran and confirmed and ghost and inReach(ghost) then
        local payload = options.payload
        payload.coords, payload.rotation = transformOf(ghost)
        if Nui.Unwrap(Nui.Call(options.callback, payload), 'success.placed') then
            PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', false)
        end
    elseif not ran then
        lib.print.error(('placement failed: %s'):format(tostring(confirmed)))
    end

    deleteGhost()
    Session.End(options.session)
end

---@param data table
local function startFromItem(data)
    if type(data) ~= 'table' or type(data.kind) ~= 'string' then
        return
    end

    local limit = tonumber(data.limit) or 0
    local title = limit > 0 and locale('placement.aim_title_count', tonumber(data.placed) or 0, limit) or locale('placement.aim_title')

    aim({
        session = 'placement',
        kind = data.kind,
        title = title,
        callback = 'eugene_frames:frames:place',
        payload = { kind = data.kind, slot = tonumber(data.slot) or 0 },
    })
end

---@param record table
function Placement.HangCarried(record)
    aim({
        session = 'carryPlacement',
        kind = record.kind,
        title = locale('carry.place_title'),
        callback = 'eugene_frames:carry:hang',
        payload = {},
    })
end

---@param id integer
function Placement.Move(id)
    local object = Streamer.Object(id)
    local record = World.Get(id)
    if not object or not record or not DoesEntityExist(object) then
        Notify('error.too_far', 'error')
        return
    end

    if not Session.Begin('move') then
        return
    end

    Nui.ShowLegend(locale('placement.move_title'), gizmoKeys(locale('legend.confirm'), locale('legend.cancel')))
    local moved = false

    if Gizmo.Run(object) and DoesEntityExist(object) then
        if inReach(object) then
            local coords, rotation = transformOf(object)
            moved = Nui.Unwrap(Nui.Call('eugene_frames:frames:move', { id = id, coords = coords, rotation = rotation }), 'success.moved') ~= nil
        else
            Notify('error.too_far', 'error')
        end
    end

    if DoesEntityExist(object) then
        if not moved then
            SetEntityCoordsNoOffset(object, record.coords.x, record.coords.y, record.coords.z, false, false, false)
            SetEntityRotation(object, record.rotation.x, record.rotation.y, record.rotation.z, 2, true)
        end
        SetEntityCollision(object, true, true)
        FreezeEntityPosition(object, true)
        ResetEntityAlpha(object)
    end

    Nui.HideLegend()
    Session.End('move')
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource then
        Gizmo.Cancel()
        deleteGhost()
    end
end

RegisterNetEvent('eugene_frames:client:placementStarted', startFromItem)
AddEventHandler('onResourceStop', cleanup)
