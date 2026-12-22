# eugene-frames-props

The frame models for [`eugene-frames`](../eugene-frames). No code, just streamed assets. The script won't place anything without it.

## server.cfg

Has to start before the script.

```
ensure eugene-frames-props
ensure eugene-frames
```

## What's in it

| File | What it is |
| --- | --- |
| `stream/eugene_frame_*.ydr` | 530 frame models |
| `stream/eugene_frame_prop.ytyp` | the archetypes for all 530, loaded through `DLC_ITYP_REQUEST` |
| `stream/eugene_frame_txd.ytd` | one texture dictionary every frame shares |

## Why 530

53 frames, 10 copies of each (`_a` to `_j`). A photo is drawn onto a render target, and render targets bind per model, so two frames on the same model would show the same photo. The script hands each placed frame a copy that nothing nearby is using.

So if more than 10 frames of the same kind sit close together, the furthest ones show blank. Mix kinds or space them out. A gold 16x20 and a canvas 16x20 are different kinds and never clash.

## Why it's separate

Restarting a resource that streams models remounts them every time, and doing that a bunch in one session breaks GTA's streaming memory until props stop spawning. Keeping them here means `restart eugene-frames` is always safe.

Only restart this one if you swap the models, and do a full server restart when you do.

## Don't

- Rename or move any file. The script looks the models up by name.
- Mix files from different versions. Replace the whole folder.
- Merge it into another prop pack.
