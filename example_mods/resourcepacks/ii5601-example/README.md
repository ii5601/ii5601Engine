# Example Resource Pack

This folder is a starter template. Copy it to the writable `mods/resourcepacks/`
directory, then add assets using the same relative paths the engine requests.

For example, `images/menuBG.png` in this folder replaces the shared
`images/menuBG.png` asset while this pack is active.

An optional `overrides` object in `pack.json` can map a virtual asset path to a
different file inside the pack:

```json
{
  "id": "my-pack",
  "name": "My Pack",
  "description": "Custom menu artwork",
  "version": "1.0.0",
  "overrides": {
    "images/menuBG.png": "artwork/main-menu.png"
  }
}
```

Keep all paths relative to this folder. `..` path segments and absolute
override paths are rejected. Packs only replace assets; they do not execute
scripts.
