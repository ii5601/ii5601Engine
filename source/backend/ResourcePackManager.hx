package backend;

import flixel.FlxG;
import StringTools;
import sys.FileSystem;
import sys.io.File;
import tjson.TJSON;

/**
 * Manages user-installed resource packs.
 *
 * Packs live under the writable mods root as:
 *   mods/resourcepacks/<pack-id>/
 *   mods/resourcepacks/<pack-id>/pack.json          (manifest)
 *   mods/resourcepacks/<pack-id>/<mirrored paths>    (optional overrides)
 *
 * A pack's `pack.json` looks like:
 *   {
 *     "id": "example_pack",
 *     "name": "Example Pack",
 *     "description": "Replaces menu visuals and note colors.",
 *     "version": "1.0.0",
 *     "overrides": {
 *       "images/menuBG.png": "custom/menuBG.png",
 *       "data/songs/tutorial.json": "songs/tutorial_replaced.json"
 *     }
 *   }
 *
 * The `overrides` map is optional: when omitted, files are resolved by
 * mirroring the requested path directly under the pack folder.
 *
 * The active pack id is persisted in ClientPrefs.data.resourcePack and takes
 * priority over base-game assets (but below the currently loaded mod).
 */
class ResourcePackManager
{
	/** Directory name inside the mods root where packs are stored. */
	public static inline var PACK_SUBDIR:String = 'resourcepacks';

	/** Manifest file name inside each pack. */
	public static inline var PACK_MANIFEST:String = 'pack.json';

	/** Currently active pack, or null if none. */
	public static var activePack:ResourcePack = null;

	/** Whether packs have been scanned at least once. */
	public static var scanned:Bool = false;

	/** All discovered packs (unsorted). */
	public static var packs:Array<ResourcePack> = [];

	/** Callback fired whenever the active pack changes. */
	public static var onChange:Void->Void = null;

	/**
	 * Scans the mods root for resource packs and loads their manifests.
	 * Safe to call multiple times; re-scans only when the mods root changes.
	 */
	public static function scan():Void
	{
		#if MODS_ALLOWED
		var modsRoot:String = Paths.getPrimaryModsRoot();
		var packRoot:String = modsRoot + PACK_SUBDIR + '/';

		if (!FileSystem.exists(packRoot) || !FileSystem.isDirectory(packRoot))
		{
			packs = [];
			activePack = null;
			scanned = true;
			if (onChange != null) onChange();
			return;
		}

		var found:Array<ResourcePack> = [];
		var dirs:Array<String> = Paths.safeReadDirectory(packRoot);
		for (dir in dirs)
		{
			var packDir:String = packRoot + dir + '/';
			if (!FileSystem.isDirectory(packDir))
				continue;
			var pack:ResourcePack = loadPack(dir, packDir);
			if (pack != null)
				found.push(pack);
		}

		packs = found;

		// Re-validate the persisted active pack; fall back to none if missing.
		if (activePack != null && !hasPack(activePack.id))
			activePack = null;

		scanned = true;
		if (onChange != null) onChange();
		#else
		packs = [];
		activePack = null;
		scanned = true;
		if (onChange != null) onChange();
		#end
	}

	/**
	 * Loads a single pack manifest from `packDir`. Returns null on failure.
	 */
	private static function loadPack(id:String, packDir:String):ResourcePack
	{
		var manifestPath:String = packDir + PACK_MANIFEST;
		if (!FileSystem.exists(manifestPath))
			return null;

		var raw:String = null;
		try
		{
			raw = File.getContent(manifestPath);
		}
		catch (e:Dynamic)
		{
			trace('[ResourcePackManager] Failed to read $manifestPath: $e');
			return null;
		}

		var pack:ResourcePack = new ResourcePack();
		pack.id = id;
		pack.dir = packDir;

		try
		{
			var data:Dynamic = TJSON.parse(raw);
			if (data == null)
				return null;

			pack.name = Reflect.hasField(data, 'name') ? Std.string(Reflect.field(data, 'name')) : id;
			pack.description = Reflect.hasField(data, 'description') ? Std.string(Reflect.field(data, 'description')) : '';
			pack.version = Reflect.hasField(data, 'version') ? Std.string(Reflect.field(data, 'version')) : '1.0.0';

			if (Reflect.hasField(data, 'overrides'))
			{
				var overrides:Dynamic = Reflect.field(data, 'overrides');
				for (key in Reflect.fields(overrides))
				{
					var target:String = Std.string(Reflect.field(overrides, key));
					var normalizedKey:String = StringTools.replace(key, '\\', '/');
					var normalizedTarget:String = StringTools.replace(target, '\\', '/');
					// Override paths must remain inside this pack.
					if (normalizedKey.indexOf('..') == -1 && !StringTools.startsWith(normalizedTarget, '/')
						&& normalizedTarget.indexOf('..') == -1)
						pack.overrides.set(normalizedKey, normalizedTarget);
				}
			}
		}
		catch (e:Dynamic)
		{
			trace('[ResourcePackManager] Failed to parse $manifestPath: $e');
			return null;
		}

		return pack;
	}

	/**
	 * Sets the active pack by id (or null to disable). Persists to ClientPrefs
	 * and invalidates asset caches so overrides take effect immediately.
	 */
	public static function setActive(id:String):Void
	{
		var pack:ResourcePack = null;
		if (id != null && id.length > 0)
		{
			for (p in packs)
				if (p.id == id)
				{
					pack = p;
					break;
				}
		}

		if (pack == null)
			id = null;

		if (activePack != null && activePack.id == id)
			return;

		activePack = pack;

		#if MODS_ALLOWED
		ClientPrefs.data.resourcePack = id;
		ClientPrefs.saveSettings();
		#end

		invalidateCaches();

		if (onChange != null) onChange();
	}

	/**
	 * Returns the path to an override file inside the active pack, or null if
	 * the pack doesn't provide one for `virtualPath` (e.g. `images/foo.png`).
	 */
	public static function resolveOverride(virtualPath:String):String
	{
		#if MODS_ALLOWED
		if (activePack == null)
			return null;

		var normalized:String = StringTools.replace(virtualPath, '\\', '/');
		if (!isSafeRelativePath(normalized))
			return null;

		// 1) Explicit override from pack.json's "overrides" map.
		if (activePack.overrides.exists(normalized))
		{
			var target:String = activePack.overrides.get(normalized);
			var fullPath:String = activePack.dir + target;
			if (FileSystem.exists(fullPath))
				return fullPath;
		}

		// 2) Mirrored layout: pack/<virtualPath> directly.
		var mirrorPath:String = activePack.dir + normalized;
		if (FileSystem.exists(mirrorPath))
			return mirrorPath;
		#end
		return null;
	}

	static function isSafeRelativePath(path:String):Bool
	{
		return path != null && path.length > 0 && !StringTools.startsWith(path, '/') && path.indexOf(':') == -1
			&& !path.split('/').contains('..');
	}

	/**
	 * Clears the engine's asset/text caches so the new pack overrides are
	 * picked up on the next load. Call after changing the active pack.
	 */
	public static function invalidateCaches():Void
	{
		#if MODS_ALLOWED
		Paths.clearTempFramesCache();
		Paths.clearStoredMemory();
		#end
		FlxG.log.add('[ResourcePackManager] Caches invalidated.');
	}

	/**
	 * Returns true if a pack with `id` is installed.
	 */
	public static function hasPack(id:String):Bool
	{
		for (pack in packs)
			if (pack.id == id)
				return true;
		return false;
	}

	/**
	 * Returns true if `id` is the active pack.
	 */
	public static function isActive(id:String):Bool
	{
		return activePack != null && activePack.id == id;
	}
}
