local repository = 'Eugene-CFX/eugene-frames'
local manifestUrl = ('https://raw.githubusercontent.com/%s/main/eugene-frames/fxmanifest.lua'):format(repository)

---@param text string?
---@return integer[]?
local function parseVersion(text)
    local major, minor, patch = (text or ''):match('^%s*(%d+)%.(%d+)%.?(%d*)')
    if not major then
        return nil
    end
    return { tonumber(major), tonumber(minor), tonumber(patch) or 0 }
end

---@param current integer[]
---@param latest integer[]
---@return boolean
local function isOutdated(current, latest)
    for index = 1, 3 do
        if latest[index] ~= current[index] then
            return latest[index] > current[index]
        end
    end
    return false
end

---@param status integer
---@param body string?
local function compareVersions(status, body)
    if status ~= 200 or not body then
        lib.print.warn(('version check failed (HTTP %s)'):format(tostring(status)))
        return
    end

    local currentText = GetResourceMetadata(cache.resource, 'version', 0)
    local latestText = body:match("%f[%w_]version%s+['\"]([^'\"]+)['\"]")
    local current, latest = parseVersion(currentText), parseVersion(latestText)

    if not current or not latest then
        lib.print.warn('version check failed (could not read a version)')
        return
    end

    if isOutdated(current, latest) then
        lib.print.warn(('update available: %s -> %s, https://github.com/%s'):format(currentText, latestText, repository))
    end
end

if type(Config_SV) == 'table' and Config_SV.VersionCheck == false then
    return
end

PerformHttpRequest(manifestUrl, compareVersions, 'GET')
