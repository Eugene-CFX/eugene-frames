Viewer = {}

local screenFill = 0.74
local baseFov = 38.0
local minFov = 8.0
local maxFov = 70.0
local zoomStep = 0.1
local lookLimit = 8.0
local lookSpeed = 8.0
local enterBlendMs = 1200
local exitBlendMs = 800
local maxDistance = 9.0
local letterbox = 0.085
local letterboxMs = 700
local stopControls = { 177, 200, 202 }
local walkControls = { 32, 33, 34, 35 }
local view

---@param value number
---@param min number
---@param max number
---@return number
local function clamp(value, min, max)
    return math.max(min, math.min(max, value))
end

---@param reason 'stop'|'walk'|'gone'|'cleanup'
local function finish(reason)
    local current = view
    if not current then
        return
    end

    view = nil
    local instant = reason == 'cleanup'
    RenderScriptCams(false, not instant, instant and 0 or exitBlendMs, true, true)

    local cam = current.cam
    local function destroyCam()
        if DoesCamExist(cam) then
            DestroyCam(cam, false)
        end
    end

    if instant then
        destroyCam()
    else
        SetTimeout(exitBlendMs + 100, destroyCam)
    end

    Render.Force(nil)
    Nui.HideLegend()
    Session.End('view')

    if reason == 'walk' then
        ClearPedTasks(cache.ped)
    end
end

---@param current table
---@param now integer
local function drawLetterbox(current, now)
    local progress = clamp((now - current.started) / letterboxMs, 0.0, 1.0)
    local height = letterbox * (1.0 - (1.0 - progress) * (1.0 - progress))
    if height > 0.0 then
        DrawRect(0.5, height * 0.5, 1.0, height, 0, 0, 0, 255)
        DrawRect(0.5, 1.0 - height * 0.5, 1.0, height, 0, 0, 0, 255)
    end
end

---@param current table
---@return boolean
local function stillValid(current)
    local record = World.Get(current.id)
    local object = Streamer.Object(current.id)
    if not record or record.carrier or object ~= current.object or not DoesEntityExist(object) then
        return false
    end

    local ped = cache.ped
    return not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) and #(GetEntityCoords(ped) - current.centre) <= maxDistance
end

---@param controls integer[]
---@return boolean
local function anyPressed(controls)
    for index = 1, #controls do
        if IsDisabledControlJustPressed(0, controls[index]) then
            return true
        end
    end
    return false
end

---@param current table
---@param now integer
---@return string?
local function tick(current, now)
    HideHudAndRadarThisFrame()
    if now - current.started > enterBlendMs * 0.4 then
        SetEntityLocallyInvisible(cache.ped)
    end

    DisableAllControlActions(0)
    EnableControlAction(0, 245, true)
    EnableControlAction(0, 249, true)
    SetUseHiDof()

    if anyPressed(stopControls) then
        return 'stop'
    end
    if anyPressed(walkControls) then
        return 'walk'
    end

    current.yaw = clamp(current.yaw - GetDisabledControlNormal(0, 1) * lookSpeed, -lookLimit, lookLimit)
    current.pitch = clamp(current.pitch - GetDisabledControlNormal(0, 2) * lookSpeed, -lookLimit, lookLimit)

    if IsDisabledControlJustPressed(0, 241) then
        current.target = math.max(current.baseFov * 0.35, current.target * (1.0 - zoomStep))
    elseif IsDisabledControlJustPressed(0, 242) then
        current.target = math.min(current.baseFov * 1.35, current.target * (1.0 + zoomStep))
    end

    current.fov = current.fov + (current.target - current.fov) * 0.15
    SetCamFov(current.cam, clamp(current.fov, minFov, maxFov))
    SetCamRot(current.cam, current.pitch0 + current.pitch, 0.0, current.heading + current.yaw, 2)
    drawLetterbox(current, now)
    return nil
end

---@param current table
local function loop(current)
    local nextCheck = 0

    while view == current do
        local now = GetGameTimer()
        local reason

        if now >= nextCheck then
            nextCheck = now + 250
            if not stillValid(current) then
                reason = 'gone'
            end
        end

        reason = reason or tick(current, now)
        if reason then
            finish(reason)
            break
        end

        Wait(0)
    end

    local blockUntil = GetGameTimer() + 600
    while GetGameTimer() < blockUntil do
        DisableControlAction(0, 199, true)
        DisableControlAction(0, 200, true)
        Wait(0)
    end
end

---@param object integer
---@param record table
---@return table
local function frameCamera(object, record)
    local centre, normal, width, height = Streamer.PictureGeometry(object, record.kind)
    local tanHalf = math.tan(math.rad(baseFov * 0.5))
    local aspect = GetAspectRatio(false)
    local distance = math.max(height / (2.0 * screenFill * tanHalf), width / (2.0 * screenFill * tanHalf * aspect), 0.45)
    local fov = baseFov

    local probeStart = centre + normal * 0.08
    local probeEnd = probeStart + normal * (distance + 0.4)
    local probe = StartExpensiveSynchronousShapeTestLosProbe(probeStart.x, probeStart.y, probeStart.z, probeEnd.x, probeEnd.y, probeEnd.z, 19, object, 4)
    local _, hit, hitCoords = GetShapeTestResult(probe)

    if hit == 1 then
        local clear = #(hitCoords - probeStart) - 0.25
        if distance > clear then
            distance = math.max(clear, 0.4)
            local needed = math.max(height / (2.0 * screenFill), width / (2.0 * screenFill * aspect)) / distance
            fov = clamp(2.0 * math.deg(math.atan(needed)), baseFov, maxFov)
        end
    end

    local look = -normal
    return {
        centre = centre,
        coords = centre + normal * distance,
        pitch = math.deg(math.asin(clamp(look.z, -1.0, 1.0))),
        heading = math.deg(math.atan(-look.x, look.y)),
        distance = distance,
        fov = fov,
    }
end

---@param id integer
function Viewer.Start(id)
    local record = World.Get(id)
    local object = Streamer.Object(id)
    if not record or record.carrier or not object or not DoesEntityExist(object) then
        Notify('error.too_far', 'error')
        return
    end

    if IsEntityDead(cache.ped) or IsPedInAnyVehicle(cache.ped, false) or not Session.Begin('view') then
        return
    end

    local shot = frameCamera(object, record)
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', shot.coords.x, shot.coords.y, shot.coords.z, shot.pitch, 0.0, shot.heading, shot.fov, false, 2)
    SetCamActive(cam, true)
    SetCamUseShallowDofMode(cam, true)
    SetCamNearDof(cam, shot.distance * 0.5)
    SetCamFarDof(cam, shot.distance + 0.75)
    SetCamDofStrength(cam, 0.6)
    RenderScriptCams(true, true, enterBlendMs, true, true)

    local current = {
        id = id,
        object = object,
        cam = cam,
        centre = shot.centre,
        pitch0 = shot.pitch,
        heading = shot.heading,
        baseFov = shot.fov,
        fov = shot.fov,
        target = shot.fov,
        yaw = 0.0,
        pitch = 0.0,
        started = GetGameTimer(),
    }
    view = current

    Render.Force(id)
    TaskTurnPedToFaceCoord(cache.ped, shot.centre.x, shot.centre.y, shot.centre.z, 1500)
    Nui.ShowLegend(locale('view.title'), {
        { key = locale('legend.scroll'), label = locale('view.zoom') },
        { key = locale('legend.mouse'), label = locale('view.look') },
        { key = 'Backspace', label = locale('view.back') },
        { key = 'W A S D', label = locale('view.walk') },
    })

    local function run()
        loop(current)
    end

    CreateThread(run)
end

function Viewer.Stop()
    finish('stop')
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource then
        finish('cleanup')
    end
end

AddEventHandler('onResourceStop', cleanup)
