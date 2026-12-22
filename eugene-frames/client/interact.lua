Interact = {
    ---@type integer?
    shopIndex = nil,
}

local promptRange = 2.2
local promptShown = false
local nearestId
local watching = false

---@param name string
---@return boolean
local function isStarted(name)
    return GetResourceState(name) == 'started'
end

---@return 'ox_target'|'qb-target'|'textui'
local function resolveMode()
    local wanted = Config.Interaction
    if wanted == 'textui' then
        return 'textui'
    end
    if (wanted == 'auto' or wanted == 'ox_target') and isStarted('ox_target') then
        return 'ox_target'
    end
    if isStarted('qb-target') then
        return 'qb-target'
    end
    if isStarted('ox_target') then
        return 'ox_target'
    end
    return 'textui'
end

Interact.mode = resolveMode()

if Config.Interaction ~= 'auto' and Config.Interaction ~= Interact.mode then
    lib.print.warn(('%s is not running, using %s'):format(Config.Interaction, Interact.mode))
end

---@param entity integer
---@return integer?
local function frameOf(entity)
    local id = Streamer.FrameAt(entity)
    local record = id and World.Get(id)
    if record and not record.carrier and not record.isLocal then
        return id
    end
    return nil
end

---@param id integer
---@return boolean
local function canView(id)
    local record = World.Get(id)
    return record ~= nil and record.photo ~= nil and (Config.AllowViewing or World.CanManage(id))
end

---@param id integer
local function clearPhoto(id)
    local record = World.Get(id)
    if record and record.photo then
        Nui.Unwrap(Nui.Call('eugene_frames:photos:clear', { id = id }), 'success.photo_cleared')
    end
end

---@param id integer
local function pickup(id)
    Nui.Unwrap(Nui.Call('eugene_frames:frames:pickup', { id = id }), 'success.picked_up')
end

---@param id integer
local function view(id)
    Viewer.Start(id)
end

---@param id integer
local function edit(id)
    Editor.Open(id)
end

---@param id integer
local function move(id)
    Placement.Move(id)
end

---@param id integer
local function lift(id)
    Carry.Lift(id)
end

---@param id integer
---@return boolean
local function canManage(id)
    return World.CanManage(id)
end

---@param id integer
---@return boolean
local function canClear(id)
    local record = World.Get(id)
    return record ~= nil and record.photo ~= nil and World.CanManage(id)
end

---@param id integer
---@return boolean
local function canCarry(id)
    return Config.AllowCarrying and World.CanManage(id)
end

---@param id integer
---@return boolean
local function canPickup(id)
    return not World.itemless and World.CanManage(id)
end

---@param id integer
---@return boolean
local function canRemove(id)
    return World.itemless and World.CanManage(id)
end

local actions = {
    { name = 'view', icon = 'eye', distance = 3.0, run = view, allowed = canView },
    { name = 'edit', icon = 'image', run = edit, allowed = canManage },
    { name = 'clear', icon = 'eraser', run = clearPhoto, allowed = canClear },
    { name = 'move', icon = 'arrows-up-down-left-right', run = move, allowed = canManage },
    { name = 'carry', icon = 'people-carry-box', run = lift, allowed = canCarry },
    { name = 'pickup', icon = 'hand', run = pickup, allowed = canPickup },
    { name = 'remove', icon = 'trash', run = pickup, allowed = canRemove },
}

---@param action table
---@return fun(entity: integer): boolean
local function targetCheck(action)
    local function check(entity)
        local id = frameOf(entity)
        return id ~= nil and Session.IsIdle() and action.allowed(id)
    end
    return check
end

---@param action table
---@return fun(id: integer)
local function deferred(action)
    local function run(id)
        local function now()
            action.run(id)
        end
        CreateThread(now)
    end
    return run
end

local function setupOxTarget()
    local options = {}

    for index, action in ipairs(actions) do
        local run = deferred(action)

        local function onSelect(data)
            local id = frameOf(data.entity)
            if id then
                run(id)
            end
        end

        options[index] = {
            name = 'eugene_frames:' .. action.name,
            icon = 'fa-solid fa-' .. action.icon,
            label = locale('target.' .. action.name),
            distance = action.distance or 2.5,
            canInteract = targetCheck(action),
            onSelect = onSelect,
        }
    end

    exports.ox_target:addModel(Catalog.models, options)
end

local function setupQbTarget()
    local options = {}

    for index, action in ipairs(actions) do
        local run = deferred(action)

        local function onAction(entity)
            local id = frameOf(entity)
            if id then
                run(id)
            end
        end

        options[index] = {
            icon = 'fas fa-' .. action.icon,
            label = locale('target.' .. action.name),
            canInteract = targetCheck(action),
            action = onAction,
        }
    end

    exports['qb-target']:AddTargetModel(Catalog.models, { options = options, distance = 2.5 })
end

---@param id integer
local function openMenu(id)
    local options = {}

    for _, action in ipairs(actions) do
        if action.allowed(id) then
            local run = deferred(action)

            local function onSelect()
                run(id)
            end

            options[#options + 1] = { title = locale('target.' .. action.name), icon = action.icon, onSelect = onSelect }
        end
    end

    if #options == 0 then
        return
    end

    lib.registerContext({ id = 'eugene_frames_frame', title = locale('target.menu_title'), options = options })
    lib.showContext('eugene_frames_frame')
end

---@return integer?
local function findNearest()
    local best, bestDistance = nil, promptRange

    for id in pairs(Streamer.Spawned()) do
        local record = World.Get(id)
        local distance = Streamer.Distance(id)
        if record and not record.carrier and not record.isLocal and distance and distance < bestDistance then
            best, bestDistance = id, distance
        end
    end

    return best
end

---@param text? string
local function setPrompt(text)
    if text and not promptShown then
        lib.showTextUI(text)
        promptShown = true
    elseif not text and promptShown then
        lib.hideTextUI()
        promptShown = false
    end
end

local function refreshPrompt()
    local free = Session.IsIdle() and not Carry.IsCarrying() and not lib.getOpenContextMenu()

    if free and Interact.shopIndex then
        nearestId = nil
        setPrompt(locale('shop.textui_prompt'))
        return
    end

    nearestId = free and findNearest() or nil
    setPrompt(nearestId and locale('placement.textui_prompt') or nil)
end

local function watchPrompt()
    while next(Streamer.Spawned()) or Interact.shopIndex do
        refreshPrompt()
        Wait(400)
    end

    nearestId = nil
    setPrompt(nil)
    watching = false
end

function Interact.Wake()
    if Interact.mode == 'textui' and not watching then
        watching = true
        CreateThread(watchPrompt)
    end
end

local function pressInteract()
    if not promptShown then
        return
    end

    setPrompt(nil)

    if Interact.shopIndex then
        Shop.Open(Interact.shopIndex)
    elseif nearestId then
        openMenu(nearestId)
    end
end

local function removeQbTargets()
    local labels = {}
    for index, action in ipairs(actions) do
        labels[index] = locale('target.' .. action.name)
    end
    exports['qb-target']:RemoveTargetModel(Catalog.models, labels)
end

---@param resource string
local function cleanup(resource)
    if resource ~= cache.resource then
        return
    end

    setPrompt(nil)
    if Interact.mode == 'qb-target' then
        pcall(removeQbTargets)
    end
end

if Interact.mode == 'ox_target' then
    setupOxTarget()
elseif Interact.mode == 'qb-target' then
    setupQbTarget()
else
    lib.addKeybind({ name = 'eugene_frames_interact', description = locale('keybind.interact'), defaultKey = 'E', onPressed = pressInteract })
end

AddEventHandler('onResourceStop', cleanup)
