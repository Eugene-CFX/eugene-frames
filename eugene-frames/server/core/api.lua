Api = {
    rates = {
        place = 6,
        placeStart = 12,
        move = 10,
        pickup = 10,
        photoSet = 5,
        photoClear = 10,
        photoTransform = 15,
        frameStyle = 15,
        carry = 10,
        carryPlace = 10,
        carryCancel = 20,
        editorOpen = 10,
        shopOpen = 20,
        shopCheckout = 10,
        galleryList = 30,
        galleryDelete = 10,
        deadLink = 10,
        sync = 30,
        adminOpen = 10,
        adminList = 60,
        adminAction = 30,
    },
}

local worldLimitXY = 20000.0
local worldLimitZ = 5000.0
local buckets = {}

---@class ApiFailure
---@field ok false
---@field error string
---@field args? any[]

---@param key string
---@param ... any
---@return ApiFailure
function Api.Fail(key, ...)
    local failure = { ok = false, error = key }
    if select('#', ...) > 0 then
        failure.args = { ... }
    end
    return failure
end

---@param playerId integer
---@param key string
---@return boolean
function Api.RateLimit(playerId, key)
    local perMinute = Api.rates[key]
    assert(perMinute, ('unknown rate key %s'):format(key))

    local playerBuckets = buckets[playerId]
    if not playerBuckets then
        playerBuckets = {}
        buckets[playerId] = playerBuckets
    end

    local now = GetGameTimer()
    local bucket = playerBuckets[key]

    if not bucket then
        playerBuckets[key] = { tokens = perMinute - 1, updatedAt = now, strikes = 0 }
        return true
    end

    bucket.tokens = math.min(perMinute, bucket.tokens + (now - bucket.updatedAt) * perMinute / 60000)
    bucket.updatedAt = now

    if bucket.tokens < 1 then
        bucket.strikes = bucket.strikes + 1
        if bucket.strikes == perMinute then
            LogExploit(playerId, 'rate:' .. key, ('%d rejected calls over the %d/min cap'):format(bucket.strikes, perMinute))
        end
        return false
    end

    bucket.tokens = bucket.tokens - 1
    bucket.strikes = 0
    return true
end

---@param value any
---@return boolean
local function isFinite(value)
    return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

---@param angle number
---@return number
local function wrapAngle(angle)
    return (angle + 180.0) % 360.0 - 180.0
end

---@param value any
---@param rule table
---@return any, string?
local function readNumber(value, rule)
    if not isFinite(value) then
        return nil, 'not a finite number'
    end
    if rule.type == 'integer' and value ~= math.floor(value) then
        return nil, 'not an integer'
    end
    if (rule.min and value < rule.min) or (rule.max and value > rule.max) then
        return nil, 'out of range'
    end
    return value
end

---@param value any
---@param rule table
---@return any, string?
local function readString(value, rule)
    if type(value) ~= 'string' then
        return nil, 'not a string'
    end
    if rule.maxLength and #value > rule.maxLength then
        return nil, 'too long'
    end
    if rule.enum and not rule.enum[value] then
        return nil, 'not allowed'
    end
    return value
end

---@param value any
---@return vector3?, string?
local function readVector(value)
    if type(value) ~= 'table' then
        return nil, 'not a vector'
    end
    local x, y, z = value.x, value.y, value.z
    if not (isFinite(x) and isFinite(y) and isFinite(z)) then
        return nil, 'not finite'
    end
    return vector3(x, y, z)
end

---@param value any
---@return vector3?, string?
local function readCoords(value)
    local coords, failure = readVector(value)
    if not coords then
        return nil, failure
    end
    if math.abs(coords.x) > worldLimitXY or math.abs(coords.y) > worldLimitXY or math.abs(coords.z) > worldLimitZ then
        return nil, 'outside the world'
    end
    return coords
end

---@param value any
---@return vector3?, string?
local function readRotation(value)
    local rotation, failure = readVector(value)
    if not rotation then
        return nil, failure
    end
    return vector3(wrapAngle(rotation.x), wrapAngle(rotation.y), wrapAngle(rotation.z))
end

local readers = {
    number = readNumber,
    integer = readNumber,
    string = readString,
    coords = readCoords,
    rotation = readRotation,
}

---@param value any
---@param rule table
---@return any, string?
local function readField(value, rule)
    local reader = readers[rule.type]
    if reader then
        return reader(value, rule)
    end
    if type(value) ~= rule.type then
        return nil, 'not a ' .. rule.type
    end
    return value
end

---@param payload any
---@param schema table<string, table>
---@return table?, string?
function Api.Validate(payload, schema)
    if type(payload) ~= 'table' then
        return nil, 'payload is not a table'
    end

    local cleaned = {}

    for field, rule in pairs(schema) do
        local value = payload[field]
        if value == nil then
            if not rule.optional then
                return nil, field .. ' missing'
            end
        else
            local read, failure = readField(value, rule)
            if failure then
                return nil, ('%s %s'):format(field, failure)
            end
            cleaned[field] = read
        end
    end

    return cleaned
end

---@class ApiOptions
---@field rate? string key in Api.rates
---@field admin? boolean
---@field schema? table<string, table>
---@field allowUnloaded? boolean

---@param playerId integer
---@param name string
---@param options ApiOptions
---@param payload any
---@return table?, ApiFailure?
local function checkRequest(playerId, name, options, payload)
    if not options.allowUnloaded and not Bridge.GetPlayer(playerId) then
        return nil, Api.Fail('error.internal')
    end

    if options.admin and not IsFrameAdmin(playerId) then
        LogExploit(playerId, name, 'called an admin callback without admin')
        return nil, Api.Fail('error.no_permission')
    end

    if options.rate and not Api.RateLimit(playerId, options.rate) then
        return nil, Api.Fail('error.rate_limited')
    end

    if not options.schema then
        return payload or {}
    end

    local cleaned, failure = Api.Validate(payload, options.schema)
    if not cleaned then
        LogExploit(playerId, name, failure)
        return nil, Api.Fail('error.validation')
    end

    return cleaned
end

---@param name string
---@param options ApiOptions
---@param handler fun(playerId: integer, payload: table): any, ApiFailure?
function Api.Register(name, options, handler)
    local function respond(playerId, payload)
        local cleaned, rejected = checkRequest(playerId, name, options, payload)
        if not cleaned then
            return rejected
        end

        local ran, data, failure = pcall(handler, playerId, cleaned)
        if not ran then
            lib.print.error(('%s failed: %s'):format(name, tostring(data)))
            return Api.Fail('error.internal')
        end

        return failure or { ok = true, data = data }
    end

    lib.callback.register(name, respond)
end

---@param playerId integer
---@param key string
---@param kind? 'inform'|'success'|'error'
---@param ... any
function Api.Notify(playerId, key, kind, ...)
    TriggerClientEvent('eugene_frames:client:notified', playerId, key, kind or 'inform', { ... })
end

local function forgetBuckets()
    buckets[source] = nil
end

AddEventHandler('playerDropped', forgetBuckets)
