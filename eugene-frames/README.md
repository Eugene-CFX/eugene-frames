# eugene-frames

The script. Needs [`eugene-frames-props`](../eugene-frames-props) running before it or the frames won't spawn.

Place a frame, set a photo by link, and edit it live on the prop: crop, filters, text, extra images. Color frames get any color and can glow, pulse or cycle the rainbow. Frames can be picked up with the photo kept on the item, carried by hand to a new spot, and viewed up close by anyone.

## Needs

- ox_lib
- oxmysql
- ESX Legacy, QBCore, QBox, or standalone
- ox_inventory, qb-inventory (ps / lj / qs forks work too), or ESX's native inventory
- ox_target or qb-target, optional

Everything is auto detected. If your framework or inventory starts after this resource, set it in `config.lua` instead of `'auto'`.

ESX's native inventory can't store item metadata, so photos get wiped on pickup there. ox and qb keep them.

## server.cfg

```
ensure eugene-frames-props
ensure eugene-frames

add_ace group.admin eugene.frames.admin allow
```

## Items

53 items, one per frame, all named `eugene_frame_<key>` like `eugene_frame_16x20` or `eugene_frame_gold_8x10`. Don't rename them.

| Inventory | File | Where it goes |
| --- | --- | --- |
| ox_inventory | [`install/items/ox_inventory.lua`](install/items/ox_inventory.lua) | `ox_inventory/data/items.lua` |
| qb-inventory | [`install/items/qb-core.lua`](install/items/qb-core.lua) | `qb-core/shared/items.lua` |
| ESX native | [`install/items/esx.sql`](install/items/esx.sql) | run it on your database |

Icons are the 53 pngs in [`install/`](install). Copy them to `ox_inventory/web/images/` or `qb-inventory/html/images/`.

Leave `stack = false` (ox) and `unique = true` (qb) alone. Each frame carries its own photo, and stacking them loses it.

## Database

Tables create and migrate themselves on start. Look for `schema ready` in the console. [`schema.sql`](schema.sql) is there if your host makes you import by hand.

## Commands

| Command | Who | What |
| --- | --- | --- |
| `/frameadmin` | admins | every placed frame with thumbnails, owner, coords. TP, wipe photo, delete |
| `/placecanvas <key>` | everyone | itemless mode only, places a frame without an item |
| `/tf_shoppos` | needs `Config.Debug` | prints where you stand as a shop `vec4` |

## Exports

Server side.

```lua
exports['eugene-frames']:StartPlacement(source, '16x20')
```

Starts placement for a player without an item. Use it from your own shop or reward script in standalone. Returns `false` for a bad key or player.

`useFrame` is the ox_inventory item hook. It's already wired in the item list, you don't call it yourself.

## Config

[`config.lua`](config.lua) is shared and every client downloads it. [`config_sv.lua`](config_sv.lua) is server only: webhooks and per player limit overrides go there.

The ones you'll actually touch:

**Config.Framework / Inventory / Interaction** - auto detected. Interaction ships as `'ox_target'` and falls back to qb-target or the `[E]` prompt if ox_target isn't running. Set them if detection picks the wrong one.

**Config.AllowedHosts** - image hosts players can link from. HTTPS, direct links, no gifs. Discord CDN is left out on purpose because its links expire in about a day.

**Config.PlacementLimit** - frames per character, 10 by default. Bigger limits for specific people go in `Config_SV.PlacementOverrides`.

**Config.Shop** - the shopkeeper. Location, prices per frame, cash and/or card. `enabled = false` if you sell them your own way.

**Config.Colors** - swatches for color frames, plus switches for custom colors and glow.

**Config.AllowViewing / AllowCarrying / AllowText / AllowStickers** - turn those features off.

**Config.SpawnDistance / RenderDistance / MaxActiveDuis** - performance. Each photo being drawn is its own browser instance, so raise `MaxActiveDuis` carefully.

**Config_SV.DiscordLogs** - webhooks per category (player, admin, exploit) and which events post. `photo_set` embeds every photo that goes live, that's your moderation feed.

**Config_SV.VersionCheck** - checks this repo on start and prints `update available` in the console when you're behind. Turn it off if you run a fork.

Bad values print a warning and fall back to a default, they never stop the resource from loading.

## Performance

0.00 ms idle with no frames nearby. Clients only get the frames near them, so 10,000 frames server wide cost a client the same as 50. Frames with no photo never spin up a renderer.

## UI

The NUI is Svelte 5 in [`web/`](web). The built files in `web/dist` are what the server loads, so you only need this if you change the UI.

```
cd web
npm install
npm run build
```

## Full guide

[`install/INSTALL.md`](install/INSTALL.md) has every option, the shop setup, player and admin usage, and a troubleshooting table.
