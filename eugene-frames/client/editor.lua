Editor = {}

local cameraFov = 50.0
local blendMs = 800
local widthShare = 0.55
local heightShare = 0.7
local probeFlags = 19
local filterKeys = { 'bw', 'sepia', 'vintage', 'warm', 'cool', 'noir', 'fade', 'vivid' }
local editing

---@param value any
---@param min number
---@param max number
---@param fallback number
---@return number
local function clampNumber(value, min, max, fallback)
    if type(value) ~= 'number' or value ~= value then
        return fallback
    end
    return math.max(min, math.min(max, value))
end

---@param transform any
---@return table
local function previewTransform(transform)
    transform = type(transform) == 'table' and transform or {}

    local layers
    if type(transform.layers) == 'table' then
        layers = {}
        for index = 1, math.min(#transform.layers, Catalog.layerLimits.max) do
            if type(transform.layers[index]) == 'table' then
                layers[#layers + 1] = transform.layers[index]
            end
        end
    end

    return {
        ox = clampNumber(transform.ox, -1.0, 1.0, 0.0),
        oy = clampNumber(transform.oy, -1.0, 1.0, 0.0),
        scale = clampNumber(transform.scale, 0.1, 5.0, 1.0),
        rot = clampNumber(transform.rot, -180.0, 180.0, 0.0),
        fit = transform.fit == 'contain' and 'contain' or 'cover',
        filter = Catalog.filters[transform.filter] and transform.filter or nil,
        layers = layers and #layers > 0 and layers or nil,
    }
end

---@return string
local function placeLabel()
    local coords = GetEntityCoords(cache.ped)
    local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(coords.x, coords.y, coords.z))
    local zone = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))

    street = street ~= '' and street or nil
    zone = zone ~= '' and zone ~= 'NULL' and zone or nil

    if street and zone then
        return ('%s, %s'):format(street, zone)
    end
    return street or zone or ''
end

---@param origin vector3
---@param direction vector3
---@param length number
---@param ignore integer
---@return number?
local function clearance(origin, direction, length, ignore)
    local target = origin + direction * length
    local probe = StartExpensiveSynchronousShapeTestLosProbe(origin.x, origin.y, origin.z, target.x, target.y, target.z, probeFlags, ignore, 4)
    local _, hit, hitCoords = GetShapeTestResult(probe)
    return hit == 1 and #(hitCoords - origin) or nil
end

---@param object integer
---@param kindKey string
---@return integer
local function createCamera(object, kindKey)
    local minimum, maximum = GetModelDimensions(GetEntityModel(object))
    local centre, normal, width, height = Streamer.PictureGeometry(object, kindKey)
    local _, right = GetEntityMatrix(object)
    local side = -right
    local tanHalf = math.tan(math.rad(cameraFov * 0.5))
    local aspect = GetAspectRatio(false)

    local distance = math.max(height / (2.0 * heightShare * tanHalf), width / (2.0 * tanHalf * aspect * widthShare * 0.9))
    local depthStart = centre + normal * (maximum.y + 0.02)
    local depthRoom = clearance(depthStart, normal, distance + 0.5, object)
    if depthRoom and distance > depthRoom then
        distance = math.max(depthRoom - 0.3, 0.6)
    end

    local lateral = (0.5 - widthShare * 0.5) * 2.0 * distance * tanHalf * aspect
    local sideRoom = clearance(centre + normal * distance, -side, lateral + 0.25, object)
    if sideRoom and lateral > sideRoom then
        lateral = math.max(sideRoom - 0.3, 0.0)
    end

    local coords = centre + normal * distance - side * lateral
    local look = -normal
    local pitch = math.deg(math.asin(math.max(-1.0, math.min(1.0, look.z))))
    local heading = math.deg(math.atan(-look.x, look.y))
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', coords.x, coords.y, coords.z, pitch, 0.0, heading, cameraFov, false, 2)

    SetCamActive(cam, true)
    RenderScriptCams(true, true, blendMs, true, true)
    SetCamUseShallowDofMode(cam, true)
    SetCamDofStrength(cam, 0.3)
    return cam
end

---@param cam? integer
local function destroyCamera(cam)
    if cam and DoesCamExist(cam) then
        DestroyCam(cam, false)
    end
end

---@return table?
local function endEditing()
    local current = editing
    if not current then
        return nil
    end

    editing = nil
    Render.Push(current.id)
    Tint.ClearPreview()
    SetNuiFocus(false, false)
    Nui.Send('editor:close')
    Render.Force(nil)
    Session.End('editor')
    return current
end

local function close()
    local current = endEditing()
    if not current then
        return
    end

    RenderScriptCams(false, true, blendMs, true, true)

    local cam = current.cam
    local function destroyAfterBlend()
        destroyCamera(cam)
    end

    SetTimeout(blendMs + 100, destroyAfterBlend)
end

local function closeNow()
    local current = endEditing()
    if not current then
        return
    end

    RenderScriptCams(false, false, 0, true, true)
    destroyCamera(current.cam)
end

---@param id integer
---@return boolean
local function isFrameEditable(id)
    local record = World.Get(id)
    return record ~= nil and not record.carrier
end

---@param current table
local function holdCamera(current)
    local nextCheck = 0

    while editing == current do
        HideHudAndRadarThisFrame()
        DisableAllControlActions(0)
        SetUseHiDof()

        local now = GetGameTimer()
        if now >= nextCheck then
            nextCheck = now + 250
            if not isFrameEditable(current.id) then
                close()
                Notify('error.frame_not_found', 'error')
                return
            end
        end

        Wait(0)
    end
end

---@param id integer
---@param data table
---@param record table
---@return table
local function openPayload(id, data, record)
    local kind = Catalog.kinds[record.kind]
    local colors = kind.colored and {
        presets = Config.Colors.presets,
        allowCustom = Config.Colors.allowCustom,
        allowGlow = Config.Colors.allowGlow,
        default = Catalog.atlas.default,
    } or nil

    return {
        frameId = id,
        kind = record.kind,
        style = kind.style,
        aspect = kind.aspect,
        url = data.frame.photo,
        transform = data.frame.transform,
        color = data.frame.color,
        glow = data.frame.glow,
        gallery = data.gallery,
        isAdmin = data.isAdmin,
        colors = colors,
        features = { text = Config.AllowText, stickers = Config.AllowStickers },
        limits = Catalog.layerLimits,
        filters = filterKeys,
        signature = data.signature or '',
        place = placeLabel(),
    }
end

---@param id integer
function Editor.Open(id)
    local object = Streamer.Object(id)
    local record = World.Get(id)
    if not object or not record or not DoesEntityExist(object) then
        Notify('error.too_far', 'error')
        return
    end

    if not Session.Begin('editor') then
        return
    end

    local data = Nui.Unwrap(Nui.Call('eugene_frames:editor:open', { id = id }))
    if not data or not DoesEntityExist(object) then
        Session.End('editor')
        return
    end

    local current = { id = id }
    editing = current
    Render.Force(id)
    current.cam = createCamera(object, record.kind)

    local function hold()
        holdCamera(current)
    end

    local function reveal()
        if editing == current then
            SetNuiFocus(true, true)
            Nui.Send('editor:open', openPayload(id, data, record))
        end
    end

    CreateThread(hold)
    SetTimeout(blendMs, reveal)
end

---@param id integer
---@param photo? string
---@param transform? table
function Editor.PhotoChanged(id, photo, transform)
    if editing and editing.id == id then
        Nui.Send('editor:photo', { url = photo, transform = transform })
    end
end

---@param id integer
---@param color? string
---@param glow? string
function Editor.StyleChanged(id, color, glow)
    if editing and editing.id == id then
        Nui.Send('editor:style', { color = color, glow = glow })
    end
end

---@param name string
---@param payload table
---@param respond fun(result: table)
local function relay(name, payload, respond)
    if not editing then
        respond({ ok = false, message = locale('error.internal') })
        return
    end
    respond(Nui.Result(Nui.Call(name, payload)))
end

---@param data table
---@param respond fun(result: table)
local function setPhoto(data, respond)
    relay('eugene_frames:photos:set', { id = editing and editing.id, url = tostring(data and data.url or '') }, respond)
end

---@param _ table
---@param respond fun(result: table)
local function clearPhoto(_, respond)
    relay('eugene_frames:photos:clear', { id = editing and editing.id }, respond)
end

---@param data table
---@param respond fun(result: table)
local function saveTransform(data, respond)
    relay('eugene_frames:photos:transform', { id = editing and editing.id, transform = previewTransform(data and data.transform) }, respond)
end

---@param data table
---@param respond fun(result: table)
local function previewComposition(data, respond)
    respond({ ok = true })
    if editing then
        Render.Preview(editing.id, previewTransform(data and data.transform))
    end
end

---@param _ table
---@param respond fun(result: table)
local function revert(_, respond)
    respond({ ok = true })
    if editing then
        Render.Push(editing.id)
    end
end

---@param data table
---@param respond fun(result: table)
local function previewStyle(data, respond)
    respond({ ok = true })
    if editing then
        Tint.Preview(editing.id, data and data.color, data and data.glow)
    end
end

---@param data table
---@param respond fun(result: table)
local function saveStyle(data, respond)
    if not editing then
        respond({ ok = false, message = locale('error.internal') })
        return
    end

    local payload = { id = editing.id }
    if data and type(data.color) == 'string' then
        payload.color = data.color
    end
    if data and type(data.glow) == 'string' then
        payload.glow = data.glow
    end

    local response = Nui.Call('eugene_frames:frames:style', payload)
    if response and response.ok then
        Tint.ClearPreview()
    end
    respond(Nui.Result(response))
end

---@param _ table
---@param respond fun(result: table)
local function closeFromUi(_, respond)
    respond({ ok = true })
    close()
end

---@param data table
---@param respond fun(result: table)
local function listGallery(data, respond)
    respond(Nui.Result(Nui.Call('eugene_frames:gallery:list', { page = math.floor(tonumber(data and data.page) or 1) })))
end

---@param data table
---@param respond fun(result: table)
local function deleteGallery(data, respond)
    respond(Nui.Result(Nui.Call('eugene_frames:gallery:delete', { id = math.floor(tonumber(data and data.id) or 0) })))
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource then
        closeNow()
    end
end

RegisterNUICallback('editor:setPhoto', setPhoto)
RegisterNUICallback('editor:clearPhoto', clearPhoto)
RegisterNUICallback('editor:saveTransform', saveTransform)
RegisterNUICallback('editor:preview', previewComposition)
RegisterNUICallback('editor:revert', revert)
RegisterNUICallback('editor:previewStyle', previewStyle)
RegisterNUICallback('editor:saveStyle', saveStyle)
RegisterNUICallback('editor:close', closeFromUi)
RegisterNUICallback('gallery:list', listGallery)
RegisterNUICallback('gallery:delete', deleteGallery)
AddEventHandler('onResourceStop', cleanup)
