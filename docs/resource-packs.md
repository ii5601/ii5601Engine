# Resource packs

Resource packs override game resources without being loaded as ordinary mods.
Install a pack as a directory under the writable mods root:

```text
mods/
  resourcepacks/
    my-pack/
      pack.json
      images/
        menuBG.png
      sounds/
        menu/
          confirmMenu.ogg
```

Open **Options → Themes & Packs** to activate or deactivate an installed pack.
Use **Rescan Packs** after copying or removing pack folders. The engine saves
the selected pack and applies asset replacements on the next load; already
visible assets may remain cached until the current state changes.

## Manifest

Every pack needs a `pack.json`:

```json
{
  "id": "my-pack",
  "name": "My Pack",
  "description": "Optional short description",
  "version": "1.0.0",
  "overrides": {
    "images/menuBG.png": "artwork/main-menu.png"
  }
}
```

Only `name`, `description`, `version`, and `overrides` are currently read.
Without an `overrides` entry, a resource is found by mirroring its virtual
asset path beneath the pack directory. Explicit mappings are useful when the
replacement file has a custom name. Paths must be relative to the pack folder;
absolute paths and `..` traversal are rejected.

The active pack is checked after the currently loaded mod's private files and
before globally enabled mods/base-game fallback files. This lets mods keep
their own assets while the resource pack replaces default resources.

The format supports ordinary path-based resources (images, atlas XML/JSON,
audio, text, and data). Some assets cached or loaded outside `Paths` may only
refresh after changing states or restarting.

`example_mods/resourcepacks/ii5601-example/` contains a minimal manifest and
starter notes.
