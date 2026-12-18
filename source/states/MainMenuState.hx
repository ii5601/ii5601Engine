package states;

import flixel.FlxObject;
import flixel.effects.FlxFlicker;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import states.editors.MasterEditorMenu;
import options.OptionsState;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.geom.Matrix;
#if mobile
import mobile.backend.MobileScaleMode;
#end

enum MainMenuColumn
{
	LEFT;
	CENTER;
	RIGHT;
}

typedef MenuPoint =
{
	x:Float,
	y:Float
};

class MainMenuState extends MusicBeatState
{
	public static var fnfVersion:String = '0.2.8';
	public static var plusEngineVersion:String = '1.3'; // Nothing interesting =)
	public static var psychEngineVersion:String = "1.0.4 (" + plusEngineVersion + ")"; // This is also used for Discord RPC
	public static var curSelected:Int = 0;
	public static var curColumn:MainMenuColumn = MainMenuColumn.CENTER;

	/** Set to true by TitleState so the menu plays its drop-in intro exactly once. */
	public static var playIntro:Bool = false;

	public var allowMouse:Bool = true; // Turn this off to block mouse movement in menus

	public var menuItems:PlusMainMenuItemGroup;
	public var leftWatermarkText:FlxText;
	public var leftItem:FlxSprite;
	public var rightItem:FlxSprite;

	private var buttons:Array<MainMenuButton> = [];
	private var mousePoint:FlxPoint = FlxPoint.get();
	private var selectedSomethin:Bool = false;
	private var timeNotMoving:Float = 0;

	inline function safeX(x:Float):Float
	{
		#if mobile
		return MobileScaleMode.getHorizontalOffset() + x;
		#else
		return x;
		#end
	}

	inline function safeWidth():Float
	{
		#if mobile
		return MobileScaleMode.getSafeWidth();
		#else
		return FlxG.width;
		#end
	}

	// Kept for compatibility with scripts and the Plus layout.
	public var optionShit:Array<String> = ['story_mode', 'freeplay', #if MODS_ALLOWED 'mods', #end 'credits'];
	public var leftOption:String = #if ACHIEVEMENTS_ALLOWED 'achievements' #else null #end;
	public var rightOption:String = 'options';

	public var camFollow:FlxObject;

	static var showOutdatedWarning:Bool = true;
	static var updateWarningShown:Bool = false;

	override function create()
	{
		final doIntro:Bool = playIntro;
		playIntro = false;
		if (doIntro)
		{
			// Keep the transition continuous with TitleState's logo fly-up.
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
		}
		super.create();

		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence(Language.getPhrase('states.main_menu.presence', 'In the Menus'), null);
		#end

		persistentUpdate = persistentDraw = true;

		// Static blurred ii5601 corridor background. It is loaded once and never
		// scrolls, so transitions cannot reveal a second background layer.
		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuBGii5601'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0, 0);
		// Cover the viewport without stretching the image on non-16:9 windows.
		var coverScale:Float = Math.max(FlxG.width / bg.width, FlxG.height / bg.height) * 1.125;
		bg.setGraphicSize(Std.int(bg.width * coverScale));
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		menuItems = new PlusMainMenuItemGroup();
		add(menuItems);

		createDiagonalMenu();

		var buildLine:String = BuildInfo.versionLine();
		var hasBuildLine:Bool = buildLine.length > 0;
		var versionStackY:Float = FlxG.height - (hasBuildLine ? 104 : 84);

		var engineVer:FlxText = new FlxText(safeX(12), versionStackY, 0,
			Language.getPhrase('states.main_menu.version.ii5601_engine', 'ii5601 Engine v{1}', [BuildInfo.applicationVersion()]), 12);
		engineVer.scrollFactor.set();
		engineVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		leftWatermarkText = engineVer;
		add(engineVer);

		var plusVer:FlxText = new FlxText(safeX(12), versionStackY + 20, 0,
			Language.getPhrase('states.main_menu.version.plus_engine', 'Plus Engine v{1}', [plusEngineVersion]), 12);
		plusVer.scrollFactor.set();
		plusVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(plusVer);

		var psychVer:FlxText = new FlxText(safeX(12), versionStackY + 40, 0,
			Language.getPhrase('states.main_menu.version.psych_engine', 'Psych Engine v{1}', [psychEngineVersion]), 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(psychVer);

		var fnfVer:FlxText = new FlxText(safeX(12), versionStackY + 60, 0,
			Language.getPhrase('states.main_menu.version.friday_night_funkin', "Friday Night Funkin' v{1}", [fnfVersion]), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		leftWatermarkText = fnfVer;
		add(fnfVer);
		if (hasBuildLine)
		{
			var buildVer:FlxText = new FlxText(safeX(12), versionStackY + 80, 0, buildLine, 12);
			buildVer.scrollFactor.set();
			buildVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(buildVer);
		}

		var initialIndex:Int = findButtonIndex('story_mode');
		if (initialIndex < 0)
			initialIndex = firstEnabledIndex();
		if (initialIndex < 0)
			initialIndex = 0;
		selectButton(initialIndex, false);

		if (doIntro)
			playMenuIntro();

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		tryShowOutdatedWarning();
		#end
		#if MODS_ALLOWED
		tryShowModSecurityWarning();
		#end

		addTouchPad('NONE', 'E_X');
	}

	function createDiagonalMenu():Void
	{
		var areaX:Float = safeX(0);
		var areaW:Float = safeWidth();
		var areaH:Float = FlxG.height;
		var bleed:Float = 90;

		var rowIds:Array<Array<String>> = [
			['story_mode', 'freeplay', 'multiplayer'],
			[
				#if ACHIEVEMENTS_ALLOWED
				'achievements',
				#end
				#if MODS_ALLOWED
				'mods',
				#end
				'credits',
				'options'
			]
		];

		// Three slanted boundary lines produce the two diagonal white bands from
		// the reference sketch, with the blurred background showing above/below.
		var topLine = function(x:Float):Float
		{
			var t:Float = (x - areaX) / areaW;
			return areaH * (0.05 + 0.245 * t);
		};
		var midLine = function(x:Float):Float
		{
			var t:Float = (x - areaX) / areaW;
			return areaH * (0.545 + 0.13 * t);
		};
		var bottomLine = function(x:Float):Float
		{
			var t:Float = (x - areaX) / areaW;
			return areaH * (0.815 + 0.19 * t);
		};

		for (rowIndex in 0...rowIds.length)
		{
			var ids:Array<String> = rowIds[rowIndex];
			if (ids.length < 1)
				continue;

			var lineTop = rowIndex == 0 ? topLine : midLine;
			var lineBottom = rowIndex == 0 ? midLine : bottomLine;
			var xStart:Float = areaX - bleed;
			var xEnd:Float = areaX + areaW + bleed;
			var totalSpan:Float = xEnd - xStart;
			var weightSum:Float = Math.max(1, ids.length);

			var topXs:Array<Float> = [xStart];
			var bottomXs:Array<Float> = [xStart];
			var accumulated:Float = 0;
			for (i in 0...ids.length - 1)
			{
				accumulated += 1;
				var boundaryX:Float = xStart + totalSpan * (accumulated / weightSum);
				var rowHeight:Float = lineBottom(boundaryX) - lineTop(boundaryX);
				var shear:Float = rowHeight * 0.19;
				topXs.push(boundaryX);
				bottomXs.push(boundaryX - shear);
			}
			topXs.push(xEnd);
			bottomXs.push(xEnd);

			for (i in 0...ids.length)
			{
				var polygon:Array<MenuPoint> = [
					{x: topXs[i], y: lineTop(topXs[i])},
					{x: topXs[i + 1], y: lineTop(topXs[i + 1])},
					{x: bottomXs[i + 1], y: lineBottom(bottomXs[i + 1])},
					{x: bottomXs[i], y: lineBottom(bottomXs[i])}
				];
				var button:MainMenuButton = createDiagonalButton(ids[i], polygon, rowIndex, i, areaX, areaX + areaW);
				buttons.push(button);
				menuItems.add(button.panelIdle);
			}
		}
	}

	function createDiagonalButton(id:String, polygon:Array<MenuPoint>, row:Int, col:Int, safeMinX:Float, safeMaxX:Float):MainMenuButton
	{
		var minX:Float = polygon[0].x;
		var maxX:Float = polygon[0].x;
		var minY:Float = polygon[0].y;
		var maxY:Float = polygon[0].y;
		for (p in polygon)
		{
			minX = Math.min(minX, p.x);
			maxX = Math.max(maxX, p.x);
			minY = Math.min(minY, p.y);
			maxY = Math.max(maxY, p.y);
		}

		var visibleMinX:Float = Math.max(minX, safeMinX);
		var visibleMaxX:Float = Math.min(maxX, safeMaxX);
		var visibleW:Float = Math.max(64, visibleMaxX - visibleMinX);
		var centerX:Float = (visibleMinX + visibleMaxX) * 0.5;

		// Find the vertical extent of this slanted cell at its visible centre.
		var topEdge:MenuPoint = polygon[0];
		var topEdgeRight:MenuPoint = polygon[1];
		var bottomEdge:MenuPoint = polygon[3];
		var bottomEdgeRight:MenuPoint = polygon[2];
		var edgeT:Float = Math.max(0, Math.min(1, (centerX - topEdge.x) / Math.max(1, topEdgeRight.x - topEdge.x)));
		var edgeBT:Float = Math.max(0, Math.min(1, (centerX - bottomEdge.x) / Math.max(1, bottomEdgeRight.x - bottomEdge.x)));
		var cellTop:Float = topEdge.y + (topEdgeRight.y - topEdge.y) * edgeT;
		var cellBottom:Float = bottomEdge.y + (bottomEdgeRight.y - bottomEdge.y) * edgeBT;
		var cellH:Float = Math.max(80, cellBottom - cellTop);
		var centerY:Float = (cellTop + cellBottom) * 0.5;

		final disabled:Bool = id == 'multiplayer';
		final pad:Int = 14;
		final bx:Float = minX - pad;
		final by:Float = minY - pad;
		final bw:Int = Math.ceil(maxX - minX) + pad * 2;
		final bh:Int = Math.ceil(maxY - minY) + pad * 2;

		final fillIdle:Int = disabled ? 0xFFDCDCDC : FlxColor.WHITE;
		final strokeIdle:Int = disabled ? 0xFF444444 : FlxColor.BLACK;
		final fillSelected:Int = FlxColor.BLACK;
		final strokeSelected:Int = FlxColor.WHITE;

		var idleBitmap:BitmapData = renderPanelBitmap(polygon, bx, by, bw, bh, fillIdle, strokeIdle, 6);
		var selectedBitmap:BitmapData = renderPanelBitmap(polygon, bx, by, bw, bh, fillSelected, strokeSelected, 6);

		var panelIdle:FlxSprite = makeBitmapSprite(bx, by, idleBitmap);
		var panelSelected:FlxSprite = makeBitmapSprite(bx, by, selectedBitmap);
		panelSelected.visible = false;

		// Miniature battle preview composed from the game's own stage, character and UI assets.
		var previewScale:Float = Math.min((visibleW * 0.58) / 16.0, (cellH * 0.50) / 9.0);
		var previewW:Int = Std.int(Math.max(64, previewScale * 16));
		var previewH:Int = Std.int(Math.max(36, previewW * 9 / 16));
		final frameThickness:Int = 4;

		var frame:FlxSprite = new FlxSprite();
		frame.makeGraphic(previewW + frameThickness * 2, previewH + frameThickness * 2, FlxColor.WHITE);
		frame.scrollFactor.set();

		var preview:FlxSprite = new FlxSprite();
		var previewGraphic = Paths.image('mainmenu/preview_$id');
		if (previewGraphic != null)
			preview.loadGraphic(previewGraphic);
		else
			preview.makeGraphic(previewW, previewH, 0xFF222222);
		preview.setGraphicSize(previewW, previewH);
		preview.updateHitbox();
		preview.scrollFactor.set();
		preview.antialiasing = ClientPrefs.data.antialiasing;

		var labelText:String = getButtonLabel(id);
		var maxTextWidth:Float = Math.min(visibleW * 0.80, 320);
		var fontSize:Int = Std.int(Math.min(24, Math.min(maxTextWidth / (Math.max(1, labelText.length) * 0.62), cellH * 0.085)));
		fontSize = Std.int(Math.max(14, fontSize));
		var textLeft:Float = centerX - maxTextWidth * 0.5;
		textLeft = Math.max(safeMinX + 10, Math.min(safeMaxX - 10 - maxTextWidth, textLeft));
		var label:FlxText = new FlxText(textLeft, 0, maxTextWidth, labelText, fontSize);
		label.setFormat(Paths.font("vcr.ttf"), fontSize, disabled ? 0xFF555555 : FlxColor.BLACK, CENTER);
		label.scrollFactor.set();
		label.antialiasing = ClientPrefs.data.antialiasing;

		var sublabel:FlxText = null;
		if (disabled)
		{
			var subText:String = Language.getPhrase('states.main_menu.button.coming_soon', 'COMING SOON');
			var subSize:Int = Std.int(Math.max(11, Math.min(14, fontSize - 5)));
			sublabel = new FlxText(textLeft, 0, maxTextWidth, subText, subSize);
			sublabel.setFormat(Paths.font("vcr.ttf"), subSize, 0xFF555555, CENTER);
			sublabel.scrollFactor.set();
			sublabel.antialiasing = ClientPrefs.data.antialiasing;
		}

		var gap:Float = Math.max(6, cellH * 0.035);
		var subGap:Float = 2;
		var totalContentH:Float = previewH + gap + label.height;
		if (sublabel != null)
			totalContentH += subGap + sublabel.height;
		var contentTop:Float = centerY - totalContentH * 0.5;
		var previewLeft:Float = Math.round(centerX - previewW * 0.5);
		previewLeft = Math.max(visibleMinX + 8, Math.min(visibleMaxX - 8 - previewW, previewLeft));
		frame.x = previewLeft - frameThickness;
		frame.y = contentTop - frameThickness;
		preview.x = previewLeft;
		preview.y = contentTop;
		label.y = contentTop + previewH + gap;
		if (sublabel != null)
			sublabel.y = label.y + label.height + subGap;

		var button:MainMenuButton = new MainMenuButton();
		button.id = id;
		button.row = row;
		button.col = col;
		button.enabled = !disabled;
		button.polygon = polygon;
		button.centerX = centerX;
		button.centerY = centerY;
		button.panelIdle = panelIdle;
		button.panelSelected = panelSelected;
		button.frame = frame;
		button.preview = preview;
		button.label = label;
		button.sublabel = sublabel;
		button.disabledColor = 0xFF555555;
		button.sprites = [panelIdle, panelSelected, frame, preview, label];
		if (sublabel != null)
			button.sprites.push(sublabel);

		for (sprite in button.sprites)
			add(sprite);

		button.setSelected(false);
		return button;
	}

	static function makeBitmapSprite(x:Float, y:Float, bitmap:BitmapData):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y);
		sprite.loadGraphic(bitmap);
		sprite.scrollFactor.set();
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		return sprite;
	}

	static function renderPanelBitmap(polygon:Array<MenuPoint>, offsetX:Float, offsetY:Float, width:Int, height:Int, fillColor:Int,
		strokeColor:Int, strokeWidth:Float):BitmapData
	{
		final supersample:Int = 2;
		var shape:Shape = new Shape();
		var g = shape.graphics;

		g.beginFill(cast fillColor, 1);
		g.moveTo(polygon[0].x - offsetX, polygon[0].y - offsetY);
		for (i in 1...polygon.length)
			g.lineTo(polygon[i].x - offsetX, polygon[i].y - offsetY);
		g.lineTo(polygon[0].x - offsetX, polygon[0].y - offsetY);
		g.endFill();

		g.lineStyle(strokeWidth, cast strokeColor, 1);
		g.moveTo(polygon[0].x - offsetX, polygon[0].y - offsetY);
		for (i in 1...polygon.length)
			g.lineTo(polygon[i].x - offsetX, polygon[i].y - offsetY);
		g.lineTo(polygon[0].x - offsetX, polygon[0].y - offsetY);

		var buffer:BitmapData = new BitmapData(width * supersample, height * supersample, true, 0);
		buffer.draw(shape, new Matrix(supersample, 0, 0, supersample, 0, 0), null, null, null, true);
		var result:BitmapData = new BitmapData(width, height, true, 0);
		result.draw(buffer, new Matrix(1 / supersample, 0, 0, 1 / supersample, 0, 0), null, null, null, true);
		buffer.dispose();
		return result;
	}

	static function getButtonLabel(id:String):String
	{
		var fallback:String = switch (id)
		{
			case 'story_mode': 'STORY MODE';
			case 'freeplay': 'FREEPLAY';
			case 'mods': 'MODS';
			case 'credits': 'CREDITS';
			case 'achievements': 'ACHIEVEMENTS';
			case 'options': 'OPTIONS';
			case 'multiplayer': 'MULTIPLAYER';
			default: id.toUpperCase();
		};
		return Language.getPhrase('states.main_menu.button.$id', fallback);
	}

	/**
	 * Drops every menu panel from above the screen, one after another.
	 * Used together with the logo flying away on the title screen.
	 */
	function playMenuIntro():Void
	{
		for (i in 0...buttons.length)
		{
			var button:MainMenuButton = buttons[i];
			final delay:Float = i * 0.055;
			for (sprite in button.sprites)
			{
				if (sprite == null)
					continue;
				var targetY:Float = sprite.y;
				sprite.y = targetY - FlxG.height - 120;
				sprite.alpha = 0;
				FlxTween.tween(sprite, {y: targetY, alpha: 1}, 0.55, {
					ease: FlxEase.backOut,
					startDelay: delay
				});
			}
		}
	}

	#if MODS_ALLOWED
	function tryShowModSecurityWarning():Void
	{
		if (selectedSomethin || subState != null)
			return;

		var pending:Array<String> = backend.SecurityReview.getPendingMods();
		if (pending.length < 1)
			return;

		persistentUpdate = false;
		openSubState(backend.SecurityReview.createPrompt(pending));
	}
	#end

	#if CHECK_FOR_UPDATES
	function tryShowOutdatedWarning():Void
	{
		if (!showOutdatedWarning || !ClientPrefs.data.checkForUpdates || updateWarningShown || selectedSomethin)
			return;

		if (CoolUtil.hasUpdate && CoolUtil.latestVersion != plusEngineVersion)
		{
			substates.OutdatedSubState.updateVersion = CoolUtil.latestVersion;
			persistentUpdate = false;
			updateWarningShown = true;
			openSubState(backend.ScriptableSubstate.tryCreate('OutdatedSubState', new substates.OutdatedSubState()));
		}
	}
	#end

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		#if CHECK_FOR_UPDATES
		tryShowOutdatedWarning();
		#end

		if (!selectedSomethin && !isMenuInputBlocked())
		{
			var pointerMoved:Bool = false;
			var pointerPressed:Bool = false;
			var pointerX:Float = 0;
			var pointerY:Float = 0;

			if (allowMouse && (FlxG.mouse.justMoved || FlxG.mouse.justPressed))
			{
				var point = FlxG.mouse.getScreenPosition(FlxG.camera, mousePoint);
				pointerX = point.x;
				pointerY = point.y;
				pointerMoved = true;
				if (FlxG.mouse.justPressed)
					pointerPressed = true;
			}

			var touch = FlxG.touches.getFirst();
			if (touch != null && touch.justPressed)
			{
				pointerX = touch.viewX;
				pointerY = touch.viewY;
				pointerMoved = true;
				pointerPressed = true;
			}

			if (pointerMoved)
			{
				FlxG.mouse.visible = true;
				timeNotMoving = 0;
				var hovered:Int = findButtonAt(pointerX, pointerY);
				if (hovered >= 0 && buttons[hovered].enabled && hovered != curSelected)
					selectButton(hovered, true);
			}
			else
			{
				timeNotMoving += elapsed;
				if (timeNotMoving > 2)
					FlxG.mouse.visible = false;
			}

			var activateByPointer:Bool = false;
			if (pointerPressed)
			{
				var clicked:Int = findButtonAt(pointerX, pointerY);
				if (clicked >= 0)
				{
					if (buttons[clicked].enabled)
					{
						if (curSelected != clicked)
							selectButton(clicked, true);
						activateByPointer = true;
					}
					else
					{
						FlxG.sound.play(Paths.sound('cancelMenu'));
					}
				}
			}

			if (!activateByPointer)
			{
				if (controls.UI_LEFT_P)
					moveHorizontal(-1);
				if (controls.UI_RIGHT_P)
					moveHorizontal(1);
				if (controls.UI_UP_P)
					moveVertical(-1);
				if (controls.UI_DOWN_P)
					moveVertical(1);
			}

			var pressedBack:Bool = controls.BACK #if android || FlxG.android.justReleased.BACK #end;
			if (pressedBack)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('TitleState', function() return new TitleState()));
			}
			#if android
			else if (touchPad != null && touchPad.buttonX.justPressed)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				AndroidTools.finishActivity();
				return;
			}
			#end

			if (activateByPointer || (controls.ACCEPT && !isCurrentDisabled()))
			{
				activateSelected();
			}
			else if (controls.justPressed('debug_1') || (touchPad != null && touchPad.buttonE.justPressed))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(backend.ScriptableState.tryCreate('MasterEditorMenu', new MasterEditorMenu()));
			}
		}

		super.update(elapsed);
	}

	function isCurrentDisabled():Bool
	{
		if (curSelected < 0 || curSelected >= buttons.length)
			return true;
		return !buttons[curSelected].enabled;
	}

	function findButtonAt(x:Float, y:Float):Int
	{
		for (i in 0...buttons.length)
		{
			if (isPointInPolygon(x, y, buttons[i].polygon))
				return i;
		}
		return -1;
	}

	static function isPointInPolygon(px:Float, py:Float, polygon:Array<MenuPoint>):Bool
	{
		var inside:Bool = false;
		var j:Int = polygon.length - 1;
		for (i in 0...polygon.length)
		{
			var xi:Float = polygon[i].x;
			var yi:Float = polygon[i].y;
			var xj:Float = polygon[j].x;
			var yj:Float = polygon[j].y;
			var intersect:Bool = ((yi > py) != (yj > py)) && (px < (xj - xi) * (py - yi) / (yj - yi) + xi);
			if (intersect)
				inside = !inside;
			j = i;
		}
		return inside;
	}

	function findButtonIndex(id:String):Int
	{
		for (i in 0...buttons.length)
		{
			if (buttons[i].id == id)
				return i;
		}
		return -1;
	}

	function firstEnabledIndex():Int
	{
		for (i in 0...buttons.length)
		{
			if (buttons[i].enabled)
				return i;
		}
		return -1;
	}

	function selectButton(index:Int, playSound:Bool = true):Void
	{
		if (index < 0 || index >= buttons.length)
			return;
		if (!buttons[index].enabled)
			return;

		var changed:Bool = index != curSelected;
		curSelected = index;
		for (i in 0...buttons.length)
			buttons[i].setSelected(i == index);
		if (changed && playSound)
			FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function moveHorizontal(direction:Int):Void
	{
		if (curSelected < 0 || curSelected >= buttons.length)
			return;
		var row:Int = buttons[curSelected].row;
		var rowIndexes:Array<Int> = rowIndexesFor(row);
		var pos:Int = rowIndexes.indexOf(curSelected);
		if (pos < 0)
			return;
		for (step in 1...rowIndexes.length + 1)
		{
			var newPos:Int = (pos + direction * step % rowIndexes.length + rowIndexes.length) % rowIndexes.length;
			var candidate:Int = rowIndexes[newPos];
			if (candidate != curSelected && buttons[candidate].enabled)
			{
				selectButton(candidate, true);
				return;
			}
		}
	}

	function moveVertical(direction:Int):Void
	{
		if (curSelected < 0 || curSelected >= buttons.length)
			return;
		var current:MainMenuButton = buttons[curSelected];
		var targetRow:Int = direction < 0 ? 0 : 1;
		if (current.row == targetRow)
			return;
		var bestIndex:Int = -1;
		var bestDistance:Float = Math.POSITIVE_INFINITY;
		for (i in 0...buttons.length)
		{
			var candidate:MainMenuButton = buttons[i];
			if (candidate.row != targetRow || !candidate.enabled)
				continue;
			var distance:Float = Math.abs(candidate.centerX - current.centerX);
			if (distance < bestDistance)
			{
				bestDistance = distance;
				bestIndex = i;
			}
		}
		if (bestIndex >= 0)
			selectButton(bestIndex, true);
	}

	function rowIndexesFor(row:Int):Array<Int>
	{
		var result:Array<Int> = [];
		for (i in 0...buttons.length)
		{
			if (buttons[i].row == row)
				result.push(i);
		}
		return result;
	}

	function activateSelected():Void
	{
		if (selectedSomethin || curSelected < 0 || curSelected >= buttons.length)
			return;
		var button:MainMenuButton = buttons[curSelected];
		if (!button.enabled)
			return;

		selectedSomethin = true;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		FlxG.mouse.visible = false;

		var flickerTarget:FlxSprite = button.preview;
		FlxFlicker.flicker(flickerTarget, 1, 0.06, false, false, function(flick:FlxFlicker)
		{
			switch (button.id)
			{
				case 'story_mode':
					MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('StoryMenuState', function() return new StoryMenuState()));
				case 'freeplay':
					MusicBeatState.switchState(FreeplayStateSelector.create());
				case 'mods':
					#if MODS_ALLOWED
					MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('ModsMenuState', function() return new ModsMenuState()));
					#end
				case 'achievements':
					#if ACHIEVEMENTS_ALLOWED
					MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('AchievementsMenuState', function() return new AchievementsMenuState()));
					#end
				case 'credits':
					MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('CreditsState', function() return new CreditsState()));
				case 'options':
					MusicBeatState.switchState(backend.ScriptableState.tryCreateLazy('OptionsState', function() return new OptionsState()));
					OptionsState.onPlayState = false;
					if (PlayState.SONG != null)
					{
						Reflect.setField(PlayState.SONG, 'arrowSkin', null);
						Reflect.setField(PlayState.SONG, 'splashSkin', null);
						PlayState.stageUI = 'normal';
					}
				default:
					trace('Menu Item ${button.id} doesn\'t do anything');
					selectedSomethin = false;
					button.label.visible = true;
			}
		});

		for (i in 0...buttons.length)
		{
			if (i == curSelected)
				continue;
			for (sprite in buttons[i].sprites)
			{
				if (sprite != null)
					FlxTween.tween(sprite, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
			}
		}
	}

	function isMenuInputBlocked():Bool
	{
		if (menuItems == null)
			return false;
		return Reflect.field(menuItems, 'enabled') == false || Reflect.field(menuItems, 'busy') == true;
	}
}

class MainMenuButton
{
	public var id:String;
	public var row:Int;
	public var col:Int;
	public var enabled:Bool;
	public var polygon:Array<MenuPoint>;
	public var centerX:Float;
	public var centerY:Float;
	public var panelIdle:FlxSprite;
	public var panelSelected:FlxSprite;
	public var frame:FlxSprite;
	public var preview:FlxSprite;
	public var label:FlxText;
	public var sublabel:FlxText;
	public var sprites:Array<FlxSprite> = [];
	public var disabledColor:Int = 0xFF555555;

	public function new() {}

	public function setSelected(selected:Bool):Void
	{
		if (selected && !enabled)
			selected = false;
		panelIdle.visible = !selected;
		panelSelected.visible = selected;
		if (frame != null)
			frame.color = selected ? FlxColor.WHITE : (enabled ? 0xFF111111 : disabledColor);
		if (preview != null)
		{
			preview.color = selected ? FlxColor.WHITE : (enabled ? 0xFFF2F2F2 : 0xFFA8A8A8);
			preview.alpha = enabled ? 1 : 0.9;
		}
		var contentColor:Int = selected ? FlxColor.WHITE : (enabled ? FlxColor.BLACK : disabledColor);
		label.color = contentColor;
		if (sublabel != null)
			sublabel.color = contentColor;
	}
}

class PlusMainMenuItemGroup extends FlxTypedGroup<FlxSprite>
{
	public function new()
	{
		super();
	}

	public function addItem(id:String, item:FlxSprite):FlxSprite
	{
		return add(item);
	}
}
