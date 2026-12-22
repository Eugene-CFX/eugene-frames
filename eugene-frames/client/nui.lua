Nui = {}

---@param key string
---@param kind? 'inform'|'success'|'error'
---@param ... any
function Notify(key, kind, ...)
    lib.notify({ description = locale(key, ...), type = kind or 'inform' })
end

---@param action string
---@param data? any
function Nui.Send(action, data)
    SendNUIMessage({ action = action, data = data })
end

---@param title string
---@param keys { key: string, label: string }[]
function Nui.ShowLegend(title, keys)
    Nui.Send('legend', { title = title, keys = keys })
end

function Nui.HideLegend()
    Nui.Send('legend', nil)
end

---@param response? table
---@return table
function Nui.Result(response)
    if not response then
        return { ok = false, message = locale('error.internal') }
    end

    if response.ok == false then
        response.message = locale(response.error or 'error.internal', table.unpack(response.args or {}))
    end

    return response
end

---@param response? table
---@param successKey? string
---@return any
function Nui.Unwrap(response, successKey)
    if not response or response.ok == false then
        local failure = response or {}
        Notify(failure.error or 'error.internal', 'error', table.unpack(failure.args or {}))
        return nil
    end

    if successKey then
        Notify(successKey, 'success')
    end

    return response.data or true
end

---@param name string
---@param payload? table
---@return table?
function Nui.Call(name, payload)
    local ran, response = pcall(lib.callback.await, name, false, payload)
    return ran and response or nil
end

---@param _ table
---@param respond fun(result: table)
local function sendLocale(_, respond)
    respond({ strings = lib.getLocales(), resource = GetCurrentResourceName() })
end

---@param key string
---@param kind string
---@param args? any[]
local function showNotification(key, kind, args)
    Notify(key, kind, table.unpack(args or {}))
end

local function refreshLocale()
    if type(Config.Locale) == 'string' and Config.Locale ~= '' then
        lib.locale(Config.Locale)
    end
    Nui.Send('locale', lib.getLocales())
end

RegisterNUICallback('ui:ready', sendLocale)
AddEventHandler('ox_lib:setLocale', refreshLocale)
RegisterNetEvent('eugene_frames:client:notified', showNotification)
