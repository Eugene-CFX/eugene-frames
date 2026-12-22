local function open()
    if not Session.Begin('admin') then
        return
    end

    local data = Nui.Unwrap(Nui.Call('eugene_frames:admin:open'))
    if not data then
        Session.End('admin')
        return
    end

    lib.hideTextUI()
    SetNuiFocus(true, true)
    Nui.Send('admin:open', data)
end

local function close()
    if Session.current ~= 'admin' then
        return
    end

    SetNuiFocus(false, false)
    Nui.Send('admin:close')
    Session.End('admin')
end

---@param data table
---@param respond fun(result: table)
local function list(data, respond)
    respond(Nui.Result(Nui.Call('eugene_frames:admin:list', {
        page = math.max(1, math.floor(tonumber(data and data.page) or 1)),
        filters = type(data and data.filters) == 'table' and data.filters or nil,
        sort = type(data and data.sort) == 'table' and data.sort or nil,
    })))
end

---@param name string
---@return fun(data: table, respond: fun(result: table))
local function relayAction(name)
    local function relay(data, respond)
        respond(Nui.Result(Nui.Call(name, { id = math.floor(tonumber(data and data.id) or 0) })))
    end
    return relay
end

---@param data table
---@param respond fun(result: table)
local function teleport(data, respond)
    local response = Nui.Result(Nui.Call('eugene_frames:admin:teleport', { id = math.floor(tonumber(data and data.id) or 0) }))
    respond(response)
    if response.ok then
        close()
    end
end

---@param _ table
---@param respond fun(result: table)
local function closeFromUi(_, respond)
    respond({ ok = true })
    close()
end

---@param resource string
local function cleanup(resource)
    if resource == cache.resource and Session.current == 'admin' then
        SetNuiFocus(false, false)
    end
end

RegisterNetEvent('eugene_frames:client:adminOpened', open)
RegisterNUICallback('admin:list', list)
RegisterNUICallback('admin:teleport', teleport)
RegisterNUICallback('admin:wipe', relayAction('eugene_frames:admin:wipe'))
RegisterNUICallback('admin:delete', relayAction('eugene_frames:admin:delete'))
RegisterNUICallback('admin:close', closeFromUi)
AddEventHandler('onResourceStop', cleanup)
