--- Server only. Never sent to a client, so webhooks and identifiers belong here
--- and not in config.lua.

Config_SV = Config_SV or {}

---On start, checks the GitHub repo for a newer version and prints a console line
---if there is one. Turn it off if you run your own fork.
---@type boolean
Config_SV.VersionCheck = true

---Bigger allowances for specific people, everyone else gets
---Config.PlacementLimit.default. Key can be the character identifier a canvas is
---stored against (ESX identifier / citizenid) or any raw identifier the account
---carries (license:, discord:, steam:). A discord: entry covers every character
---on that account. Highest match wins, 0 = unlimited.
---@type table<string, integer>
Config_SV.PlacementOverrides = {
    -- ['discord:123456789012345678']                     = 25,
    -- ['license:abcdef0123456789abcdef0123456789abcdef'] = 50,
    -- ['char1:abcdef0123456789abcdef0123456789abcdef01'] = 0,
}

---@class FramesDiscordLogs
---@field enabled boolean
---@field webhooks table<string, string> per category, '' falls back to `webhook`
---@field webhook string catch all
---@field botName string
---@field botAvatar string
---@field colors table<string, integer> decimal embed colors
---@field logTypes table<string, boolean> which events get posted

---Posts are queued and rate limited so a busy server doesnt get 429'd.
---@type FramesDiscordLogs
Config_SV.DiscordLogs = {
    enabled = true,

    webhooks = {
        player  = '',   -- frame_placed, frame_moved, frame_pickup, shop_purchase, frame_carried, frame_style, photo_set, photo_transform, photo_dead_link, gallery_add, gallery_delete
        admin   = '',   -- admin_wipe, admin_delete, admin_tp
        exploit = '',   -- exploit_warning
    },
    webhook = '',       -- used for any category left empty above

    botName = 'Eugene Frames',
    botAvatar = '',

    colors = {
        success = 3066993,  -- green
        error   = 15158332, -- red
        warning = 15105570, -- orange
        info    = 3447003,  -- blue
    },

    logTypes = {
        frame_placed    = true,
        frame_moved     = true,
        frame_pickup    = true,
        shop_purchase   = true,     -- what was bought, what was paid, and any refund
        frame_carried   = false,    -- someone lifted a frame to carry it
        frame_style     = false,    -- color / glow change on a color frame
        photo_set       = true,     -- embeds the photo, this is the moderation one
        photo_transform = true,     -- crop, filter, and any text or images added on top (the text is in the log)
        photo_dead_link = true,
        gallery_add     = false,
        gallery_delete  = false,
        admin_wipe      = true,
        admin_delete    = true,
        admin_tp        = true,
        exploit_warning = true,
    },
}
