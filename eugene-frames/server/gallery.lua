Gallery = {}

local perPage = 24
local queryTimeout = 5000

---@param owner string
---@param page integer
---@return table
function Gallery.Page(owner, page)
    page = math.max(1, page or 1)

    local items, total

    local function onItems(rows)
        items = rows or {}
    end

    local function onTotal(count)
        total = count or 0
    end

    MySQL.query([[
        SELECT `id`, `url`, DATE_FORMAT(`created_at`, '%Y-%m-%d %H:%i') AS `createdAt`
        FROM `eugene_frames_gallery` WHERE `owner` = ?
        ORDER BY `created_at` DESC, `id` DESC LIMIT ? OFFSET ?
    ]], { owner, perPage, (page - 1) * perPage }, onItems)
    MySQL.scalar('SELECT COUNT(*) FROM `eugene_frames_gallery` WHERE `owner` = ?', { owner }, onTotal)

    local deadline = GetGameTimer() + queryTimeout
    while not (items and total) and GetGameTimer() < deadline do
        Wait(0)
    end

    return {
        items = items or {},
        total = total or 0,
        page = page,
        perPage = perPage,
        cap = Config.GalleryCap,
    }
end

---@param owner? string
---@param url string
---@return boolean, string?
function Gallery.Add(owner, url)
    if not owner then
        return false
    end

    local existing = MySQL.scalar.await('SELECT `id` FROM `eugene_frames_gallery` WHERE `owner` = ? AND `url` = ?', { owner, url })
    if existing then
        MySQL.update('UPDATE `eugene_frames_gallery` SET `last_used` = NOW() WHERE `id` = ?', { existing })
        return true
    end

    local count = MySQL.scalar.await('SELECT COUNT(*) FROM `eugene_frames_gallery` WHERE `owner` = ?', { owner }) or 0
    if count >= Config.GalleryCap then
        return false, 'error.gallery_full'
    end

    MySQL.insert.await('INSERT INTO `eugene_frames_gallery` (`owner`, `url`, `last_used`) VALUES (?, ?, NOW()) ON DUPLICATE KEY UPDATE `last_used` = NOW()', { owner, url })

    Log.Send({
        type = 'gallery_add',
        title = 'Gallery Photo Added',
        image = url,
        fields = { { name = 'Owner', value = owner, inline = true }, { name = 'URL', value = url, inline = false } },
    })

    return true
end

---@param owner string
---@param url string
---@return integer
local function clearFramesUsing(owner, url)
    local matched = {}
    for frameId in pairs(Registry.Owned(owner) or {}) do
        local record = Registry.Get(frameId)
        if record and record.photo == url then
            matched[#matched + 1] = record
        end
    end

    for index = 1, #matched do
        Registry.SetPhoto(matched[index], nil, nil)
    end
    return #matched
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function listPage(playerId, data)
    local owner = Bridge.GetIdentifier(playerId)
    if not owner then
        return nil, Api.Fail('error.internal')
    end
    return Gallery.Page(owner, data.page or 1)
end

---@param playerId integer
---@param data table
---@return table?, ApiFailure?
local function deleteEntry(playerId, data)
    local owner = Bridge.GetIdentifier(playerId)
    if not owner then
        return nil, Api.Fail('error.internal')
    end

    local url = MySQL.scalar.await('SELECT `url` FROM `eugene_frames_gallery` WHERE `id` = ? AND `owner` = ?', { data.id, owner })
    if not url then
        return { cleared = 0 }
    end

    MySQL.update.await('DELETE FROM `eugene_frames_gallery` WHERE `id` = ? AND `owner` = ?', { data.id, owner })
    local cleared = clearFramesUsing(owner, url)

    Log.Send({
        type = 'gallery_delete',
        title = 'Gallery Photo Deleted',
        playerId = playerId,
        image = url,
        fields = {
            { name = 'Frames Cleared', value = tostring(cleared), inline = true },
            { name = 'URL', value = url, inline = false },
        },
    })

    return { cleared = cleared }
end

Api.Register('eugene_frames:gallery:list', {
    rate = 'galleryList',
    schema = { page = { type = 'integer', min = 1, max = 10000, optional = true } },
}, listPage)

Api.Register('eugene_frames:gallery:delete', {
    rate = 'galleryDelete',
    schema = { id = { type = 'integer', min = 1 } },
}, deleteEntry)
