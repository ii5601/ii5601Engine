package backend;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import openfl.Assets;
import openfl.display.DisplayObject;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.geom.ColorTransform;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import openfl.utils.AssetType;

/**
 * Global on-screen controller used by the Android build (and optionally by
 * desktop builds for testing). It is registered as a Flixel plugin, so it
 * survives state changes.
 *
 * The pad is drawn with plain OpenFL display objects that live directly on the
 * game sprite, above every Flixel camera. This keeps it independent from state
 * and substate cameras and avoids the tile-render quirks of runtime cameras,
 * while still using the normal Flixel mouse/touch coordinates for input.
 *
 * The four direction buttons feed BOTH `NOTE_*` and `UI_*` actions, which is
 * exactly what makes the same pad usable for gameplay and for moving around
 * menus. The extra buttons drive ACCEPT, BACK and PAUSE.
 *
 * Everything is configurable from the Controls tab (Pad Settings):
 * visibility, arrows vs. invisible hitboxes, opacity, size, menu buttons and a
 * drag-and-drop editor for the layout.
 */
class MobileControls extends FlxBasic
{
	public static final BASE_SIZE:Float = 92;

	public static final ACTION_LEFT:Int = 0;
	public static final ACTION_DOWN:Int = 1;
	public static final ACTION_UP:Int = 2;
	public static final ACTION_RIGHT:Int = 3;
	public static final ACTION_ACCEPT:Int = 4;
	public static final ACTION_BACK:Int = 5;
	public static final ACTION_PAUSE:Int = 6;

	static final ACTIONS:Array<String> = ['left', 'down', 'up', 'right', 'accept', 'back', 'pause'];
	static final GLYPHS:Array<String> = ['<', 'v', '^', '>', 'A', 'B', 'II'];
	static final COLORS:Array<FlxColor> = [
		0xFF3FA9FF, 0xFF3FA9FF, 0xFF3FA9FF, 0xFF3FA9FF,
		0xFF3CC85A, 0xFFFF4D4D, 0xFFFFAA33
	];

	public static var instance:MobileControls = null;

	/** Set while the drag-and-drop layout editor is open. */
	public static var editing:Bool = false;

	// Held states consumed by `Controls.hx`.
	public static var left:Bool = false;
	public static var down:Bool = false;
	public static var up:Bool = false;
	public static var right:Bool = false;
	public static var accept:Bool = false;
	public static var back:Bool = false;
	public static var pause:Bool = false;

	// Edge states consumed by `Controls.hx`.
	public static var leftP:Bool = false;
	public static var downP:Bool = false;
	public static var upP:Bool = false;
	public static var rightP:Bool = false;
	public static var acceptP:Bool = false;
	public static var backP:Bool = false;
	public static var pauseP:Bool = false;

	public static var leftR:Bool = false;
	public static var downR:Bool = false;
	public static var upR:Bool = false;
	public static var rightR:Bool = false;
	public static var acceptR:Bool = false;
	public static var backR:Bool = false;
	public static var pauseR:Bool = false;

	static var held:Array<Bool> = [false, false, false, false, false, false, false];
	static var prevHeld:Array<Bool> = [false, false, false, false, false, false, false];

	static var fontName:String = null;

	var buttons:Array<PadButton> = [];
	var padLayer:Sprite = null;

	var dragIndex:Int = -1;
	var dragOffsetX:Float = 0;
	var dragOffsetY:Float = 0;

	/** Creates and registers the global virtual pad. Safe to call more than once. */
	public static function init():Void
	{
		if (instance != null)
		{
			if (!FlxG.plugins.list.contains(instance))
				FlxG.plugins.addPlugin(instance);
			return;
		}
		instance = new MobileControls();
		FlxG.plugins.addPlugin(instance);
	}

	public function new()
	{
		super();
		active = true;
		visible = true;

		final padFont:String = getPadFont();

		for (i in 0...ACTIONS.length)
		{
			final action:String = ACTIONS[i];
			final glyph:String = GLYPHS[i];
			final color:FlxColor = COLORS[i];

			final bg:Shape = new Shape();
			bg.graphics.beginFill(0xFFFFFFFF, 1);
			bg.graphics.drawRoundRect(0, 0, BASE_SIZE, BASE_SIZE, 22, 22);
			bg.graphics.endFill();

			final label:TextField = new TextField();
			label.selectable = false;
			label.mouseEnabled = false;
			label.embedFonts = true;
			label.autoSize = TextFieldAutoSize.LEFT;
			label.defaultTextFormat = new TextFormat(padFont, Std.int(BASE_SIZE * 0.55), 0xFFFFFFFF, true);
			label.text = glyph;

			buttons.push(new PadButton(action, bg, label, color));
		}

		ensureContainer();
	}

	// ------------------------------------------------------------------
	// Layout helpers (shared with the settings/editor screens)
	// ------------------------------------------------------------------

	/** Default position of every button, as fractions of the screen size. */
	public static function defaultLayout():Array<Float>
	{
		return [
			0.62, 0.82, // left
			0.72, 0.82, // down
			0.82, 0.82, // up
			0.92, 0.82, // right
			0.90, 0.62, // accept
			0.82, 0.62, // back
			0.95, 0.30  // pause
		];
	}

	/** Returns a complete layout, filling in defaults for missing values. */
	public static function getLayout():Array<Float>
	{
		final defaults:Array<Float> = defaultLayout();
		final saved:Array<Float> = ClientPrefs.mobileControlsLayout;
		if (saved == null) return defaults;

		for (i in 0...defaults.length)
		{
			if (i < saved.length && Math.isFinite(saved[i]))
				defaults[i] = Math.max(0.03, Math.min(0.97, saved[i]));
		}
		return defaults;
	}

	public static function resetLayout():Void
	{
		ClientPrefs.mobileControlsLayout = defaultLayout();
		if (instance != null) instance.layoutNow();
	}

	/** Moves the center of a button to a screen position and stores it. */
	public static function setButtonScreenPosition(index:Int, screenX:Float, screenY:Float):Void
	{
		if (index < 0 || index >= ACTIONS.length) return;

		final layout:Array<Float> = getLayout();
		layout[index * 2] = Math.max(0.03, Math.min(0.97, screenX / FlxG.width));
		layout[index * 2 + 1] = Math.max(0.03, Math.min(0.97, screenY / FlxG.height));
		ClientPrefs.mobileControlsLayout = layout;
	}

	public static function getButtonCenter(index:Int):FlxPoint
	{
		final layout:Array<Float> = getLayout();
		return FlxPoint.get(layout[index * 2] * FlxG.width, layout[index * 2 + 1] * FlxG.height);
	}

	/** Returns the index of the button under a screen position, or -1. */
	public static function buttonIndexAt(screenX:Float, screenY:Float):Int
	{
		if (instance == null) return -1;

		for (i in 0...instance.buttons.length)
		{
			final b:PadButton = instance.buttons[i];
			final half:Float = b.hitSize * 0.5;
			if (Math.abs(screenX - b.x) <= half && Math.abs(screenY - b.y) <= half)
				return i;
		}
		return -1;
	}

	// ------------------------------------------------------------------
	// Runtime
	// ------------------------------------------------------------------

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		final shown:Bool = editing || ClientPrefs.mobileControls;
		ensureContainer();
		padLayer.visible = shown;

		if (!shown)
		{
			releaseAll();
			refreshVisuals();
			checkReenableGesture();
			return;
		}

		layout();

		if (editing)
			updateEditor();
		else
		{
			pollInput();
			updateStates();
		}

		refreshVisuals();
	}

	/** Forces an immediate relayout (used by the settings screen). */
	public function layoutNow():Void
	{
		ensureContainer();
		layout();
		refreshVisuals();
	}

	// ------------------------------------------------------------------
	// Display handling
	// ------------------------------------------------------------------

	static function getPadFont():String
	{
		if (fontName != null) return fontName;

		fontName = 'Arial';
		final path:String = Paths.font('vcr.ttf');
		try
		{
			if (Assets.exists(path, AssetType.FONT))
			{
				final font = Assets.getFont(path);
				if (font != null) fontName = font.fontName;
			}
		}
		catch (e:Dynamic) {}
		return fontName;
	}

	/** Builds the display objects once and keeps the pad above every camera. */
	function ensureContainer():Void
	{
		if (padLayer == null)
		{
			padLayer = new Sprite();
			padLayer.mouseEnabled = false;
			padLayer.mouseChildren = false;

			// Shapes first, labels second, so glyphs are never covered by a
			// neighbouring button.
			for (b in buttons)
				padLayer.addChild(b.bg);
			for (b in buttons)
				padLayer.addChild(b.label);
		}

		final game = FlxG.game;
		if (game == null) return;

		// `FlxGame` keeps its mouse container as the last child; staying right
		// below it keeps the pad above all camera flash sprites without hiding
		// the cursor.
		final input:DisplayObject = cast Reflect.field(game, '_inputContainer');
		var index:Int = game.numChildren;
		if (input != null && input.parent == game)
			index = game.getChildIndex(input);

		if (padLayer.parent != game || game.getChildIndex(padLayer) != index - 1)
		{
			if (padLayer.parent != null) padLayer.parent.removeChild(padLayer);
			game.addChildAt(padLayer, Std.int(Math.max(0, Math.min(index, game.numChildren))));
		}
	}

	function layout():Void
	{
		final layout:Array<Float> = getLayout();
		final scale:Float = ClientPrefs.mobileControlsScale;
		final hitboxStyle:Bool = ClientPrefs.mobileControlsStyle == 1;
		final menuButtons:Bool = ClientPrefs.mobileControlsMenuButtons;
		final inGameplay:Bool = FlxG.state is PlayState && PlayState.instance != null && PlayState.instance.subState == null;

		for (i in 0...buttons.length)
		{
			final b:PadButton = buttons[i];
			final hiddenInSong:Bool = inGameplay && (b.action == 'accept' || b.action == 'back');
			b.active = editing || (!hiddenInSong && (menuButtons || !isMenuAction(b.action)));

			b.x = layout[i * 2] * FlxG.width;
			b.y = layout[i * 2 + 1] * FlxG.height;

			final size:Float = BASE_SIZE * scale;
			b.bg.scaleX = scale;
			b.bg.scaleY = scale;
			b.bg.x = b.x - size * 0.5;
			b.bg.y = b.y - size * 0.5;

			b.label.scaleX = scale;
			b.label.scaleY = scale;
			b.label.x = b.x - (b.label.width * scale) * 0.5;
			b.label.y = b.y - (b.label.height * scale) * 0.5;

			b.hitSize = (hitboxStyle && !editing ? BASE_SIZE * 1.35 : BASE_SIZE) * scale;
		}
	}

	function pollInput():Void
	{
		for (b in buttons)
			b.pressed = false;

		#if FLX_TOUCH
		for (touch in FlxG.touches.list)
		{
			if (touch == null || !touch.pressed) continue;
			hitTest(touch.screenX, touch.screenY);
		}
		#end

		if (FlxG.mouse.pressed)
			hitTest(FlxG.mouse.screenX, FlxG.mouse.screenY);
	}

	function hitTest(screenX:Float, screenY:Float):Void
	{
		for (b in buttons)
		{
			if (!b.active) continue;
			final half:Float = b.hitSize * 0.5;
			if (Math.abs(screenX - b.x) <= half && Math.abs(screenY - b.y) <= half)
				b.pressed = true;
		}
	}

	/**
	 * Escape hatch for touch-only devices: two fingers tapping at the same time
	 * re-enables the controller if it was turned off (documented in README).
	 */
	function checkReenableGesture():Void
	{
		#if (mobile && FLX_TOUCH)
		var fingers:Int = 0;
		for (touch in FlxG.touches.list)
		{
			if (touch != null && touch.pressed) fingers++;
		}
		if (fingers >= 2)
		{
			ClientPrefs.mobileControls = true;
			ClientPrefs.saveSettings();
		}
		#end
	}

	/** Drag-and-drop layout editor. */
	function updateEditor():Void
	{
		releaseAll();

		var px:Float = 0;
		var py:Float = 0;
		var down:Bool = false;
		var pressedNow:Bool = false;

		#if FLX_TOUCH
		for (touch in FlxG.touches.list)
		{
			if (touch == null || !touch.pressed) continue;
			px = touch.screenX;
			py = touch.screenY;
			down = true;
			if (touch.justPressed) pressedNow = true;
			break;
		}
		#end

		if (!down && FlxG.mouse.pressed)
		{
			px = FlxG.mouse.screenX;
			py = FlxG.mouse.screenY;
			down = true;
		}

		if (FlxG.mouse.justPressed)
		{
			pressedNow = true;
			if (!down)
			{
				px = FlxG.mouse.screenX;
				py = FlxG.mouse.screenY;
				down = true;
			}
		}

		if (pressedNow && dragIndex < 0)
		{
			dragIndex = buttonIndexAt(px, py);
			if (dragIndex >= 0)
			{
				final center:FlxPoint = getButtonCenter(dragIndex);
				dragOffsetX = center.x - px;
				dragOffsetY = center.y - py;
				center.put();
			}
		}

		if (dragIndex >= 0)
		{
			if (down)
			{
				setButtonScreenPosition(dragIndex, px + dragOffsetX, py + dragOffsetY);
				layout();
			}
			else
				dragIndex = -1;
		}
	}

	/** Copies the button states into the static fields read by `Controls.hx`. */
	function releaseAll():Void
	{
		for (i in 0...held.length)
		{
			prevHeld[i] = held[i];
			held[i] = false;
		}
		applyStates();
	}

	function updateStates():Void
	{
		for (i in 0...buttons.length)
		{
			prevHeld[i] = held[i];
			final b:PadButton = buttons[i];
			held[i] = b.pressed && b.active;
		}
		applyStates();
	}

	function applyStates():Void
	{
		left = held[ACTION_LEFT];
		down = held[ACTION_DOWN];
		up = held[ACTION_UP];
		right = held[ACTION_RIGHT];
		accept = held[ACTION_ACCEPT];
		back = held[ACTION_BACK];
		pause = held[ACTION_PAUSE];

		leftP = left && !prevHeld[ACTION_LEFT];
		downP = down && !prevHeld[ACTION_DOWN];
		upP = up && !prevHeld[ACTION_UP];
		rightP = right && !prevHeld[ACTION_RIGHT];
		acceptP = accept && !prevHeld[ACTION_ACCEPT];
		backP = back && !prevHeld[ACTION_BACK];
		pauseP = pause && !prevHeld[ACTION_PAUSE];

		leftR = !left && prevHeld[ACTION_LEFT];
		downR = !down && prevHeld[ACTION_DOWN];
		upR = !up && prevHeld[ACTION_UP];
		rightR = !right && prevHeld[ACTION_RIGHT];
		acceptR = !accept && prevHeld[ACTION_ACCEPT];
		backR = !back && prevHeld[ACTION_BACK];
		pauseR = !pause && prevHeld[ACTION_PAUSE];
	}

	function refreshVisuals():Void
	{
		final arrows:Bool = editing || ClientPrefs.mobileControlsStyle == 0;
		final opacity:Float = ClientPrefs.mobileControlsOpacity;
		final shown:Bool = editing || ClientPrefs.mobileControls;

		for (b in buttons)
		{
			final visibleNow:Bool = shown && b.active && arrows;
			b.bg.visible = visibleNow;
			b.label.visible = visibleNow;
			if (!visibleNow) continue;

			final pressed:Bool = b.pressed && !editing;
			var tint:FlxColor = (!editing && pressed) ? FlxColor.WHITE : b.color;
			if (editing && dragIndex >= 0 && buttons[dragIndex] == b)
				tint = FlxColor.WHITE;

			b.bg.transform.colorTransform = new ColorTransform(((tint >> 16) & 0xFF) / 255, ((tint >> 8) & 0xFF) / 255, (tint & 0xFF) / 255,
				editing ? 0.9 : Math.min(1, pressed ? opacity + 0.35 : opacity));
			b.label.alpha = editing ? 1 : Math.min(1, opacity + (pressed ? 0.5 : 0.35));
		}
	}

	static inline function isMenuAction(action:String):Bool
	{
		return action == 'accept' || action == 'back' || action == 'pause';
	}
}

private class PadButton
{
	public var action:String;
	public var bg:Shape;
	public var label:TextField;
	public var color:FlxColor;
	public var x:Float = 0;
	public var y:Float = 0;
	public var hitSize:Float;
	public var pressed:Bool = false;
	public var active:Bool = true;

	public function new(action:String, bg:Shape, label:TextField, color:FlxColor)
	{
		this.action = action;
		this.bg = bg;
		this.label = label;
		this.color = color;
		this.hitSize = MobileControls.BASE_SIZE;
	}
}
