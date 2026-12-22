Photos = {}

local allowedTypes = { ['image/jpeg'] = true, ['image/png'] = true, ['image/webp'] = true }
local maxImageMb = 8
local maxProbes = 8
local probeWait = 4000
local probeTimeout = 5000
local probeCacheMs = 300000
local probeCacheLimit = 512
local activeProbes = 0
local probeCache = {}
local probeCacheSize = 0
local deadLinks = {}

---@return table
local function defaultTransform()
    return { ox = 0.0, oy = 0.0, scale = 1.0, rot = 0.0, fit = 'cover' }
end

---@param host string
---@return boolean
local function isAllowedHost(host)
    for _, allowed in ipairs(Config.AllowedHosts) do
        if host == allowed then
            return true
        end

        local suffix = '.' .. allowed
        if #host > #suffix and host:sub(-#suffix) == suffix and not host:sub(1, #host - #suffix):find('.', 1, true) then
            return true
        end
    end
    return false
end

---@param url any
---@return boolean, string?, string?
function Photos.CheckUrl(url)
    if type(url) ~= 'string' or #url == 0 or #url > 512 or url:find('[%s%c]') then
        return false, 'error.invalid_url'
    end

    if url:gsub('%%%x%x', ''):find('%%') then
        return false, 'error.invalid_url'
    end

    if url:sub(1, 8):lower() ~= 'https://' then
        return false, 'error.url_not_https'
    end

    local authority = url:sub(9):match('^([^/?#]+)')
    if not authority then
        return false, 'error.invalid_url'
    end

    if authority:find('@', 1, true) then
        return false, 'error.url_has_userinfo'
    end

    if authority:sub(1, 1) == '[' then
        return false, 'error.url_ip_literal'
    end

    local host, port = authority:match('^(.-):(%d+)$')
    if host and port ~= '443' then
        return false, 'error.url_bad_port'
    end

    host = (host or authority):lower()

    if host:match('^%d+%.%d+%.%d+%.%d+$') then
        return false, 'error.url_ip_literal'
    end

    if not isAllowedHost(host) then
        return false, 'error.host_not_allowed', table.concat(Config.AllowedHosts, ', ')
    end

    return true
end

---@param url string
---@param method string
---@param headers? table
---@return table
local function request(url, method, headers)
    local result

    local function onResponse(status, _, responseHeaders)
        result = { status = status or 0, headers = responseHeaders or {} }
    end

    PerformHttpRequest(url, onResponse, method, '', headers or {})

    local deadline = GetGameTimer() + probeTimeout
    while not result do
        if GetGameTimer() >= deadline then
            return { timeout = true }
        end
        Wait(50)
    end
    return result
end

---@param headers table<string, string>
---@return integer?
local function readSize(headers)
    local range = headers['content-range']
    local size = range and tonumber(tostring(range):match('/(%d+)'))
    if size then
        return size
    end

    local length = tonumber(headers['content-length'])
    return length and length > 1 and length or nil
end

---@param url string
---@return boolean, string?, any
local function inspect(url)
    local response = request(url, 'GET', { Range = 'bytes=0-0' })
    if not response.timeout and (response.status == 405 or response.status == 416 or response.status == 501) then
        response = request(url, 'HEAD')
    end

    if response.timeout or response.status < 200 or response.status >= 300 then
        return false, 'error.image_unverified'
    end

    local headers = {}
    for name, value in pairs(response.headers) do
        headers[tostring(name):lower()] = value
    end

    local contentType = tostring(headers['content-type'] or ''):lower():match('^([^;]+)') or ''
    contentType = contentType:gsub('%s', '')

    if contentType == 'image/gif' then
        return false, 'error.image_is_gif'
    end

    if not allowedTypes[contentType] then
        return false, 'error.image_bad_type'
    end

    local size = readSize(headers)
    if size and size > maxImageMb * 1048576 then
        return false, 'error.image_too_large', maxImageMb
    end

    return true
end

local function pruneProbeCache()
    local now = GetGameTimer()
    for url, expires in pairs(probeCache) do
        if expires <= now then
            probeCache[url] = nil
            probeCacheSize = probeCacheSize - 1
        end
    end
end

---@param url string
local function rememberProbe(url)
    if not probeCache[url] then
        if probeCacheSize >= probeCacheLimit then
            pruneProbeCache()
        end
        probeCacheSize = probeCacheSize + 1
    end
    probeCache[url] = GetGameTimer() + probeCacheMs
end

---@param url string
---@return boolean, string?, any
function Photos.Probe(url)
    local cached = probeCache[url]
    if cached and cached > GetGameTimer() then
        return true
    end

    local deadline = GetGameTimer() + probeWait
    while activeProbes >= maxProbes do
        if GetGameTimer() >= deadline then
            return false, 'error.image_unverified'
        end
        Wait(100)
    end

    activeProbes = activeProbes + 1
    local ran, ok, failure, detail = pcall(inspect, url)
    activeProbes = activeProbes - 1

    if not ran then
        lib.print.error(('image probe failed: %s'):format(tostring(ok)))
        return false, 'error.image_unverified'
    end

    if ok then
        rememberProbe(url)
    end
    return ok, failure, detail
end

---@param value any
---@param min number
---@param max number
---@param fallback number
---@return number
local function clampNumber(value, min, max, fallback)
    if type(value) ~= 'number' or value ~= value or value == math.huge or value == -math.huge then
        return fallback
    end
    return math.max(min, math.min(max, value))
end

---@param text any
---@return string?
local function cleanText(text)
    if type(text) ~= 'string' or #text > 4096 then
        return nil
    end

    text = text:gsub('[%c\127]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' or not utf8.len(text) then
        return nil
    end

    if utf8.len(text) > Catalog.layerLimits.textLength then
        text = text:sub(1, utf8.offset(text, Catalog.layerLimits.textLength + 1) - 1)
    end
    return text
end

---@param layer table
---@return table?
local function cleanTextLayer(layer)
    local text = Config.AllowText and cleanText(layer.text)
    if not text then
        return nil
    end

    return {
        k = 'text',
        text = text,
        x = clampNumber(layer.x, -1.0, 1.0, 0.0),
        y = clampNumber(layer.y, -1.0, 1.0, 0.0),
        size = clampNumber(layer.size, 1.0, 40.0, 6.0),
        rot = clampNumber(layer.rot, -180.0, 180.0, 0.0),
        font = Catalog.fonts[layer.font] and layer.font or 'plain',
        color = Catalog.NormalizeHex(layer.color) or '#ffffff',
        align = (layer.align == 'left' or layer.align == 'right') and layer.align or 'center',
        shadow = layer.shadow ~= false,
    }
end

---@param layer table
---@return table?
local function cleanImageLayer(layer)
    if not Config.AllowStickers or not Photos.CheckUrl(layer.url) then
        return nil
    end

    return {
        k = 'img',
        url = layer.url,
        x = clampNumber(layer.x, -1.0, 1.0, 0.0),
        y = clampNumber(layer.y, -1.0, 1.0, 0.0),
        w = clampNumber(layer.w, 0.03, 2.0, 0.3),
        rot = clampNumber(layer.rot, -180.0, 180.0, 0.0),
        opacity = clampNumber(layer.opacity, 0.1, 1.0, 1.0),
    }
end

---@param layers any
---@return table[]?
local function cleanLayers(layers)
    if type(layers) ~= 'table' then
        return nil
    end

    local cleaned = {}
    local images = 0
    local limits = Catalog.layerLimits

    for index = 1, math.min(#layers, 32) do
        local layer = layers[index]
        local result

        if type(layer) == 'table' and layer.k == 'text' then
            result = cleanTextLayer(layer)
        elseif type(layer) == 'table' and layer.k == 'img' and images < limits.maxImage then
            result = cleanImageLayer(layer)
            images = images + (result and 1 or 0)
        end

        if result then
            cleaned[#cleaned + 1] = result
            if #cleaned >= limits.max then
                break
            end
        end
    end

    return #cleaned > 0 and cleaned or nil
end

---@param transform any
---@return table
function Photos.ClampTransform(transform)
    if type(transform) ~= 'table' then
        return defaultTransform()
    end

    return {
        ox = clampNumber(transform.ox, -1.0, 1.0, 0.0),
        oy = clampNumber(transform.oy, -1.0, 1.0, 0.0),
        scale = clampNumber(transform.scale, 0.1, 5.0, 1.0),
        rot = clampNumber(transform.rot, -180.0, 180.0, 0.0),
        fit = transform.fit == 'contain' and 'contain' or 'cover',
        filter = Catalog.filters[transform.filter] and transform.filter or nil,
        layers = cleanLayers(transform.layers),
    }
end

---@param transform table
---@param current? table
---@return boolean, string?, any
local function probeNewLayers(transform, current)
    if not transform.layers then
        return true
    end

    local known = {}
    for _, layer in ipairs(current and current.layers or {}) do
        if layer.k == 'img' then
            known[layer.url] = true
        end
    end

    for _, layer in ipairs(transform.layers) do
        if layer.k == 'img' and not known[layer.url] then
            local ok, failure, detail = Photos.Probe(layer.url)
            if not ok then
                return false, failure, detail
            end
            known[layer.url] = true
        end
    end

    return true
end

---@param transform table
---@return table[]
local function transformFields(transform)
    local fields = {
        { name = 'Composition', value = ('offset %.2f, %.2f  scale %.2f  rotation %.1f  fit %s  filter %s'):format(transform.ox, transform.oy, transform.scale, transform.rot, transform.fit, transform.filter or 'none'), inline = false },
    }

    local texts, urls = {}, {}
    for _, layer in ipairs(transform.layers or {}) do
        if layer.k == 'text' then
            texts[#texts + 1] = layer.text
        else
            urls[#urls + 1] = layer.url
        end
    end

    if #texts > 0 then
        fields[#fields + 1] = { name = 'Text on the photo', value = table.concat(texts, '\n'):sub(1, 1000), inline = false }
    end
    if #urls > 0 then
        fields[#fields + 1] = { name = 'Images on the photo', value = table.concat(urls, '\n'):sub(1, 1000), inline = false }
    end
    return fields
end

---@param frameId integer
function Photos.ForgetDeadLink(frameId)
    deadLinks[frameId] = nil
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function openEditor(playerId, data)
    local record, failure, isAdmin = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    local identifier = Bridge.GetIdentifier(playerId)
    if not identifier then
        return nil, Api.Fail('error.internal')
    end

    return {
        frame = Registry.Lean(record),
        gallery = Gallery.Page(identifier, 1),
        isAdmin = isAdmin == true,
        signature = Bridge.GetCharName(playerId),
    }
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function setPhoto(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    local valid, urlFailure, hosts = Photos.CheckUrl(data.url)
    if not valid then
        return nil, Api.Fail(urlFailure, hosts)
    end

    local reachable, probeFailure, detail = Photos.Probe(data.url)
    if not reachable then
        return nil, Api.Fail(probeFailure, detail)
    end

    record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    local transform = defaultTransform()
    if record.transform then
        transform.filter = record.transform.filter
        transform.layers = record.transform.layers
    end

    Registry.SetPhoto(record, data.url, transform)

    local added, galleryFailure = Gallery.Add(Bridge.GetIdentifier(playerId), data.url)
    if not added and galleryFailure then
        Api.Notify(playerId, galleryFailure, 'inform', Config.GalleryCap)
    end

    Log.Send({
        type = 'photo_set',
        title = 'Photo Set',
        playerId = playerId,
        image = data.url,
        fields = {
            Log.FrameField(record),
            { name = 'Bucket', value = tostring(record.bucket), inline = true },
            Log.CoordsField(record.coords),
            { name = 'URL', value = data.url, inline = false },
        },
    })

    return { url = data.url, transform = transform }
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function clearPhoto(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    local previous = record.photo
    if not previous then
        return nil, Api.Fail('error.validation')
    end

    Registry.SetPhoto(record, nil, nil)

    Log.Send({
        type = 'photo_set',
        title = 'Photo Cleared',
        playerId = playerId,
        image = previous,
        fields = { Log.FrameField(record), { name = 'URL', value = previous, inline = false } },
    })

    return {}
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function saveTransform(playerId, data)
    local record, failure = Frames.Authorize(playerId, data.id)
    if not record then
        return nil, failure
    end

    if not record.photo then
        return nil, Api.Fail('error.validation')
    end

    local transform = Photos.ClampTransform(data.transform)
    local probed, probeFailure, detail = probeNewLayers(transform, record.transform)
    if not probed then
        return nil, Api.Fail(probeFailure, detail)
    end

    record, failure = Frames.Authorize(playerId, data.id)
    if not record or not record.photo then
        return nil, failure or Api.Fail('error.validation')
    end

    MySQL.update.await('UPDATE `eugene_frames` SET `photo_transform` = ? WHERE `id` = ?', { json.encode(transform), record.id })
    record.transform = transform
    Registry.Changed(record)
    Registry.Broadcast(record, 'eugene_frames:client:transformChanged', { id = record.id, transform = transform })

    local fields = transformFields(transform)
    table.move(fields, 1, #fields, 2)
    fields[1] = Log.FrameField(record)

    Log.Send({
        type = 'photo_transform',
        title = 'Photo Composition Saved',
        playerId = playerId,
        image = record.photo,
        fields = fields,
    })

    return { transform = transform }
end

---@param frameId any
local function reportDeadLink(frameId)
    if GetInvokingResource() then
        return
    end

    local playerId = source
    if math.type(frameId) ~= 'integer' or frameId < 1 or deadLinks[frameId] or not Bridge.GetPlayer(playerId) then
        return
    end

    local record = Registry.Get(frameId)
    if not record or not record.photo or GetPlayerRoutingBucket(playerId) ~= record.bucket then
        return
    end

    if #(GetEntityCoords(GetPlayerPed(playerId)) - record.coords) > Config.RenderDistance * 4.0 then
        return
    end

    if not Api.RateLimit(playerId, 'deadLink') then
        return
    end

    deadLinks[frameId] = true
    lib.print.warn(('dead photo link on frame %d: %s'):format(frameId, record.photo))

    Log.Send({
        type = 'photo_dead_link',
        title = 'Photo Dead Link',
        playerId = playerId,
        color = 'warning',
        fields = { Log.FrameField(record), { name = 'URL', value = record.photo, inline = false } },
    })
end

Api.Register('eugene_frames:editor:open', {
    rate = 'editorOpen',
    schema = { id = { type = 'integer', min = 1 } },
}, openEditor)

Api.Register('eugene_frames:photos:set', {
    rate = 'photoSet',
    schema = {
        id = { type = 'integer', min = 1 },
        url = { type = 'string', maxLength = 512 },
    },
}, setPhoto)

Api.Register('eugene_frames:photos:clear', {
    rate = 'photoClear',
    schema = { id = { type = 'integer', min = 1 } },
}, clearPhoto)

Api.Register('eugene_frames:photos:transform', {
    rate = 'photoTransform',
    schema = {
        id = { type = 'integer', min = 1 },
        transform = { type = 'table' },
    },
}, saveTransform)

RegisterNetEvent('eugene_frames:server:deadLinkFound', reportDeadLink)
