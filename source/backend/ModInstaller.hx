package backend;

import haxe.Json;
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.ProgressEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;
import openfl.net.URLRequestHeader;

/**
 * Downloads a mod archive from a link and unpacks it into the writable
 * `mods/` folder. Works on desktop and on Android (where the APK itself is
 * read-only and the mods folder lives in the app storage directory).
 *
 * Supported inputs:
 *  - direct `.zip` links
 *  - GitHub repository / release links (uses the release `.zip` asset)
 *  - GameBanana mod page links (asks the GameBanana API for the file)
 */
class ModInstaller
{
	public static inline var GITHUB_API:String = 'https://api.github.com';
	public static inline var GAMEBANANA_API:String = 'https://gamebanana.com/apiv11';

	/** Hard cap so a huge archive can't kill the app on a phone. */
	public static inline var MAX_DOWNLOAD_BYTES:Int = 768 * 1024 * 1024;

	static var currentLoader:URLLoader = null;

	public static function isBusy():Bool
		return currentLoader != null;

	/** Stops the download that is currently running, if any. */
	public static function cancel():Void
	{
		if (currentLoader == null) return;
		final loader:URLLoader = currentLoader;
		currentLoader = null;
		try loader.close() catch (e:Dynamic) {}
	}

	/**
	 * Resolves `rawUrl`, downloads the archive and extracts it.
	 * `onDone` receives the name of the new mod folder.
	 */
	public static function install(rawUrl:String, onStatus:String->Void, onProgress:Float->Void, onDone:String->Void, onError:String->Void):Void
	{
		final url:String = prepareUrl(rawUrl);
		if (url.length < 1)
		{
			onError('Paste a mod link first!');
			return;
		}

		onStatus('Looking up the link...');
		resolve(url, function(directUrl:String, suggestedName:String)
		{
			onStatus('Downloading...');
			downloadBytes(directUrl, onProgress, function(bytes:Bytes)
			{
				onStatus('Extracting...');
				try
				{
					final folder:String = extract(bytes, suggestedName);
					Mods.refresh();
					onDone(folder);
				}
				catch (e:Dynamic)
				{
					onError(Std.string(e));
				}
			}, onError);
		}, onError);
	}

	static function prepareUrl(raw:String):String
	{
		var url:String = raw == null ? '' : raw.trim();
		if (url.length < 1) return '';
		final lower:String = url.toLowerCase();
		if (!StringTools.startsWith(lower, 'http://') && !StringTools.startsWith(lower, 'https://'))
			url = 'https://' + url;
		return url;
	}

	/** Figures out the actual downloadable file for pages like GitHub/GameBanana. */
	static function resolve(url:String, done:String->String->Void, fail:String->Void):Void
	{
		final lower:String = url.toLowerCase();

		// A link that already points at a .zip file can be used as-is.
		final pathOnly:String = {
			final q:Int = lower.indexOf('?');
			q >= 0 ? lower.substr(0, q) : lower;
		}
		if (StringTools.endsWith(pathOnly, '.zip'))
		{
			done(url, fileNameFromUrl(url));
			return;
		}

		// GameBanana mod page -> ask the API for the first file.
		final gbPage:EReg = ~/^https?:\/\/(www\.)?gamebanana\.com\/mods\/([0-9]+)/;
		if (gbPage.match(lower))
		{
			final modId:String = gbPage.matched(2);
			downloadText('$GAMEBANANA_API/Mod/$modId/ProfilePage', function(body:String)
			{
				try
				{
					final json:Dynamic = Json.parse(body);
					final files:Array<Dynamic> = Reflect.field(json, '_aFiles');
					if (files == null || files.length < 1)
					{
						fail('That GameBanana mod has no downloadable files.');
						return;
					}

					final file:Dynamic = files[0];
					var direct:String = Reflect.field(file, '_sDownloadUrl');
					if (direct == null || direct.length < 1)
					{
						fail('Could not find a download link on that GameBanana page.');
						return;
					}
					if (StringTools.startsWith(direct, '/')) direct = 'https://gamebanana.com' + direct;

					done(direct, Reflect.field(file, '_sFile'));
				}
				catch (e:Dynamic)
				{
					fail('Could not read the GameBanana API response.');
				}
			}, fail, true);
			return;
		}

		// GitHub repository or release page.
		final gh:EReg = ~/^https?:\/\/(www\.)?github\.com\/([^\/]+)\/([^\/]+)(\/.*)?$/;
		if (gh.match(lower))
		{
			final user:String = gh.matched(2);
			var repo:String = gh.matched(3);
			var tail:String = gh.matched(4);
			if (StringTools.endsWith(repo, '.git')) repo = repo.substr(0, repo.length - 4);
			if (tail == null) tail = '';

			var releaseApi:String = '$GITHUB_API/repos/$user/$repo/releases/latest';
			final tagMatch:EReg = ~/\/releases\/tag\/([^\/?#]+)/;
			if (tagMatch.match(tail))
				releaseApi = '$GITHUB_API/repos/$user/$repo/releases/tags/' + tagMatch.matched(1);

			downloadText(releaseApi, function(body:String)
			{
				try
				{
					final json:Dynamic = Json.parse(body);
					final assets:Array<Dynamic> = Reflect.field(json, 'assets');
					if (assets != null)
					{
						for (asset in assets)
						{
							final name:String = Reflect.field(asset, 'name');
							final link:String = Reflect.field(asset, 'browser_download_url');
							if (name != null && link != null && StringTools.endsWith(name.toLowerCase(), '.zip'))
							{
								done(link, name);
								return;
							}
						}
					}

					final zipball:String = Reflect.field(json, 'zipball_url');
					if (zipball != null)
					{
						done(zipball, repo);
						return;
					}
					fail('No .zip download was found in that GitHub release.');
				}
				catch (e:Dynamic)
				{
					fail('That GitHub link has no release archive to download.');
				}
			}, function(_:String)
			{
				// No releases at all? Try the default branch archive.
				done('https://github.com/$user/$repo/archive/refs/heads/main.zip', repo);
			}, true);
			return;
		}

		// Anything else is treated as a direct download link.
		done(url, fileNameFromUrl(url));
	}

	/** Returns the last part of a URL, used as a fallback mod folder name. */
	static function fileNameFromUrl(url:String):String
	{
		var clean:String = url;
		final q:Int = clean.indexOf('?');
		if (q >= 0) clean = clean.substr(0, q);
		final h:Int = clean.indexOf('#');
		if (h >= 0) clean = clean.substr(0, h);
		final slash:Int = clean.lastIndexOf('/');
		if (slash >= 0) clean = clean.substr(slash + 1);
		try clean = StringTools.urlDecode(clean) catch (e:Dynamic) {}
		return clean;
	}

	static function downloadText(url:String, done:String->Void, fail:String->Void, apiRequest:Bool = false):Void
	{
		final loader:URLLoader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.TEXT;
		currentLoader = loader;
		var called:Bool = false;

		function finish():Void
		{
			called = true;
			if (currentLoader == loader) currentLoader = null;
		}

		loader.addEventListener(Event.COMPLETE, function(_:Event)
		{
			if (called) return;
			final body:String = Std.string(loader.data);
			finish();
			done(body);
		});
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(_:IOErrorEvent)
		{
			if (called) return;
			finish();
			fail('Could not reach the server. Check your internet connection.');
		});
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(_:SecurityErrorEvent)
		{
			if (called) return;
			finish();
			fail('The server refused the request.');
		});

		final request:URLRequest = new URLRequest(url);
		if (apiRequest)
			request.requestHeaders.push(new URLRequestHeader('User-Agent', 'ii5601Engine-ModInstaller'));

		try loader.load(request)
		catch (e:Dynamic)
		{
			if (!called)
			{
				finish();
				fail('That link is not valid.');
			}
		}
	}

	static function downloadBytes(url:String, onProgress:Float->Void, done:Bytes->Void, fail:String->Void):Void
	{
		final loader:URLLoader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.BINARY;
		currentLoader = loader;
		var called:Bool = false;

		function finish():Void
		{
			called = true;
			if (currentLoader == loader) currentLoader = null;
		}

		loader.addEventListener(ProgressEvent.PROGRESS, function(e:ProgressEvent)
		{
			if (called) return;
			if (e.bytesLoaded > MAX_DOWNLOAD_BYTES)
			{
				try loader.close() catch (err:Dynamic) {}
				finish();
				fail('That file is too large to install.');
				return;
			}
			if (e.bytesTotal > 0) onProgress(Math.min(1, e.bytesLoaded / e.bytesTotal));
		});
		loader.addEventListener(Event.COMPLETE, function(_:Event)
		{
			if (called) return;
			final data:Dynamic = loader.data;
			finish();
			if (data == null)
			{
				fail('The download was empty.');
				return;
			}

			final bytes:Bytes = data;
			if (bytes.length < 1)
			{
				fail('The download was empty.');
				return;
			}
			if (bytes.length > MAX_DOWNLOAD_BYTES)
			{
				fail('That file is too large to install.');
				return;
			}
			done(bytes);
		});
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(_:IOErrorEvent)
		{
			if (called) return;
			finish();
			fail('Could not download the file. Check the link and your connection.');
		});
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(_:SecurityErrorEvent)
		{
			if (called) return;
			finish();
			fail('The server refused the download.');
		});

		try loader.load(new URLRequest(url))
		catch (e:Dynamic)
		{
			if (!called)
			{
				finish();
				fail('That link is not valid.');
			}
		}
	}

	/**
	 * Unpacks the archive straight into `mods/<name>/` and returns the
	 * folder name that was created.
	 */
	static function extract(zipBytes:Bytes, ?suggestedName:String):String
	{
		var entries:List<Entry> = null;
		try
		{
			entries = Reader.readZip(new BytesInput(zipBytes));
		}
		catch (e:Dynamic)
		{
			throw 'That link did not return a valid .zip archive.';
		}

		final files:List<Entry> = new List();
		var root:String = null;
		var hasRoot:Bool = true;

		for (entry in entries)
		{
			final name:String = normalizePath(entry.fileName);
			if (name == null || name.length < 1) continue;
			if (StringTools.endsWith(name, '/')) continue;
			if (isJunk(name)) continue;

			final firstSlash:Int = name.indexOf('/');
			if (firstSlash < 0)
				hasRoot = false;
			else
			{
				final first:String = name.substr(0, firstSlash);
				if (root == null) root = first;
				else if (root != first) hasRoot = false;
			}

			entry.fileName = name;
			files.add(entry);
		}

		if (files.length < 1) throw 'The archive was empty.';

		// Only strip the wrapping folder when it really looks like one.
		var strip:String = '';
		if (root != null && hasRoot && !isContentFolder(root)) strip = root + '/';

		final modName:String = strip.length > 0 ? root : sanitizeFolder(suggestedName);
		final folder:String = uniqueModFolder(modName);
		final rootPath:String = Paths.mods(folder);
		createDirs(rootPath);

		var written:Int = 0;
		for (entry in files)
		{
			var rel:String = entry.fileName;
			if (strip.length > 0 && StringTools.startsWith(rel, strip))
				rel = rel.substr(strip.length);
			if (rel.length < 1 || !isSafeRelativePath(rel)) continue;

			final dest:String = rootPath + '/' + rel;
			final dir:String = Path.directory(dest);
			if (dir != null && dir.length > 0) createDirs(dir);

			final data:Bytes = Reader.unzip(entry);
			if (data == null || data.length < 1) continue;

			File.saveBytes(dest, data);
			written++;
		}

		if (written < 1) throw 'No files could be extracted from the archive.';
		return folder;
	}

	static function normalizePath(raw:String):String
	{
		if (raw == null) return '';
		var name:String = StringTools.replace(raw, '\\', '/');
		while (StringTools.startsWith(name, './'))
			name = name.substr(2);
		return name.trim();
	}

	static function isJunk(name:String):Bool
	{
		final lower:String = name.toLowerCase();
		final file:String = lower.substr(lower.lastIndexOf('/') + 1);
		return StringTools.startsWith(lower, '__macosx/')
			|| file == '.ds_store'
			|| file == 'thumbs.db'
			|| file == 'desktop.ini';
	}

	static function isContentFolder(name:String):Bool
	{
		final lower:String = name.toLowerCase();
		return lower == 'data'
			|| lower == 'images'
			|| lower == 'songs'
			|| lower == 'characters'
			|| lower == 'stages'
			|| lower == 'fonts'
			|| lower == 'sounds'
			|| lower == 'music'
			|| lower == 'videos'
			|| lower == 'scripts'
			|| lower == 'shaders'
			|| lower == 'custom_events'
			|| lower == 'custom_notetypes'
			|| StringTools.startsWith(lower, 'week');
	}

	/** Blocks absolute paths and `..` tricks from malicious archives. */
	static function isSafeRelativePath(rel:String):Bool
	{
		if (rel.length < 1 || StringTools.startsWith(rel, '/')) return false;
		if (rel.indexOf(':') >= 0) return false;
		for (part in rel.split('/'))
			if (part == '..' || part == '.') return false;
		return true;
	}

	static function sanitizeFolder(name:String):String
	{
		if (name == null || name == 'null' || name.length < 1) return 'DownloadedMod';

		var clean:String = name.trim();
		final query:Int = clean.indexOf('?');
		if (query >= 0) clean = clean.substr(0, query);
		final hash:Int = clean.indexOf('#');
		if (hash >= 0) clean = clean.substr(0, hash);
		if (StringTools.endsWith(clean.toLowerCase(), '.zip'))
			clean = clean.substr(0, clean.length - 4);

		clean = ~/[\\\/:*?"<>|]/g.replace(clean, '');
		clean = clean.trim();
		while (clean.length > 0 && (StringTools.endsWith(clean, '.') || StringTools.endsWith(clean, ' ')))
			clean = clean.substr(0, clean.length - 1);

		if (clean.length > 64) clean = clean.substr(0, 64);
		if (clean.length < 1) clean = 'DownloadedMod';
		return clean;
	}

	static function uniqueModFolder(base:String):String
	{
		final name:String = sanitizeFolder(base);
		var folder:String = name;
		var i:Int = 2;
		while (FileSystem.exists(Paths.mods(folder)))
		{
			folder = name + '-' + i;
			i++;
		}
		return folder;
	}

	static function createDirs(path:String):Void
	{
		if (path == null || path.length < 1) return;
		if (FileSystem.exists(path)) return;

		final parent:String = Path.directory(path);
		if (parent != null && parent.length > 0 && parent != path) createDirs(parent);

		if (!FileSystem.exists(path))
		{
			try FileSystem.createDirectory(path)
			catch (e:Dynamic) {}
		}
	}
}
