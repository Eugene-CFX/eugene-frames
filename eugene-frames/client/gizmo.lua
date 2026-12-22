Gizmo = {}

local enabled = false
local cancelled = false
local cursorActive = false
local entity

---@param x number
---@param y number
---@param z number
---@return number, number, number
local function normalize(x, y, z)
    local length = math.sqrt(x * x + y * y + z * z)
    if length == 0 then
        return 0.0, 0.0, 0.0
    end
    return x / length, y / length, z / length
end

---@param target integer
---@return table
local function packMatrix(target)
    local forward, right, up, position = GetEntityMatrix(target)
    local values = {
        right.x, right.y, right.z, 0.0,
        forward.x, forward.y, forward.z, 0.0,
        up.x, up.y, up.z, 0.0,
        position.x, position.y, position.z, 1.0,
    }

    local buffer = string.blob(64)
    for index = 1, 16 do
        buffer = buffer:blob_pack((index - 1) * 4 + 1, '<f', values[index])
    end
    return buffer
end

---@param buffer table
---@param offset integer
---@return number
local function readFloat(buffer, offset)
    return (buffer:blob_unpack(offset + 1, '<f'))
end

---@param target integer
---@param buffer table
local function applyMatrix(target, buffer)
    local rightX, rightY, rightZ = normalize(readFloat(buffer, 0), readFloat(buffer, 4), readFloat(buffer, 8))
    local forwardX, forwardY, forwardZ = normalize(readFloat(buffer, 16), readFloat(buffer, 20), readFloat(buffer, 24))
    local upX, upY, upZ = normalize(readFloat(buffer, 32), readFloat(buffer, 36), readFloat(buffer, 40))

    SetEntityMatrix(target, forwardX, forwardY, forwardZ, rightX, rightY, rightZ, upX, upY, upZ, readFloat(buffer, 48), readFloat(buffer, 52), readFloat(buffer, 56))
end

local function toggleCursor()
    cursorActive = not cursorActive
    if cursorActive then
        EnterCursorMode()
    else
        LeaveCursorMode()
    end
end

---@param target integer
local function runLoop(target)
    EnterCursorMode()
    cursorActive = true
    SetEntityDrawOutlineShader(1)
    SetEntityDrawOutlineColor(255, 255, 255, 255)
    SetEntityDrawOutline(target, true)

    while enabled and DoesEntityExist(target) do
        if cursorActive then
            SetMouseCursorActiveThisFrame()
        end

        if IsControlJustPressed(0, 47) then
            toggleCursor()
        end

        DisableControlAction(0, 24, true)
        DisableControlAction(0, 25, true)
        DisableControlAction(0, 140, true)
        DisablePlayerFiring(cache.playerId, true)

        local buffer = packMatrix(target)
        if Citizen.InvokeNative(0xEB2EDCA2, buffer, 'eugene_frames', Citizen.ReturnResultAnyway()) then
            applyMatrix(target, buffer)
        end

        Wait(0)
    end

    if cursorActive then
        LeaveCursorMode()
        cursorActive = false
    end

    if DoesEntityExist(target) then
        SetEntityDrawOutline(target, false)
    end
end

---@param target integer
---@return boolean confirmed
function Gizmo.Run(target)
    if not DoesEntityExist(target) then
        return false
    end

    enabled, cancelled, entity = true, false, target

    local wasFrozen = IsEntityPositionFrozen(target)
    FreezeEntityPosition(target, true)
    SetEntityCollision(target, false, false)
    SetEntityAlpha(target, 200, false)

    local ran, failure = pcall(runLoop, target)
    if not ran then
        lib.print.error(('gizmo failed: %s'):format(tostring(failure)))
    end

    if DoesEntityExist(target) then
        FreezeEntityPosition(target, wasFrozen)
    end

    enabled, entity = false, nil
    return ran and not cancelled
end

function Gizmo.Cancel()
    cancelled = true
    enabled = false
end

---@param command string
---@return fun()
local function forward(command)
    local function run()
        if enabled then
            ExecuteCommand(command)
        end
    end
    return run
end

local function confirm()
    enabled = false
end

local function snapToGround()
    if enabled and entity then
        PlaceObjectOnGroundProperly_2(entity)
    end
end

lib.addKeybind({ name = 'eugene_frames_gizmoSelect', description = locale('keybind.select'), defaultMapper = 'MOUSE_BUTTON', defaultKey = 'MOUSE_LEFT', onPressed = forward('+gizmoSelect'), onReleased = forward('-gizmoSelect') })
lib.addKeybind({ name = 'eugene_frames_gizmoTranslation', description = locale('keybind.translate'), defaultKey = 'W', onPressed = forward('+gizmoTranslation'), onReleased = forward('-gizmoTranslation') })
lib.addKeybind({ name = 'eugene_frames_gizmoRotation', description = locale('keybind.rotate'), defaultKey = 'R', onPressed = forward('+gizmoRotation'), onReleased = forward('-gizmoRotation') })
lib.addKeybind({ name = 'eugene_frames_gizmoLocal', description = locale('keybind.local_toggle'), defaultKey = 'Q', onPressed = forward('+gizmoLocal'), onReleased = forward('-gizmoLocal') })
lib.addKeybind({ name = 'eugene_frames_gizmoClose', description = locale('keybind.close'), defaultKey = 'RETURN', onReleased = confirm })
lib.addKeybind({ name = 'eugene_frames_gizmoCancel', description = locale('keybind.cancel'), defaultKey = 'BACK', onReleased = Gizmo.Cancel })
lib.addKeybind({ name = 'eugene_frames_gizmoSnap', description = locale('keybind.snap'), defaultKey = 'LMENU', onPressed = snapToGround })
