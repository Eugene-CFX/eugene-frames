# Installing eugene-frames

## Needs

- ox_lib
- oxmysql
- ESX Legacy, QBCore, QBox, or no framework (see [Standalone](#standalone))
- ox_inventory, qb-inventory (ps / lj / qs forks too), or ESX's native inventory
- ox_target or qb-target, optional. Without either you get an `[E]` prompt

## 1. Drop in both folders

You need `eugene-frames` (the script) and `eugene-frames-props` (the models). Put them in the same resources folder, same category folder if you use one.

```
ensure eugene-frames-props
ensure eugene-frames
```

Props have to start first. They're a separate resource because restarting something that streams models remounts them, and doing that a lot in one session breaks GTA's streaming memory. This way `restart eugene-frames` never touches them.

## 2. Database

Nothing to do. The three tables (`eugene_frames`, `eugene_frames_gallery`, `eugene_frames_schema_version`) get created on first start and migrated on later ones. If your host makes you import SQL by hand, use `schema.sql`, it's the same thing the script runs.

## 3. Items

53 items, one per frame. Use the file for your inventory:

| Inventory | File | Paste into |
| --- | --- | --- |
| ox_inventory | `items/ox_inventory.lua` | `ox_inventory/data/items.lua` |
| qb-inventory and forks | `items/qb-core.lua` | `qb-core/shared/items.lua` |
| ESX native | `items/esx.sql` | run it on your database |

For the two Lua files copy the lines between `return {` and the last `}`. Restart the inventory (or qb-core / es_extended) after.

Don't rename the items, the script looks them up by name. And leave these alone:

- ox: `stack = false`, `consume = 0` and the `server = { export = 'eugene-frames.useFrame' }` line. Each frame holds its own photo so they can't stack, the export is how ox tells the script the item got used, and `consume = 1` would eat the frame if you cancel placing it.
- qb: `unique = true` and `useable = true`. Same reason, stacked frames lose their photo.
- ESX: older `items` tables don't have `rare` and `can_remove`. Drop those two columns and their values if yours doesn't. It's an `INSERT IGNORE` so running it twice is fine.

**ESX native can't store item metadata.** So a frame loses its photo (and a color frame its color) when it's picked up. The script forces `Config.WipeOnPickup = true` on that inventory and says so in the console. ox and qb keep everything.

### Icons

The 53 pngs in this folder are named after the items. Copy them to `ox_inventory/web/images/` or `qb-inventory/html/images/` (or your fork's image folder).

### The frames

Every item is `eugene_frame_<key>`. The key is the style plus the size in inches, width x height.

| Style | Key | Sizes |
| --- | --- | --- |
| Canvas, slim black | just the size, `16x20` | 4x6, 5x7, 8x8, 8x10, 11x14, 12x12, 16x20, 20x24, 20x30, 24x36, 30x40 |
| Gold, carved | `gold_` | 8x10, 12x12, 16x20, 24x36 |
| Silver, carved | `silver_` | 8x10, 12x12, 16x20, 24x36 |
| Black, carved | `black_` | 8x10, 12x12, 16x20, 24x36 |
| Pink, carved | `pink_` | 8x10, 12x12, 16x20, 24x36 |
| White gallery | `white_` | 8x10, 12x12, 16x20, 24x36 |
| Color, any color, can glow | `rgb_` | 8x10, 12x12, 16x20, 24x36 |
| Tabletop, slim black | `desk_` | 4x6, 5x7, 6x4, 5x5 |
| Color tabletop | `rgbdesk_` | 4x6, 5x7, 6x4, 5x5 |
| Arched, walnut | `arch_` | 4x6, 5x7 |
| Rope, silver | `rope_` | 4x6, 5x7 |
| Scalloped, round silver | `scallop_` | 4x4, 5x5 |
| Deco, black and gold | `deco_` | 4x6, 5x7 |
| Ruffle, gold | `ruffle_` | 5x7, 8x10 |

Tabletop frames stand on a surface on an easel leg. Everything else hangs on a wall.

## 4. Admins

```
add_ace group.admin eugene.frames.admin allow
```

Framework groups work too, set them in `Config.Admin.groups`. Admins get `/frameadmin` and can edit, move, carry and pick up anyone's frame.

## 5. Discord logs

Optional. Webhooks go in `config_sv.lua`, which never gets sent to clients. You can split them into player, admin and exploit channels, or use the one `webhook` for everything.

`photo_set` embeds every photo that goes up, with the frame id, owner and coords. That's the one to watch for moderation. `photo_transform` posts the crop, filter, any text players wrote and any extra image links. `shop_purchase` posts every purchase, and a red **Refund Failed** post means someone is owed money that couldn't be paid back. `frame_carried`, `frame_style`, `gallery_add` and `gallery_delete` ship off.

## 6. Frame shop

A shopkeeper sells the items for cash or card. Players look at each frame as a real prop, fill a cart and pay. One keeper ships in the city.

1. **Move it.** Set `Config.Debug = true`, stand where the keeper should stand facing the way they should face, run `/tf_shoppos`. It prints a `vec4(...)` in F8. Paste it into `Config.Shop.locations` as `coords` and turn Debug back off. Leave a couple meters clear beside the keeper, the frame on show hangs there.
2. **Price it.** `Config.Shop.prices`, by item key. No price or `false` means it isn't sold.
3. **Payment.** `Config.Shop.payment`, `cash`, `card` (bank) or both.

Don't want it? `Config.Shop.enabled = false` and sell them however you already sell stuff.

The shop needs a framework with money and an item inventory. Without those it stays closed and the console tells you.

## Standalone

No framework at all:

```lua
Config.Framework = 'standalone'
```

You have to set it yourself. It's never auto picked, because falling back to standalone on a server whose framework just started late would save frames against the wrong owner.

What's different:

- Players are identified by their `license:`.
- Admin is the ace only.
- No items, skip step 3. Frames are placed with `/placecanvas <key>` or `exports['eugene-frames']:StartPlacement(source, key)` from your own script.
- Picking a frame up just removes it. The option says **Remove Canvas** and the photo is gone.
- No shop, there's nothing to sell.
- `Config.PlacementLimit` is the only limit.

Everything else (editor, collection, admin panel, logs, routing buckets) works the same.

`StartPlacement` takes the same keys as the items without `eugene_frame_`, like `16x20` or `gold_8x10`, and returns `false` for a bad key or player.

## Config

Everything is in `config.lua` and `config_sv.lua`. Bad values print a warning and use a default, they never stop the resource from loading.

### General

| Setting | Default | What it does |
| --- | --- | --- |
| `Framework` | `'auto'` | `esx`, `qb`, `qbox`, `standalone` |
| `Interaction` | `'ox_target'` | `auto`, `ox_target`, `qb-target`, `textui`. Falls back to whatever is running, then the `[E]` prompt |
| `Inventory` | `'auto'` | `ox_inventory`, `qb-inventory`, `esx`, `none` (itemless) |
| `Locale` | `''` | empty follows ox_lib (`setr ox:locale "de"`). Ships en, es, fr, pt, de |
| `Debug` | `false` | turns on `/tf_shoppos` |
| `GalleryCap` | `50` | photos a player can keep in their collection |
| `WipeOnPickup` | `false` | `true` drops the photo when a frame is picked up |
| `Config_SV.VersionCheck` | `true` | checks GitHub on start and prints `update available` if yours is behind. Turn it off on a fork |

### Image hosts

`Config.AllowedHosts` is a whitelist. HTTPS only, direct image links only, no gifs. Ships with imgur, fivemanage, postimg and ibb.

Discord CDN is left out on purpose. Its links expire after about a day, so every frame using one goes blank. Don't add hosts that do open redirects either, it defeats the whitelist.

### Placement limit

`Config.PlacementLimit.default` is how many frames one character can have out at once. 10 by default, `0` is unlimited. A frame stops counting the moment it's picked up, and one being carried still counts. Lowering it never deletes anything, people over it just can't place more.

`adminBypass` lets admins ignore it. Ships `false`.

Bigger limits for specific people go in `config_sv.lua` so identifiers stay off the client:

```lua
Config_SV.PlacementOverrides = {
    ['discord:123456789012345678'] = 25,
    ['license:abcdef0123456789abcdef0123456789abcdef'] = 50,
    ['char1:abcdef0123456789abcdef0123456789abcdef01'] = 0,
}
```

Keys can be the character identifier (ESX identifier or QB citizenid) or any account identifier (`license:`, `discord:`, `steam:`, `fivem:`). A `discord:` entry covers every character on that account. Highest match wins, `0` is unlimited.

### Color frames

`Config.Colors` is what owners of `rgb_` and `rgbdesk_` frames can pick in the editor's Frame tab.

| Setting | Default | What it does |
| --- | --- | --- |
| `presets` | 14 colors | the swatches, as `'#rrggbb'` |
| `allowCustom` | `true` | `false` is swatches only, no RGB sliders or hex |
| `allowGlow` | `true` | `false` removes Glow, Pulse and Rainbow |

Both are checked server side. Color and glow belong to the frame, not the photo, so they survive pickup even with `WipeOnPickup` on (on ox and qb).

### Features

| Setting | Default | `false` does |
| --- | --- | --- |
| `AllowViewing` | `true` | only owners and admins can use View |
| `AllowCarrying` | `true` | removes Carry |
| `AllowText` | `true` | removes the Text tab |
| `AllowStickers` | `true` | removes the Images tab |

Filters are always on. Text is 80 characters per layer, 8 layers per photo, at most 4 of them images. Extra images go through the same host whitelist as photos.

### Shop

| Setting | Default | What it does |
| --- | --- | --- |
| `enabled` | `true` | `false` removes the keeper, blip and shop |
| `name` | `'The Frame Gallery'` | title in the shop |
| `ped` / `scenario` | `a_f_y_business_01` / `WORLD_HUMAN_CLIPBOARD` | keeper model and idle animation (`false` for none) |
| `blip` | on | `enabled`, `sprite`, `color`, `scale`, `label` |
| `locations` | one | one keeper per entry, `coords = vec4(...)`, optional `display = vec4(...)` for where the frame on show hangs |
| `payment` | cash and card | card takes from the bank |
| `maxItems` | `10` | frames per purchase, 1 to 50 |
| `cooldown` | `3` | seconds between purchases, 0 to 600. Reconnecting doesn't reset it |
| `prices` | all 53 | whole number of 1 or more, by key |

Prices only exist on the server. It checks distance to the keeper, allows one purchase at a time, never takes a balance below zero, and checks the cart fits before charging. Anything the inventory still refuses gets refunded, to the bank if cash has no room.

### Performance

| Setting | Default | Range | Raising it |
| --- | --- | --- | --- |
| `SpawnDistance` | `60.0` | 20 to 150 | spawns frame props from further away |
| `RenderDistance` | `25.0` | 5 to SpawnDistance | draws photos from further away |
| `MaxActiveDuis` | `8` | 1 to 32 | more photos drawn at once. Each one is a browser instance (30 to 60 MB), so go easy |

0.00 ms idle with no frames around. Frames with no photo never start a renderer. All color frames a client can see share one extra browser instance, and their color shows out to `SpawnDistance`.

Clients only get the frames near them, so cost depends on how many are in one area, not how many exist on the server.

### Why 10 of each model

The props resource has 530 models, 10 copies of each of the 53 frames. Photos are drawn onto render targets, which bind per model, so two frames on the same model would show the same photo. The server gives each frame a copy nothing nearby is using.

More than 10 of the same frame close together and the furthest ones show blank. Color frames share their color per model the same way. Mix kinds or spread them out. A gold 16x20 and a canvas 16x20 are different kinds and never clash.

## Using it

**Buying.** Talk to the keeper (third eye, or `E` in textui mode). Drag to turn the camera, scroll to zoom, arrow keys or the filmstrip to switch frames, `Esc` to leave. Pay in cash or by card and the items go straight in your inventory.

**Placing.** Use the item, aim, `E` to place. `G` opens the gizmo for exact positioning. Wall frames snap flush to walls, tabletop frames stand on surfaces. `Backspace` cancels and you keep the item.

**On a placed frame** (third eye, or `E` in textui mode): View, Edit Photo, Clear Photo, Move Frame, Carry, Pick Up. View is for anyone on a frame with a photo. The rest is owner and admins.

**View** is a close up. Mouse to look around, scroll to zoom, `Backspace` / `Esc` / right click to back out, `WASD` to walk off.

**Edit Photo** has four tabs:

- **Photo.** Paste a direct image link or pick one from your collection. Drag, scale and rotate it inside the frame and pick a filter. Remove clears it.
- **Text.** Up to 8 layers, 80 characters each. Quick buttons add your character's name, the street you're on, or the date. Each one has its own position, size, rotation, font, alignment, color and shadow.
- **Images.** Up to 4 extra images on top, each with position, size, rotation and opacity.
- **Frame** (color frames only). Swatches, RGB or hex, and Off / Glow / Pulse / Rainbow.

The frame updates live while you edit. Save keeps it, Cancel reverts. `Ctrl+Z` / `Ctrl+Y` undo and redo, `Q` / `E` rotate what's selected.

**Carry** lifts the frame off the wall into your hands, everyone can see it. `E` to hang it somewhere else, `X` to put it back. You can't sprint, jump, fight or get in a car while carrying. Die, get in a vehicle or disconnect and it goes back where it was. Nobody can touch a frame while it's being carried.

**Collection** keeps every photo you've used, up to `GalleryCap`. Deleting one blanks your own frames showing it, nobody else's.

**Pick Up** puts the frame back in your inventory with the photo, filter, text and images saved on the item. Place it again and it's all back.

**`/frameadmin`** lists every placed frame with a thumbnail, owner, kind, bucket, coords and dates. Search by owner, filter by kind, bucket or has photo, sort any column. Each row has TP (handles routing buckets), Wipe Photo, Delete (no item back), and copy buttons for the identifier and coords.

## Troubleshooting

| Problem | Why |
| --- | --- |
| Frames invisible, model load errors | `eugene-frames-props` isn't started, or started after the script |
| "That image host isn't allowed" | host isn't in `AllowedHosts`, or it's not a direct image link |
| "Couldn't verify that image" | host didn't answer within 5 seconds, or the link is dead |
| Item does nothing | ox: missing the `server.export` line or ox wasn't restarted. qb: missing `useable = true` or qb-core wasn't restarted. ESX: the row isn't in `items` or es_extended wasn't restarted. Also check it's one of the 53 |
| Photo gone after pickup | normal on ESX native, see step 3 |
| Two frames stacked and a photo vanished | ox: `stack = false` missing. qb: `unique = true` missing |
| Console: `no inventory found` | your inventory starts after this resource or it's an unsupported fork. Set `Config.Inventory`. No inventory at all, use standalone |
| Console: `no framework found` | your framework starts after this resource. Set `Config.Framework`, or `'standalone'` if you run none |
| `/placecanvas` doesn't exist | it's itemless only. With an inventory you use the item |
| "You've reached your canvas limit" | that character is at `PlacementLimit.default`. Raise it, add an override, or pick some up |
| `[E]` prompt instead of third eye | neither ox_target nor qb-target was running when you joined. Console says which mode it picked |
| Two frames close together show the same photo | more than 10 of the same kind nearby, see [Why 10 of each model](#why-10-of-each-model) |
| Color frame stuck off-white | off-white is the default until the owner saves a color. If they did: props folder only partly replaced, or more than 10 of that color frame nearby |
| No preview when using a frame, then "Something went wrong" | the props folder is missing that model. Replace the whole folder and fully restart |
| "Glow is turned off on this server" | `Colors.allowGlow = false` |
| "That color isn't available here" | `Colors.allowCustom = false` and the color isn't a preset |
| "Someone is carrying that frame" | it's in someone's hands. It goes back on its own if they die, get in a car or leave |
| "Put down the frame you're carrying first" | `E` to hang it or `X` to put it back |
| No View on someone's frame | it has no photo, or `AllowViewing = false` |
| No Text or Images tab | `AllowText` / `AllowStickers` is `false` |
| No shopkeeper | `Shop.enabled` isn't `true`, the server is itemless, or the location was dropped (check console). The keeper only spawns within 60 m |
| Console: `the frame shop is enabled but closed` | it needs money, an item inventory and a location. On standalone or itemless that's expected, set `Shop.enabled = false` to silence it |
| "You can't afford that" | cash is money on hand, card is the bank |
| "You don't have room to carry that" | inventory can't fit the cart. Nothing was charged, or it was refunded |
| Console: `version check failed` | the server couldn't reach GitHub. Harmless, set `Config_SV.VersionCheck = false` to skip it |
| Extra photo frames in one room show blank | more than `MaxActiveDuis` photos in view. Raise it for photo heavy builds |
