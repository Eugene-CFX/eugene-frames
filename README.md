# eugene-frames

![Eugene Frames for FiveM — 53 frames across 14 styles](.github/banner.gif)

Photo frames for FiveM. Place a frame anywhere, put a photo on it from a link, crop it, add text, hang it, carry it, light it up.

![frames](.github/frames.png)

53 frames across 14 styles: slim canvases from 4x6 up to 30x40, carved gold, silver, black and pink, white gallery frames, color frames that can glow, and tabletop frames that stand on a desk or shelf. Comes with a shop to buy them from, an admin panel, and Discord logs.

## Showcase

[![eugene-frames showcase](https://img.youtube.com/vi/VTUPgWBb5j0/maxresdefault.jpg)](https://www.youtube.com/watch?v=VTUPgWBb5j0)

## What's in here

This repo holds two resources and you need both.

| Folder | What it is |
| --- | --- |
| [`eugene-frames`](eugene-frames) | the script |
| [`eugene-frames-props`](eugene-frames-props) | the frame models (530 props) |

They're split so `restart eugene-frames` never remounts the models. Remounting streamed assets over and over in one session wrecks GTA's streaming memory.

## Needs

- ox_lib
- oxmysql
- ESX Legacy, QBCore, QBox, or no framework at all
- ox_inventory, qb-inventory (or a fork), or ESX's own inventory
- ox_target or qb-target if you want third eye. Optional, it falls back to an `[E]` prompt

## server.cfg

Props first.

```
ensure eugene-frames-props
ensure eugene-frames
```

## Quick setup

1. Drop both folders into your resources, in the same category folder if you use one.
2. Add the items for your inventory. They're in [`eugene-frames/install/items`](eugene-frames/install/items).
3. Copy the item icons from [`eugene-frames/install`](eugene-frames/install) into your inventory's image folder.
4. Give admins the ace: `add_ace group.admin eugene.frames.admin allow`
5. Put your webhooks in `eugene-frames/config_sv.lua` if you want logs.
6. Move the shopkeeper in `Config.Shop.locations` to wherever you want the shop.
7. Full server restart. The database tables create themselves.

Each resource has its own README with the details, and the full guide (every config option, troubleshooting) is [`eugene-frames/install/INSTALL.md`](eugene-frames/install/INSTALL.md).

## License

[CC BY-NC 4.0](LICENSE). Don't sell it.
