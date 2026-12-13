package;

import backend.ModInstaller;
import ModsMenuState.MenuButton;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUIInputText;
import flixel.util.FlxSpriteUtil;
import lime.system.Clipboard;

/**
 * Small panel that lets the player paste a mod link and install it without
 * ever touching a file manager. On Android the link usually comes from the
 * clipboard; on desktop it can be typed as well.
 */
class ModInstallerSubState extends MusicBeatSubstate
{
	/** Set when a mod was extracted so the mods menu can reload itself. */
	public static var justInstalled:Bool = false;

	var input:FlxUIInputText;
	var statusText:FlxText;
	var progressBg:FlxSprite;
	var progressFill:FlxSprite;
	var pasteBtn:MenuButton;
	var installBtn:MenuButton;
	var closeBtn:MenuButton;
	var busy:Bool = false;
	var progressWidth:Int = 0;

	public function new()
	{
		super();
	}

	override function create()
	{
		super.create();

		final overlay:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF000000);
		overlay.alpha = 0.65;
		overlay.scrollFactor.set();
		add(overlay);

		final px:Float = 120;
		final py:Float = 135;
		final pw:Float = 1040;
		final ph:Float = 450;

		final panel:FlxSprite = FlxSpriteUtil.drawRoundRect(new FlxSprite(px, py).makeGraphic(Std.int(pw), Std.int(ph), FlxColor.TRANSPARENT), 0, 0, Std.int(pw),
			Std.int(ph), 18, 18, FlxColor.WHITE);
		panel.color = 0xFF161616;
		panel.alpha = 0.96;
		add(panel);

		final title:FlxText = new FlxText(px + 30, py + 22, pw - 60, 'INSTALL MOD FROM URL', 30);
		title.setFormat(Paths.font('vcr.ttf'), 30, FlxColor.WHITE, LEFT);
		add(title);

		final help:FlxText = new FlxText(px + 30, py + 70, pw - 60,
			'Paste a direct .zip link, a GitHub release/repository link, or a GameBanana mod page link.\nThe archive is unzipped straight into your mods folder.\nOn Android, copy the link in your browser, then tap PASTE.',
			16);
		help.setFormat(Paths.font('vcr.ttf'), 16, 0xFFBBBBBB, LEFT);
		add(help);

		input = new FlxUIInputText(px + 30, py + 155, Std.int(pw - 60), '', 20, FlxColor.BLACK, FlxColor.WHITE);
		input.maxLength = 500;
		input.callback = function(_text:String, action:String)
		{
			if (action == FlxInputText.ENTER_ACTION && !busy) doInstall();
		};
		add(input);

		pasteBtn = new MenuButton(px + 30, py + 215, 180, 70, 'PASTE', null);
		add(pasteBtn);

		installBtn = new MenuButton(px + 220, py + 215, 220, 70, 'INSTALL', null);
		add(installBtn);

		closeBtn = new MenuButton(px + 450, py + 215, 180, 70, 'CLOSE', null);
		add(closeBtn);

		statusText = new FlxText(px + 30, py + 305, pw - 60, 'Ready. Paste a mod link to begin.', 18);
		statusText.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, LEFT);
		add(statusText);

		progressWidth = Std.int(pw - 60);
		progressBg = new FlxSprite(px + 30, py + 360).makeGraphic(progressWidth, 22, 0xFF2B2B2B);
		progressBg.visible = false;
		add(progressBg);

		progressFill = new FlxSprite(px + 30, py + 360).makeGraphic(progressWidth, 22, 0xFF5EE67A);
		progressFill.scale.x = 0;
		progressFill.visible = false;
		add(progressFill);
	}

	override function update(elapsed:Float)
	{
		// Handle clicks/touches ourselves: touch taps don't always trigger the
		// hover check that MenuButton relies on.
		if (FlxG.mouse.justPressed)
		{
			if (pasteBtn != null && FlxG.mouse.overlaps(pasteBtn)) doPaste();
			else if (installBtn != null && FlxG.mouse.overlaps(installBtn)) doInstall();
			else if (closeBtn != null && FlxG.mouse.overlaps(closeBtn)) closeInstaller();
		}

		if (controls.BACK)
		{
			if (busy)
			{
				ModInstaller.cancel();
				setBusy(false);
				showProgress(false);
				setStatus('Cancelled.', 0xFFFFCC66);
			}
			else closeInstaller();
		}

		super.update(elapsed);
	}

	function doPaste():Void
	{
		if (busy) return;

		var clip:String = '';
		try clip = Clipboard.text catch (e:Dynamic) clip = '';
		if (clip == null) clip = '';
		clip = clip.trim();

		if (clip.length < 1)
		{
			setStatus('Clipboard is empty. Copy a mod link first.', 0xFFFF8080);
			return;
		}

		input.text = clip;
		setStatus('Link pasted. Tap INSTALL to download it.', FlxColor.WHITE);
	}

	function doInstall():Void
	{
		if (busy) return;

		var url:String = input.text == null ? '' : input.text.trim();
		if (url.length < 1)
		{
			doPaste();
			url = input.text == null ? '' : input.text.trim();
			if (url.length < 1)
			{
				setStatus('Paste a link first!', 0xFFFF8080);
				return;
			}
		}

		setBusy(true);
		showProgress(true);
		setProgress(0);

		ModInstaller.install(url, function(status:String)
		{
			setStatus(status, FlxColor.WHITE);
		}, function(ratio:Float)
		{
			setProgress(ratio);
			setStatus('Downloading... ' + Std.int(ratio * 100) + '%', FlxColor.WHITE);
		}, function(folder:String)
		{
			setBusy(false);
			showProgress(false);
			justInstalled = true;
			setStatus('Installed "' + folder + '"! Returning to the mod list...', 0xFF7CFF7C);
			new FlxTimer().start(1.6, function(_:FlxTimer) closeInstaller());
		}, function(error:String)
		{
			setBusy(false);
			showProgress(false);
			setStatus('Error: ' + error, 0xFFFF8080);
		});
	}

	function setBusy(value:Bool):Void
	{
		busy = value;
		if (installBtn != null) installBtn.enabled = !value;
		if (pasteBtn != null) pasteBtn.enabled = !value;
		if (input != null) input.alpha = value ? 0.5 : 1;
	}

	function setStatus(text:String, color:FlxColor):Void
	{
		if (statusText == null) return;
		statusText.text = text;
		statusText.color = color;
	}

	function showProgress(visible:Bool):Void
	{
		if (progressBg != null) progressBg.visible = visible;
		if (progressFill != null) progressFill.visible = visible;
	}

	function setProgress(ratio:Float):Void
	{
		if (progressFill == null) return;
		progressFill.scale.x = Math.max(0, Math.min(1, ratio));
	}

	function closeInstaller():Void
	{
		if (busy) ModInstaller.cancel();
		busy = false;
		close();
	}
}
