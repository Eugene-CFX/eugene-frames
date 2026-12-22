Config = {}

---'standalone' runs with no framework at all. Never auto detected, you have to
---set it yourself. Standalone is always itemless.
---@type 'auto'|'esx'|'qb'|'qbox'|'standalone'
Config.Framework = 'auto'

---'auto' uses whichever targeting resource you run, or a built in [E] prompt if
---you run neither. Neither one is required.
---@type 'auto'|'ox_target'|'qb-target'|'textui'
Config.Interaction = 'ox_target'

---'none' is itemless: placement comes from /placecanvas or the StartPlacement
---export instead of an item. Photos only survive a pickup on ox/qb, the other
---two have nowhere to keep them so WipeOnPickup gets forced on.
---@type 'auto'|'ox_inventory'|'qb-inventory'|'esx'|'none'
Config.Inventory = 'auto'

---Leave empty to follow ox_lib's language (setr ox:locale "de" in server.cfg, and each
---player's own ox_lib setting). Set it to force one language for everyone.
---Shipped: en, es, fr, pt, de. Missing lines fall back to english.
---@type string
Config.Locale = ''

---Enables /tf_shoppos, which prints where you stand as a shop location.
---@type boolean
Config.Debug = false

---@class FramesAdminConfig
---@field ace string add_ace group.admin eugene.frames.admin allow
---@field groups table<string, string[]> group names per framework

---Either one grants it. Admins get /frameadmin plus edit, move, carry and pickup
---on any canvas (standing next to it, like its owner: the panel has a TP).
---@type FramesAdminConfig
Config.Admin = {
    ace = 'eugene.frames.admin',
    groups = {
        esx  = { 'admin', 'superadmin', 'god' },
        qb   = { 'admin', 'god' },
        qbox = { 'admin', 'god' }, -- falls back to the qb list if you empty this
    },
}

---Hosts players can link images from. HTTPS only, direct links, no gifs. Matched
---on the exact host or one subdomain deep, no wildcards.
---@type string[]
Config.AllowedHosts = {
    'i.imgur.com',
    'imgur.com',
    'api.fivemanage.com',
    'r2.fivemanage.com',
    'i.postimg.cc',
    'i.ibb.co',
}

---Photos a player can keep in their collection. They get asked to delete one at
---the cap, nothing is ever dropped silently.
---@type integer
Config.GalleryCap = 50

---true = pickup throws the photo away instead of keeping it in the item.
---@type boolean
Config.WipeOnPickup = false

---@class FramesPlacementLimit
---@field default integer canvases per character, 0 = unlimited
---@field adminBypass boolean admins ignore the limit

---Per character, and a canvas stops counting as soon as its picked up. Lowering
---this never deletes anything, people over the limit just cant place more until
---they pick some up.
---
---Per player overrides go in config_sv.lua, they hold identifiers.
---@type FramesPlacementLimit
Config.PlacementLimit = {
    default     = 10,
    adminBypass = false,
}

---@class FramesColorConfig
---@field presets string[] '#rrggbb' swatches offered in the editor
---@field allowCustom boolean false = presets only, no color picker
---@field allowGlow boolean false = no glow modes at all

---The color frames (eugene_frame_rgb_* on the wall, eugene_frame_rgbdesk_* on a
---stand). Their owner picks the frame color in the editor, and can make it glow:
---steady, pulsing, or cycling through the rainbow.
---@type FramesColorConfig
Config.Colors = {
    presets = {
        '#f2f2ee', '#16161a', '#b0b4ba', '#c9a24a', '#7a4a2a', '#d7263d', '#ff7a1a',
        '#ffd60a', '#30d158', '#34c7b9', '#4c8dff', '#5e5ce6', '#bf5af2', '#ff5fa2',
    },
    allowCustom = true,
    allowGlow   = true,
}

---Anyone can look at a canvas up close (third eye, View). false = owners and
---admins only.
---@type boolean
Config.AllowViewing = true

---Owners can lift a canvas off the wall, walk with it in their hands and hang
---it somewhere else, without it ever going through their inventory.
---@type boolean
Config.AllowCarrying = true

---Text and extra images on top of a photo. Filters are always available.
---Whatever players write is in the photo_transform discord log.
---@type boolean
Config.AllowText = true
---@type boolean
Config.AllowStickers = true

---@class FramesShopLocation
---@field coords vector4 where the shopkeeper stands (x, y, z, heading), as your own position reads there
---@field display? vector4 where the frame on show hangs in the air (default: beside the keeper, facing the customer)

---@class FramesShopConfig
---@field enabled boolean
---@field name string shown at the top of the shop
---@field ped string shopkeeper model
---@field scenario string|false what the keeper does while waiting
---@field blip { enabled: boolean, sprite: integer, color: integer, scale: number, label: string }
---@field locations FramesShopLocation[]
---@field payment { cash: boolean, card: boolean } card = the bank account
---@field maxItems integer frames in one purchase
---@field cooldown integer seconds between two purchases by the same player
---@field prices table<string, integer|false> by item key, false or missing = not sold here

---The frame shop. Talk to the keeper to look at every frame in 3D, fill a cart
---and pay in cash or by card. Needs an inventory (it sells items), so it is off
---in itemless mode whatever this says.
---
---Put a keeper somewhere with a couple of metres of clear space beside them: the
---frame on show hangs there and the camera circles it. Stand where the keeper
---should be and use /tf_shoppos (Config.Debug) to print the vector4 to paste in.
---@type FramesShopConfig
Config.Shop = {
    enabled  = true,
    name     = 'The Frame Gallery',
    ped      = 'a_f_y_business_01',
    scenario = 'WORLD_HUMAN_CLIPBOARD',
    blip     = { enabled = true, sprite = 52, color = 5, scale = 0.8, label = 'Frame Gallery' },

    locations = {
        { coords = vec4(206.74, -192.58, 53.95, 164.4) },
    },

    payment  = { cash = true, card = true },
    maxItems = 10,
    cooldown = 3,

    prices = {
        -- Canvas (slim black)
        ['4x6']   = 60,   ['5x7']   = 80,   ['8x8']   = 100,  ['8x10']  = 120,
        ['11x14'] = 160,  ['12x12'] = 160,  ['16x20'] = 240,  ['20x24'] = 300,
        ['20x30'] = 360,  ['24x36'] = 480,  ['30x40'] = 600,
        -- Gold, and the same carved frame in silver, black and pink
        ['gold_8x10']  = 350,  ['gold_12x12']  = 450,  ['gold_16x20']  = 650,  ['gold_24x36']  = 1200,
        ['silver_8x10'] = 350, ['silver_12x12'] = 450, ['silver_16x20'] = 650, ['silver_24x36'] = 1200,
        ['black_8x10'] = 300,  ['black_12x12'] = 400,  ['black_16x20'] = 600,  ['black_24x36'] = 1100,
        ['pink_8x10']  = 300,  ['pink_12x12']  = 400,  ['pink_16x20']  = 600,  ['pink_24x36']  = 1100,
        -- White
        ['white_8x10'] = 200,  ['white_12x12'] = 260,  ['white_16x20'] = 380,  ['white_24x36'] = 720,
        -- Color (any color, can glow)
        ['rgb_8x10']   = 450,  ['rgb_12x12']   = 550,  ['rgb_16x20']   = 800,  ['rgb_24x36']   = 1500,
        -- Tabletop
        ['desk_4x6']   = 70,   ['desk_5x7']    = 90,   ['desk_6x4']    = 70,   ['desk_5x5']    = 80,
        ['arch_4x6']   = 110,  ['arch_5x7']    = 140,  ['rope_4x6']    = 95,   ['rope_5x7']    = 120,
        ['scallop_4x4'] = 85,  ['scallop_5x5'] = 110,  ['deco_4x6']    = 100,  ['deco_5x7']    = 130,
        ['ruffle_5x7'] = 140,  ['ruffle_8x10'] = 240,
        ['rgbdesk_4x6'] = 120, ['rgbdesk_5x7'] = 150, ['rgbdesk_6x4'] = 120, ['rgbdesk_5x5'] = 130,
    },
}

---Radius canvas props spawn in. Client side and frozen so its cheap. 20 - 150
---@type number
Config.SpawnDistance = 60.0

---Radius photos start rendering in, past it a canvas just shows blank. Clamped
---to SpawnDistance.
---@type number
Config.RenderDistance = 25.0

---How many photo renderers run at once. Each is a browser instance (~30-60mb)
---and the nearest canvases win the slots, the rest show blank til one frees up.
---Raise it for photo heavy builds. 1 - 32
---@type integer
Config.MaxActiveDuis = 8
