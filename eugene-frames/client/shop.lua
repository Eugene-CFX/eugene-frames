Shop = {}

local previewId = -1
local samplePhoto = 'sample.jpg'
local keeperRange = 60.0
local promptRange = 2.4
local walkAwayRange = 12.0
local cameraFov = 34.0
local easeInMs = 900
local easeOutMs = 700
local screenX = 0.51
local screenY = 0.475
local fitHeight = 0.56
local fitWidth = 0.34
local minPitch = -18.0
local maxPitch = 38.0
local minZoom = 0.55
local maxZoom = 1.9
local idleMs = 2600
local orbitSwing = 32.0
local orbitPeriod = 24.0
local startYaw = -28.0
local startPitch = 7.0
local keepers = {}
local blips = {}
local visit

---@param value number
---@param min number
---@param max number
---@return number
local function clamp(value, min, max)
    return math.max(min, math.min(max, value))
end

---@param location table
---@return vector3, number
local function displaySpot(location)
    if location.display then
        return vector3(location.display.x, location.display.y, location.display.z), (location.display.w or 0.0) + 0.0
    end

    local heading = location.coords.w or 0.0
    local radians = math.rad(heading)
    local forward = vector3(-math.sin(radians), math.cos(radians), 0.0)
    local right = vector3(math.cos(radians), math.sin(radians), 0.0)
    local base = vector3(location.coords.x, location.coords.y, location.coords.z)
    return base + right * 1.25 + forward * 0.35 + vector3(0.0, 0.0, 0.35), heading + 0.0
end

---@param kindKey string
---@param centre vector3
---@return string
local function pickModel(kindKey, centre)
    local taken = {}
    local reach = Config.SpawnDistance + 10.0

    for id, record in pairs(World.frames) do
        if id ~= previewId and record.kind == kindKey and record.coords and #(record.coords - centre) < reach then
            taken[record.model] = true
        end
    end

    for index = Catalog.variants, 1, -1 do
        local model = Catalog.VariantModel(kindKey, string.char(96 + index))
        if not taken[model] then
            return model
        end
    end
    return Catalog.VariantModel(kindKey, 'j')
end

local function clearPreview()
    if World.frames[previewId] then
        Streamer.Despawn(previewId)
        World.frames[previewId] = nil
    end
end

---@param current table
---@param kindKey string
local function showKind(current, kindKey)
    local kind = Catalog.kinds[kindKey]
    if not kind then
        return
    end

    clearPreview()

    local record = {
        id = previewId,
        isLocal = true,
        kind = kindKey,
        model = pickModel(kindKey, current.centre),
        coords = current.centre,
        rotation = vector3(0.0, 0.0, current.heading + 180.0),
        photo = samplePhoto,
    }

    if kind.colored then
        record.color = '#4c8dff'
        record.glow = Config.Colors.allowGlow and 'rainbow' or nil
    end

    current.kind = kindKey
    current.record = record
    current.object = nil
    World.frames[previewId] = record
    Streamer.Spawn(previewId)
    Render.Force(previewId)
end

---@param current table
---@return vector3, number, number, number
local function cameraPlacement(current)
    local yaw, pitch = math.rad(current.yaw), math.rad(current.pitch)
    local face = current.face
    local flat = vector3(face.x * math.cos(yaw) - face.y * math.sin(yaw), face.x * math.sin(yaw) + face.y * math.cos(yaw), 0.0)
    local direction = flat * math.cos(pitch) + vector3(0.0, 0.0, math.sin(pitch))
    local distance = current.distance

    local probeEnd = current.centre + direction * (distance + 0.3)
    local probe = StartExpensiveSynchronousShapeTestLosProbe(current.centre.x, current.centre.y, current.centre.z, probeEnd.x, probeEnd.y, probeEnd.z, 1, current.object or 0, 4)
    local _, hit, hitCoords = GetShapeTestResult(probe)
    if hit == 1 then
        distance = clamp(#(hitCoords - current.centre) - 0.25, 0.45, distance)
    end

    local coords = current.centre + direction * distance
    local side = -flat
    local right = vector3(side.y, -side.x, 0.0)
    local viewHeight = 2.0 * distance * math.tan(math.rad(cameraFov * 0.5))
    local viewWidth = viewHeight * GetAspectRatio(false)
    local target = current.centre + right * ((0.5 - screenX) * viewWidth) - vector3(0.0, 0.0, (0.5 - screenY) * viewHeight)
    local toTarget = target - coords
    local length = #toTarget

    if length < 0.001 then
        return coords, 0.0, 0.0, distance
    end

    toTarget = toTarget / length
    return coords, math.deg(math.asin(clamp(toTarget.z, -1.0, 1.0))), math.deg(math.atan(-toTarget.x, toTarget.y)), distance
end

---@param current table
local function measurePreview(current)
    local object = Streamer.Object(previewId)
    if object == current.object then
        return
    end

    current.object = object
    if not object or not DoesEntityExist(object) then
        return
    end

    SetEntityCollision(object, false, false)
    local minimum, maximum = GetModelDimensions(GetEntityModel(object))
    local width, height = maximum.x - minimum.x, maximum.z - minimum.z
    local tanHalf = math.tan(math.rad(cameraFov * 0.5))
    current.fit = math.max(height / (2.0 * fitHeight * tanHalf), width / (2.0 * fitWidth * tanHalf * GetAspectRatio(false)), 0.55)
    current.reach = math.max(width, height)
end

---@param current table
---@param dt number
---@param now integer
local function autoOrbit(current, dt, now)
    if now - current.lastInput <= idleMs then
        current.auto = false
        return
    end

    if not current.auto then
        current.auto = true
        local wrapped = (current.wantYaw + 180.0) % 360.0 - 180.0
        current.yaw = current.yaw + (wrapped - current.wantYaw)
        current.wantYaw = wrapped
        current.phase = math.asin(clamp(wrapped / orbitSwing, -1.0, 1.0))
    end

    current.phase = current.phase + dt * (2.0 * math.pi / orbitPeriod)
    local blend = math.min(1.0, dt * 1.2)
    current.wantYaw = current.wantYaw + (orbitSwing * math.sin(current.phase) - current.wantYaw) * blend
    current.wantPitch = current.wantPitch + (startPitch - current.wantPitch) * blend
end

---@param current table
---@param dt number
---@param now integer
local function tickCamera(current, dt, now)
    HideHudAndRadarThisFrame()
    DisableAllControlActions(0)
    SetEntityLocallyInvisible(cache.ped)
    measurePreview(current)
    autoOrbit(current, dt, now)

    local blend = math.min(1.0, dt * 7.0)
    current.yaw = current.yaw + (current.wantYaw - current.yaw) * blend
    current.pitch = current.pitch + (current.wantPitch - current.pitch) * blend
    current.distance = current.distance + (current.fit * current.zoom - current.distance) * blend

    local coords, pitch, heading, distance = cameraPlacement(current)
    SetCamCoord(current.cam, coords.x, coords.y, coords.z)
    SetCamRot(current.cam, pitch, 0.0, heading, 2)
    SetCamNearDof(current.cam, math.max(0.1, distance - current.reach * 0.6 - 0.2))
    SetCamFarDof(current.cam, distance + current.reach * 0.6 + 0.4)
    SetUseHiDof()

    local centre, face, reach = current.centre, current.face, current.reach
    DrawLightWithRange(centre.x + face.x * (0.9 + reach), centre.y + face.y * (0.9 + reach), centre.z + 0.5 + reach * 0.4, 255, 244, 228, 2.4 + reach * 2.2, 1.6)
    DrawLightWithRange(centre.x - face.x * (0.9 + reach), centre.y - face.y * (0.9 + reach), centre.z + 0.4, 214, 226, 255, 2.0 + reach * 2.0, 0.9)
end

---@param skipUi? boolean
local function close(skipUi)
    local current = visit
    if not current then
        return
    end

    visit = nil
    clearPreview()
    Render.Force(nil)
    SetNuiFocus(false, false)

    if not skipUi then
        Nui.Send('shop:close')
    end

    RenderScriptCams(false, true, easeOutMs, true, true)

    local cam = current.cam
    local function destroyCam()
        if cam and DoesCamExist(cam) then
            DestroyCam(cam, false)
        end
    end

    SetTimeout(easeOutMs + 100, destroyCam)
    Session.End('shop')
end

---@param current table
local function loop(current)
    local lastTick = GetGameTimer()
    local nextCheck = 0

    while visit == current do
        local now = GetGameTimer()
        local dt = math.min(0.1, (now - lastTick) / 1000.0)
        lastTick = now

        if now >= nextCheck then
            nextCheck = now + 250
            local ped = cache.ped
            if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or #(GetEntityCoords(ped) - current.keeper) > walkAwayRange then
                close()
                return
            end
            if World.frames[previewId] ~= current.record then
                showKind(current, current.kind)
            end
        end

        tickCamera(current, dt, now)
        Wait(0)
    end
end

---@param index integer
function Shop.Open(index)
    local location = Config.Shop.locations[index]
    if visit or not location or IsEntityDead(cache.ped) or IsPedInAnyVehicle(cache.ped, false) then
        return
    end

    if not Session.Begin('shop') then
        return
    end

    local data = Nui.Unwrap(Nui.Call('eugene_frames:shop:open', { shop = index }))
    if not data or type(data.items) ~= 'table' or #data.items == 0 then
        if data then
            Notify('error.shop_closed', 'error')
        end
        Session.End('shop')
        return
    end

    local centre, heading = displaySpot(location)
    local radians = math.rad(heading)
    local current = {
        index = index,
        centre = centre,
        heading = heading,
        face = vector3(-math.sin(radians), math.cos(radians), 0.0),
        keeper = vector3(location.coords.x, location.coords.y, location.coords.z),
        yaw = startYaw,
        wantYaw = startYaw,
        pitch = startPitch,
        wantPitch = startPitch,
        zoom = 1.0,
        reach = 0.8,
        distance = 2.2,
        fit = 2.2,
        lastInput = GetGameTimer(),
    }
    visit = current

    showKind(current, data.items[1].key)

    local coords, pitch, camHeading = cameraPlacement(current)
    current.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', coords.x, coords.y, coords.z, pitch, 0.0, camHeading, cameraFov, false, 2)
    SetCamActive(current.cam, true)
    SetCamUseShallowDofMode(current.cam, true)
    SetCamDofStrength(current.cam, 0.85)
    RenderScriptCams(true, true, easeInMs, true, true)

    SetNuiFocus(true, true)
    Nui.Send('shop:open', {
        shop = index,
        name = data.name,
        items = data.items,
        methods = data.methods,
        maxItems = data.maxItems,
        cooldown = data.cooldown,
        wait = data.wait,
        balance = data.balance,
        selected = data.items[1].key,
    })

    local function run()
        loop(current)
    end

    CreateThread(run)
end

---@param data table
---@param respond fun(result: table)
local function selectKind(data, respond)
    respond({ ok = true })
    local key = data and data.key
    if visit and type(key) == 'string' and Catalog.kinds[key] and key ~= visit.kind then
        showKind(visit, key)
        visit.zoom = 1.0
    end
end

---@param data table
---@param respond fun(result: table)
local function orbit(data, respond)
    respond({ ok = true })
    if not visit then
        return
    end

    local dx = clamp(tonumber(data and data.dx) or 0.0, -400.0, 400.0)
    local dy = clamp(tonumber(data and data.dy) or 0.0, -400.0, 400.0)
    visit.wantYaw = visit.wantYaw - dx * 0.28
    visit.wantPitch = clamp(visit.wantPitch + dy * 0.2, minPitch, maxPitch)
    visit.lastInput = GetGameTimer()
end

---@param data table
---@param respond fun(result: table)
local function zoom(data, respond)
    respond({ ok = true })
    if not visit then
        return
    end

    local delta = tonumber(data and data.delta) or 0.0
    visit.zoom = clamp(visit.zoom * (delta > 0 and 1.1 or 0.9), minZoom, maxZoom)
    visit.lastInput = GetGameTimer()
end

---@param data table
---@param respond fun(result: table)
local function checkout(data, respond)
    if not visit then
        respond({ ok = false, message = locale('error.internal') })
        return
    end

    local items = {}
    for _, entry in ipairs(type(data) == 'table' and type(data.items) == 'table' and data.items or {}) do
        if type(entry) == 'table' and type(entry.key) == 'string' then
            items[#items + 1] = { key = entry.key, qty = math.floor(tonumber(entry.qty) or 0) }
        end
    end

    local response = Nui.Call('eugene_frames:shop:checkout', {
        shop = visit.index,
        method = data.method == 'card' and 'card' or 'cash',
        items = items,
    })

    if response and response.ok then
        PlaySoundFrontend(-1, 'PURCHASE', 'HUD_LIQUOR_STORE_SOUNDSET', false)
    end
    respond(Nui.Result(response))
end

---@param _ table
---@param respond fun(result: table)
local function closeFromUi(_, respond)
    respond({ ok = true })
    close(true)
end

---@param index integer
local function removeKeeper(index)
    local keeper = keepers[index]
    local ped = keeper and keeper.ped
    if not ped then
        return
    end

    keeper.ped = nil
    if Interact.mode == 'ox_target' then
        exports.ox_target:removeLocalEntity(ped, 'eugene_frames:shop')
    elseif Interact.mode == 'qb-target' then
        exports['qb-target']:RemoveTargetEntity(ped, locale('shop.target'))
    end

    if DoesEntityExist(ped) then
        DeleteEntity(ped)
    end
end

---@param index integer
---@param ped integer
local function addKeeperTarget(index, ped)
    local function open()
        Shop.Open(index)
    end

    if Interact.mode == 'ox_target' then
        exports.ox_target:addLocalEntity(ped, {
            { name = 'eugene_frames:shop', icon = 'fa-solid fa-store', label = locale('shop.target'), distance = 2.5, onSelect = open },
        })
    elseif Interact.mode == 'qb-target' then
        exports['qb-target']:AddTargetEntity(ped, {
            options = { { icon = 'fas fa-store', label = locale('shop.target'), action = open } },
            distance = 2.5,
        })
    end
end

---@param index integer
local function spawnKeeper(index)
    local keeper = keepers[index]
    if keeper.ped or keeper.loading then
        return
    end

    keeper.loading = true
    local location = Config.Shop.locations[index]
    local loaded, hash = pcall(lib.requestModel, Config.Shop.ped, 8000)
    keeper.loading = nil

    if not loaded then
        lib.print.warn(('shop keeper model %s did not load'):format(Config.Shop.ped))
        return
    end

    if not keeper.inRange then
        SetModelAsNoLongerNeeded(hash)
        return
    end

    local ped = CreatePed(4, hash, location.coords.x, location.coords.y, location.coords.z - 1.0, location.coords.w or 0.0, false, false)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then
        return
    end

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    SetPedCanRagdoll(ped, false)

    if Config.Shop.scenario then
        TaskStartScenarioInPlace(ped, Config.Shop.scenario, 0, true)
    end

    keeper.ped = ped
    addKeeperTarget(index, ped)
end

---@param point table
local function keeperEntered(point)
    keepers[point.shopIndex].inRange = true
    spawnKeeper(point.shopIndex)
end

---@param point table
local function keeperLeft(point)
    keepers[point.shopIndex].inRange = false
    removeKeeper(point.shopIndex)
end

---@param point table
local function promptEntered(point)
    if keepers[point.shopIndex].ped then
        Interact.shopIndex = point.shopIndex
        Interact.Wake()
    end
end

---@param point table
local function promptLeft(point)
    if Interact.shopIndex == point.shopIndex then
        Interact.shopIndex = nil
    end
end

---@param coords vector3
local function addBlip(coords)
    local settings = Config.Shop.blip
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, tonumber(settings.sprite) or 52)
    SetBlipColour(blip, tonumber(settings.color) or 5)
    SetBlipScale(blip, tonumber(settings.scale) or 0.8)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(type(settings.label) == 'string' and settings.label or Config.Shop.name)
    EndTextCommandSetBlipName(blip)
    blips[#blips + 1] = blip
end

local function setupShops()
    while not World.synced do
        Wait(500)
    end

    if not World.shopOpen then
        return
    end

    for index, location in ipairs(Config.Shop.locations) do
        local coords = vector3(location.coords.x, location.coords.y, location.coords.z)
        keepers[index] = {}

        lib.points.new({ coords = coords, distance = keeperRange, shopIndex = index, onEnter = keeperEntered, onExit = keeperLeft })

        if Interact.mode == 'textui' then
            lib.points.new({ coords = coords, distance = promptRange, shopIndex = index, onEnter = promptEntered, onExit = promptLeft })
        end

        if Config.Shop.blip.enabled then
            addBlip(coords)
        end
    end
end

---@param resource string
local function cleanup(resource)
    if resource ~= cache.resource then
        return
    end

    if visit then
        local cam = visit.cam
        visit = nil
        clearPreview()
        SetNuiFocus(false, false)
        RenderScriptCams(false, false, 0, true, true)
        if cam and DoesCamExist(cam) then
            DestroyCam(cam, false)
        end
    end

    for index in pairs(keepers) do
        removeKeeper(index)
    end

    for _, blip in ipairs(blips) do
        RemoveBlip(blip)
    end
end

---@param _ any
local function printShopPosition(_)
    local coords = GetEntityCoords(cache.ped)
    lib.print.info(('vec4(%.2f, %.2f, %.2f, %.1f)'):format(coords.x, coords.y, coords.z, GetEntityHeading(cache.ped)))
    Notify('info.shop_pos', 'inform')
end

if Config.Debug then
    RegisterCommand('tf_shoppos', printShopPosition, false)
end

RegisterNUICallback('shop:select', selectKind)
RegisterNUICallback('shop:orbit', orbit)
RegisterNUICallback('shop:zoom', zoom)
RegisterNUICallback('shop:checkout', checkout)
RegisterNUICallback('shop:close', closeFromUi)
AddEventHandler('onResourceStop', cleanup)

if Config.Shop.enabled and #Config.Shop.locations > 0 then
    CreateThread(setupShops)
end
