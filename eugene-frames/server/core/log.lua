Log = {}

local adminTypes = { admin_wipe = true, admin_delete = true, admin_tp = true }
local defaultTypes = { shop_purchase = true, frame_carried = false, frame_style = false }
local sendInterval = 250
local queueLimit = 500
local queue = {}
local queueHead = 1
local queueTail = 0
local dropped = 0
local senderRunning = false

---@return table?
local function getSettings()
    local settings = Config_SV and Config_SV.DiscordLogs
    if type(settings) ~= 'table' or not settings.enabled then
        return nil
    end
    return settings
end

---@param settings table
---@param logType string
---@return string?
local function getWebhook(settings, logType)
    local webhooks = settings.webhooks or {}
    local url

    if adminTypes[logType] then
        url = webhooks.admin
    elseif logType == 'exploit_warning' then
        url = webhooks.exploit
    else
        url = webhooks.player
    end

    if not url or url == '' then
        url = settings.webhook
    end

    return url ~= '' and url or nil
end

---@param settings table
---@param logType string
---@return boolean
local function isEnabled(settings, logType)
    local enabled = type(settings.logTypes) == 'table' and settings.logTypes[logType]
    if enabled == nil then
        enabled = defaultTypes[logType]
    end
    return enabled == true
end

local function ignoreResponse() end

local function drainQueue()
    while queueHead <= queueTail do
        local entry = queue[queueHead]
        queue[queueHead] = nil
        queueHead = queueHead + 1
        PerformHttpRequest(entry.url, ignoreResponse, 'POST', entry.body, { ['Content-Type'] = 'application/json' })
        Wait(sendInterval)
    end

    queueHead, queueTail = 1, 0
    senderRunning = false
end

---@param url string
---@param payload table
local function enqueue(url, payload)
    if queueTail - queueHead + 1 >= queueLimit then
        queue[queueHead] = nil
        queueHead = queueHead + 1
        dropped = dropped + 1
        if dropped == 1 or dropped % 100 == 0 then
            lib.print.warn(('discord log queue full, dropped %d message(s). Turn some logTypes off'):format(dropped))
        end
    end

    queueTail = queueTail + 1
    queue[queueTail] = { url = url, body = json.encode(payload) }

    if not senderRunning then
        senderRunning = true
        CreateThread(drainQueue)
    end
end

---@param playerId integer
---@param prefix string
---@return string?
local function findIdentifier(playerId, prefix)
    for _, identifier in ipairs(GetPlayerIdentifiers(playerId) or {}) do
        if identifier:sub(1, #prefix) == prefix then
            return identifier
        end
    end
    return nil
end

---@param playerId integer
---@return table[]
function Log.PlayerFields(playerId)
    local discord = findIdentifier(playerId, 'discord:')
    local discordId = discord and discord:sub(9)

    return {
        { name = 'Character', value = Bridge.GetCharName(playerId), inline = true },
        { name = 'Player', value = ('%s (%d)'):format(GetPlayerName(playerId) or 'Unknown', playerId), inline = true },
        { name = 'Discord', value = discordId and ('<@%s>'):format(discordId) or 'Not linked', inline = true },
        { name = 'License', value = findIdentifier(playerId, 'license:') or 'Unknown', inline = false },
    }
end

---@class LogEntry
---@field type string key in Config_SV.DiscordLogs.logTypes
---@field title string
---@field playerId? integer
---@field fields? table[]
---@field color? 'success'|'error'|'warning'|'info'
---@field image? string

---@param entry LogEntry
function Log.Send(entry)
    local settings = getSettings()
    if not settings or not isEnabled(settings, entry.type) then
        return
    end

    local url = getWebhook(settings, entry.type)
    if not url then
        return
    end

    local fields = entry.playerId and Log.PlayerFields(entry.playerId) or {}
    for _, field in ipairs(entry.fields or {}) do
        fields[#fields + 1] = field
    end

    local colors = type(settings.colors) == 'table' and settings.colors or {}
    local embed = {
        title = entry.title,
        color = colors[entry.color or 'info'] or 3447003,
        fields = fields,
        footer = { text = ('%s | %s'):format(GetCurrentResourceName(), os.date('%Y-%m-%d %H:%M:%S')) },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }

    if entry.image then
        embed.image = { url = entry.image }
    end

    enqueue(url, {
        username = settings.botName or 'Eugene Frames',
        avatar_url = settings.botAvatar ~= '' and settings.botAvatar or nil,
        embeds = { embed },
    })
end

---@param frame table
---@return table
function Log.FrameField(frame)
    return { name = 'Frame', value = ('#%d %s (%s)'):format(frame.id, frame.kind, frame.model), inline = true }
end

---@param coords vector3
---@return table
function Log.CoordsField(coords)
    return { name = 'Coords', value = ('%.2f, %.2f, %.2f'):format(coords.x, coords.y, coords.z), inline = true }
end

---@param playerId integer
---@param action string
---@param details any
function LogExploit(playerId, action, details)
    lib.print.warn(('exploit check: %s (%d) %s: %s'):format(GetPlayerName(playerId) or '?', playerId, action, tostring(details)))

    Log.Send({
        type = 'exploit_warning',
        title = 'Exploit Warning',
        playerId = playerId,
        color = 'error',
        fields = {
            { name = 'Action', value = action, inline = true },
            { name = 'Details', value = tostring(details), inline = false },
        },
    })
end
