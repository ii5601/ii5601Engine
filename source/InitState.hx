package;

import flixel.FlxState;

/**
 * Handles initialization of variables when first opening the game.
**/
class InitState extends FlxState {
    override function create():Void {
        super.create();

        // -- FLIXEL STUFF -- //

        FlxG.game.focusLostFramerate = 60;
		FlxG.sound.muteKeys = TitleState.muteKeys;
		FlxG.sound.volumeDownKeys = TitleState.volumeDownKeys;
		FlxG.sound.volumeUpKeys = TitleState.volumeUpKeys;
		FlxG.keys.preventDefaultKeys = [TAB];

        FlxTransitionableState.skipNextTransIn = true;

        // -- SETTINGS -- //

		try
		{
			FlxG.save.bind('funkin', CoolUtil.getSavePath());
			trace('save status: ${FlxG.save.status}');
		}
		catch (e:Dynamic)
		{
			CrashHandler.recordDiagnostic("InitState: save binding failed", e);
		}

		FlxG.fixedTimestep = false;

		try
		{
			PlayerSettings.init();
		}
		catch (e:Dynamic)
		{
			CrashHandler.recordDiagnostic("InitState: PlayerSettings.init failed", e);
		}

        // ClientPrefs.loadDefaultKeys();
		try
		{
			ClientPrefs.loadPrefs();
		}
		catch (e:Dynamic)
		{
			CrashHandler.recordDiagnostic("InitState: ClientPrefs.loadPrefs failed", e);
		}

		// Virtual controller for touch devices (also available for testing on desktop).
		try
		{
			backend.MobileControls.init();
		}
		catch (e:Dynamic)
		{
			CrashHandler.recordDiagnostic("InitState: MobileControls.init failed", e);
		}

        /*
        #if ACHIEVEMNTS_ALLOWED
        Achievements.init();
        #end
        */

        // -- MODS -- //

		try
		{
			#if MODS_ALLOWED
			Mods.pushGlobalMods();
			#end
			// Just to load a mod on start up if ya got one. For mods that change the menu music and bg
			Mods.loadTopMod();
		}
		catch (e:Dynamic)
		{
			CrashHandler.recordDiagnostic("InitState: mods initialization failed", e);
		}

        // -- -- -- //

        Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

        FlxG.switchState(Main.getFirstState());
    }
}
