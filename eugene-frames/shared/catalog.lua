Catalog = {
    variants = 10,
    tabletopTilt = 12.0,
    maxPlaceDistance = 10.0,
    maxInteractDistance = 5.0,
    pictureTxd = 'eugene_frame_txd',
    atlas = {
        name = 'eugene_frame_rgb_atlas',
        grid = 16,
        glowOffset = 128,
        default = '#ecece8',
    },
    glowModes = { on = true, pulse = true, rainbow = true },
    filters = { bw = true, sepia = true, vintage = true, warm = true, cool = true, noir = true, fade = true, vivid = true },
    fonts = { plain = true, serif = true, script = true, marker = true, type = true, hand = true },
    layerLimits = { max = 8, maxImage = 4, textLength = 80 },
    styles = {
        { key = 'canvas', sizes = { '4x6', '5x7', '8x8', '8x10', '11x14', '12x12', '16x20', '20x24', '20x30', '24x36', '30x40' } },
        { key = 'gold', sizes = { '8x10', '12x12', '16x20', '24x36' } },
        { key = 'silver', sizes = { '8x10', '12x12', '16x20', '24x36' } },
        { key = 'black', sizes = { '8x10', '12x12', '16x20', '24x36' } },
        { key = 'pink', sizes = { '8x10', '12x12', '16x20', '24x36' } },
        { key = 'white', sizes = { '8x10', '12x12', '16x20', '24x36' } },
        { key = 'rgb', sizes = { '8x10', '12x12', '16x20', '24x36' }, colored = true },
        { key = 'desk', sizes = { '4x6', '5x7', '6x4', '5x5' }, tabletop = true },
        { key = 'rgbdesk', sizes = { '4x6', '5x7', '6x4', '5x5' }, tabletop = true, colored = true },
        { key = 'arch', sizes = { '4x6', '5x7' }, tabletop = true },
        { key = 'rope', sizes = { '4x6', '5x7' }, tabletop = true },
        { key = 'scallop', sizes = { '4x4', '5x5' }, tabletop = true },
        { key = 'deco', sizes = { '4x6', '5x7' }, tabletop = true },
        { key = 'ruffle', sizes = { '5x7', '8x10' }, tabletop = true },
    },
    kinds = {},
    keys = {},
    order = {},
    models = {},
    modelKind = {},
    pictureTextures = {},
    rgbCells = {},
}

local v1Kinds = { ['8x8'] = true, ['8x10'] = true, ['11x14'] = true, ['12x12'] = true, ['16x20'] = true, ['20x24'] = true, ['20x30'] = true }
local nextRgbCell = 0

---@param kind table
---@param letter string
local function registerVariant(kind, letter)
    local model = kind.model .. '_' .. letter
    local models = Catalog.models
    models[#models + 1] = model
    Catalog.modelKind[model] = kind.key
    Catalog.pictureTextures[model] = (kind.v1 and 'script_rt_' or 'eugene_pic_') .. model

    if kind.colored then
        Catalog.rgbCells[model] = nextRgbCell
        nextRgbCell = nextRgbCell + 1
    end
end

---@param style table
---@param size string
local function registerKind(style, size)
    local key = style.key == 'canvas' and size or style.key .. '_' .. size
    local width, height = size:match('^(%d+)x(%d+)$')
    local kind = {
        key = key,
        item = 'eugene_frame_' .. key,
        model = 'eugene_frame_' .. key,
        aspect = tonumber(width) / tonumber(height),
        style = style.key,
        size = size,
        tilt = style.tabletop and Catalog.tabletopTilt or 0.0,
        tabletop = style.tabletop == true,
        colored = style.colored == true,
        v1 = v1Kinds[key] == true,
    }

    Catalog.kinds[key] = kind
    Catalog.keys[#Catalog.keys + 1] = key
    Catalog.order[key] = #Catalog.keys

    for index = 1, Catalog.variants do
        registerVariant(kind, string.char(96 + index))
    end
end

for styleIndex = 1, #Catalog.styles do
    local style = Catalog.styles[styleIndex]
    for sizeIndex = 1, #style.sizes do
        registerKind(style, style.sizes[sizeIndex])
    end
end

---@param value any
---@return string?
function Catalog.NormalizeHex(value)
    if type(value) ~= 'string' or not value:match('^#%x%x%x%x%x%x$') then
        return nil
    end
    return value:lower()
end

---@param kindKey string
---@param letter string
---@return string
function Catalog.VariantModel(kindKey, letter)
    return Catalog.kinds[kindKey].model .. '_' .. letter
end
