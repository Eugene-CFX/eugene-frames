Tint = {}

local runtimeTxd = ('eugene_frames_tint_%d'):format(GetGameTimer())
local pageUrl = ('nui://%s/web/dui/atlas.html'):format(cache.resource)
local pageSize = 512
local idleMs = 90000
local pulsePeriod = 2400
local rainbowPeriod = 12000
local lightRangeSq = 22.0 * 22.0
local maxLights = 6
local txdHandle
local page
local pageReady = false
local textureName
local textureApplied = false
local textureSeq = 0
local lastSignature
local preview
local glowing = {}
local refreshQueued = false
local lightsRunning = false
local idleToken = 0

---@param hex string
---@return number, number, number
local function hexToRgb(hex)
    return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
end

---@param hue number
---@return number, number, number
local function hueToRgb(hue)
    local sector = math.floor(hue * 6.0)
    local rising = hue * 6.0 - sector
    local falling = 1.0 - rising
    sector = sector % 6

    if sector == 0 then
        return 255, rising * 255, 0
    elseif sector == 1 then
        return falling * 255, 255, 0
    elseif sector == 2 then
        return 0, 255, rising * 255
    elseif sector == 3 then
        return 0, falling * 255, 255
    elseif sector == 4 then
        return rising * 255, 0, 255
    end
    return 255, 0, falling * 255
end

---@param mode string
---@param hex string
---@param time integer
---@return number, number, number
local function glowColor(mode, hex, time)
    if mode == 'rainbow' then
        return hueToRgb(time % rainbowPeriod / rainbowPeriod)
    end

    local red, green, blue = hexToRgb(hex)
    if mode == 'pulse' then
        local level = 0.22 + 0.78 * (0.5 + 0.5 * math.sin(time % pulsePeriod / pulsePeriod * 2.0 * math.pi))
        return red * level, green * level, blue * level
    end
    return red, green, blue
end

local function removeTexture()
    if textureApplied then
        RemoveReplaceTexture(Catalog.pictureTxd, Catalog.atlas.name)
        textureApplied = false
    end
end

local function closePage()
    removeTexture()
    if page then
        DestroyDui(page)
    end
    page, pageReady, lastSignature = nil, false, nil
end

local function openPage()
    if page then
        return
    end

    txdHandle = txdHandle or CreateRuntimeTxd(runtimeTxd)
    page = CreateDui(pageUrl, pageSize, pageSize)
    local opened = page

    local function waitReady()
        local deadline = GetGameTimer() + 5000
        while not IsDuiAvailable(opened) and GetGameTimer() < deadline do
            Wait(50)
        end

        if page ~= opened then
            return
        end

        if not IsDuiAvailable(opened) then
            lib.print.warn('the color atlas did not start')
            closePage()
            return
        end

        textureSeq = textureSeq + 1
        textureName = ('atlas_%d'):format(textureSeq)
        CreateRuntimeTextureFromDuiHandle(txdHandle, textureName, GetDuiHandle(opened))
        pageReady = true
        Tint.Refresh()
    end

    CreateThread(waitReady)
end

---@return table<integer, table>
local function pickPerCell()
    local picks = {}

    for id, object in pairs(Streamer.Spawned()) do
        local record = World.Get(id)
        local cell = record and Catalog.rgbCells[record.model]

        if cell then
            local isPreview = preview and preview.id == id
            local distance = isPreview and -1.0 or (Streamer.Distance(id) or 0.0)
            local current = picks[cell]

            if not current or distance < current.distance then
                picks[cell] = {
                    id = id,
                    object = object,
                    kind = record.kind,
                    distance = distance,
                    color = (isPreview and preview.color or record.color) or Catalog.atlas.default,
                    glow = isPreview and preview.glow or record.glow,
                }
            end
        end
    end

    return picks
end

---@param first table
---@param second table
---@return boolean
local function closerLight(first, second)
    return first.distanceSq < second.distanceSq
end

local function drawLights()
    local lights = {}
    local nextScan = 0

    while #glowing > 0 do
        local now = GetGameTimer()

        if now >= nextScan then
            nextScan = now + 500
            lights = {}
            local origin = GetEntityCoords(cache.ped)

            for index = 1, #glowing do
                local entry = glowing[index]
                if DoesEntityExist(entry.object) then
                    local position, normal, width, height = Streamer.PictureGeometry(entry.object, entry.kind)
                    local delta = position - origin
                    local distanceSq = delta.x * delta.x + delta.y * delta.y + delta.z * delta.z

                    if distanceSq < lightRangeSq then
                        lights[#lights + 1] = {
                            entry = entry,
                            distanceSq = distanceSq,
                            position = position - normal * 0.03,
                            range = 1.1 + math.max(width, height) * 1.25,
                        }
                    end
                end
            end

            if #lights > maxLights then
                table.sort(lights, closerLight)
                for index = #lights, maxLights + 1, -1 do
                    lights[index] = nil
                end
            end
        end

        if #lights == 0 then
            Wait(500)
        else
            local time = GetNetworkTimeAccurate()
            for index = 1, #lights do
                local light = lights[index]
                local red, green, blue = glowColor(light.entry.glow, light.entry.color, time)
                DrawLightWithRange(light.position.x, light.position.y, light.position.z, math.floor(red), math.floor(green), math.floor(blue), light.range, 2.2)
            end
            Wait(0)
        end
    end

    lightsRunning = false
end

---@param token integer
local function closeIfIdle(token)
    if token == idleToken and not next(glowing) and not lastSignature then
        closePage()
    end
end

local function scheduleIdleClose()
    idleToken = idleToken + 1
    local token = idleToken

    local function check()
        closeIfIdle(token)
    end

    SetTimeout(idleMs, check)
end

---@param picks table<integer, table>
---@return table[], string
local function buildCells(picks)
    local cells = {}
    local parts = {}

    for cell, pick in pairs(picks) do
        cells[#cells + 1] = { i = cell, c = pick.color, g = pick.glow }
        parts[#parts + 1] = ('%d:%s:%s'):format(cell, pick.color, pick.glow or '-')
    end

    table.sort(parts)
    return cells, table.concat(parts, ',')
end

local function apply()
    refreshQueued = false
    local picks = pickPerCell()

    glowing = {}
    for _, pick in pairs(picks) do
        if pick.glow then
            glowing[#glowing + 1] = pick
        end
    end

    if not next(picks) then
        removeTexture()
        lastSignature = nil
        if page then
            scheduleIdleClose()
        end
        return
    end

    openPage()
    if not pageReady then
        return
    end

    local cells, signature = buildCells(picks)
    if signature ~= lastSignature then
        lastSignature = signature
        SendDuiMessage(page, json.encode({
            action = 'set',
            cells = cells,
            default = Catalog.atlas.default,
            time = GetNetworkTimeAccurate(),
            resource = cache.resource,
        }))
    end

    if #glowing > 0 and not lightsRunning then
        lightsRunning = true
        CreateThread(drawLights)
    end
end

function Tint.Refresh()
    if not refreshQueued then
        refreshQueued = true
        SetTimeout(0, apply)
    end
end

---@param id integer
---@param color? string
---@param glow? string
function Tint.Preview(id, color, glow)
    preview = {
        id = id,
        color = Catalog.NormalizeHex(color),
        glow = Catalog.glowModes[glow] and glow or nil,
    }
    Tint.Refresh()
end

function Tint.ClearPreview()
    if preview then
        preview = nil
        Tint.Refresh()
    end
end

---@param _ table
---@param respond fun(result: any)
local function onPainted(_, respond)
    respond(1)
    if pageReady and textureName and not textureApplied then
        AddReplaceTexture(Catalog.pictureTxd, Catalog.atlas.name, runtimeTxd, textureName)
        textureApplied = true
    end
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource then
        glowing = {}
        closePage()
    end
end

RegisterNUICallback('duiAtlasPainted', onPainted)
AddEventHandler('onResourceStop', cleanup)
