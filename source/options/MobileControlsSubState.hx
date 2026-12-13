package options;

import backend.MobileControls;

/**
 * Configuration screen for the virtual on-screen controller.
 * Opened from the Controls tab ("Pad Settings").
 */
class MobileControlsSubState extends MusicBeatSubstate
{
	var rows:Array<Dynamic> = [
		{label: 'On-Screen Controller', kind: 'bool'},
		{label: 'Button Style', kind: 'style'},
		{label: 'Opacity', kind: 'float', min: 0.1, max: 1.0, step: 0.05, field: 'mobileControlsOpacity'},
		{label: 'Button Size', kind: 'float', min: 0.5, max: 1.8, step: 0.05, field: 'mobileControlsScale'},
		{label: 'Menu Buttons', kind: 'bool'},
		{label: 'Edit Layout', kind: 'action'},
		{label: 'Reset Layout', kind: 'action'},
		{label: 'Close', kind: 'action'}
	];

	var grpOptions:FlxTypedGroup<Alphabet>;
	var valueTexts:Array<AttachedText> = [];

	var curSelected:Int = 0;
	var nextAccept:Int = 12;

	var editingLayout:Bool = false;
	var editHint:Alphabet;
	var doneText:Alphabet;

	public function new()
	{
		super();

		MobileControls.init();

		final bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFF1b1b2a;
		bg.screenCenter();
		bg.antialiasing = ClientPrefs.globalAntialiasing;
		add(bg);

		final title:Alphabet = new Alphabet(0, 60, 'MOBILE CONTROLS', true);
		title.screenCenter(X);
		add(title);

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		for (i in 0...rows.length)
		{
			final row:Dynamic = rows[i];
			final optionText:Alphabet = new Alphabet(200, 260, row.label, false);
			optionText.isMenuItem = true;
			optionText.setScale(0.7);
			optionText.distancePerItem.y = 70;
			optionText.targetY = i;
			optionText.snapToPosition();
			grpOptions.add(optionText);

			final valueText:AttachedText = new AttachedText(getValueText(i), 560, 0, true, 0.7);
			valueText.sprTracker = optionText;
			valueText.copyAlpha = true;
			valueTexts.push(valueText);
			add(valueText);
		}

		editHint = new Alphabet(60, 60, 'DRAG THE BUTTONS TO MOVE THEM', true);
		editHint.setScale(0.6);
		editHint.visible = false;
		add(editHint);

		doneText = new Alphabet(60, 140, 'DONE', true);
		doneText.setScale(0.8);
		doneText.visible = false;
		add(doneText);

		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		changeSelection();
	}

	function getValueText(index:Int):String
	{
		return switch (rows[index].kind)
		{
			case 'bool':
				final field:String = rows[index].label == 'Menu Buttons' ? 'mobileControlsMenuButtons' : 'mobileControls';
				final enabled:Bool = Reflect.field(ClientPrefs, field);
				(enabled ? 'ON' : 'OFF');
			case 'style':
				(ClientPrefs.mobileControlsStyle == 0 ? 'ARROWS' : 'HITBOXES');
			case 'float':
				final value:Float = Reflect.field(ClientPrefs, rows[index].field);
				Math.round(value * 100) + '%';
			default:
				'';
		}
	}

	function refreshValues():Void
	{
		for (i in 0...valueTexts.length)
			valueTexts[i].text = getValueText(i);
	}

	override function update(elapsed:Float)
	{
		if (editingLayout)
		{
			if (nextAccept > 0)
			{
				nextAccept -= 1;
				super.update(elapsed);
				return;
			}

			final mx:Float = FlxG.mouse.screenX;
			final my:Float = FlxG.mouse.screenY;
			var tappedDone:Bool = FlxG.mouse.justPressed && mx >= 40 && mx <= 260 && my >= 130 && my <= 220;

			#if FLX_TOUCH
			if (!tappedDone)
			{
				for (touch in FlxG.touches.list)
				{
					if (touch == null || !touch.justPressed) continue;
					if (touch.screenX >= 40 && touch.screenX <= 260 && touch.screenY >= 130 && touch.screenY <= 220)
					{
						tappedDone = true;
						break;
					}
				}
			}
			#end

			if (controls.ACCEPT || controls.BACK || tappedDone)
				exitLayoutEditor();

			super.update(elapsed);
			return;
		}

		if (controls.UI_UP_P) changeSelection(-1);
		if (controls.UI_DOWN_P) changeSelection(1);

		if (nextAccept <= 0)
		{
			final row:Dynamic = rows[curSelected];

			switch (row.kind)
			{
				case 'bool':
					if (controls.UI_LEFT_P || controls.UI_RIGHT_P || controls.ACCEPT)
					{
						final field:String = row.label == 'Menu Buttons' ? 'mobileControlsMenuButtons' : 'mobileControls';
						final current:Bool = Reflect.field(ClientPrefs, field);
						Reflect.setField(ClientPrefs, field, !current);
						FlxG.sound.play(Paths.sound('scrollMenu'));
						refreshValues();
					}

				case 'style':
					if (controls.UI_LEFT_P || controls.UI_RIGHT_P || controls.ACCEPT)
					{
						ClientPrefs.mobileControlsStyle = ClientPrefs.mobileControlsStyle == 0 ? 1 : 0;
						FlxG.sound.play(Paths.sound('scrollMenu'));
						refreshValues();
					}

				case 'float':
					if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
					{
						final step:Float = row.step;
						final minValue:Float = row.min;
						final maxValue:Float = row.max;
						var value:Float = Reflect.field(ClientPrefs, row.field);
						value += controls.UI_LEFT_P ? -step : step;
						value = Math.max(minValue, Math.min(maxValue, value));
						value = Math.round(value * 100) / 100;
						Reflect.setField(ClientPrefs, row.field, value);
						FlxG.sound.play(Paths.sound('scrollMenu'));
						refreshValues();
					}

				case 'action':
					if (controls.ACCEPT)
					{
						switch (row.label)
						{
							case 'Edit Layout':
								enterLayoutEditor();
							case 'Reset Layout':
								MobileControls.resetLayout();
								ClientPrefs.saveSettings();
								FlxG.sound.play(Paths.sound('confirmMenu'));
							case 'Close':
								closeAndSave();
								return;
						}
					}
			}
		}

		if (controls.BACK && nextAccept <= 0)
		{
			closeAndSave();
			return;
		}

		if (nextAccept > 0) nextAccept -= 1;

		super.update(elapsed);
	}

	function closeAndSave():Void
	{
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		close();
	}

	override function destroy():Void
	{
		if (editingLayout)
		{
			editingLayout = false;
			MobileControls.editing = false;
		}
		super.destroy();
	}

	function enterLayoutEditor():Void
	{
		editingLayout = true;
		MobileControls.editing = true;
		nextAccept = 12;

		for (item in grpOptions.members)
			item.visible = false;
		for (text in valueTexts)
			text.visible = false;

		editHint.visible = true;
		doneText.visible = true;
		FlxG.sound.play(Paths.sound('confirmMenu'));
	}

	function exitLayoutEditor():Void
	{
		editingLayout = false;
		MobileControls.editing = false;
		MobileControls.instance.layoutNow();

		for (item in grpOptions.members)
			item.visible = true;
		for (text in valueTexts)
			text.visible = true;

		editHint.visible = false;
		doneText.visible = false;

		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		nextAccept = 12;
	}

	function changeSelection(change:Int = 0)
	{
		curSelected += change;
		if (curSelected < 0) curSelected = rows.length - 1;
		if (curSelected >= rows.length) curSelected = 0;

		for (i in 0...grpOptions.length)
		{
			final item:Alphabet = grpOptions.members[i];
			item.targetY = i - curSelected;
			item.alpha = 0.6;
			if (item.targetY == 0) item.alpha = 1;
		}

		FlxG.sound.play(Paths.sound('scrollMenu'));
	}
}
