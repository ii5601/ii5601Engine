package options;

import backend.ClientPrefs;
import backend.ResourcePackManager;
import backend.ResourcePack;
import backend.Paths;
import backend.Language;
import flixel.FlxG;

/**
 * Options substate for theme and resource pack management.
 *
 * Lists:
 *   - Theme mode (Light / Dark) and accent color, applied via the existing
 *     ClientPrefs.menuThemeMode / menuDarkTheme / menuAccentColor fields.
 *   - Installed resource packs, each as an Activate/Deactivate action.
 *   - A rescan action to rediscover packs after installing/removing one.
 *
 * The active pack is persisted in ClientPrefs.data.resourcePack and takes
 * effect immediately (asset caches are invalidated by ResourcePackManager).
 */
class ThemesPacksSubState extends BaseOptionsMenu
{
	public var packRows:Array<PackRow> = [];

	public function new()
	{
		title = Language.getPhrase('options.menus.themes_packs.title', Language.getPhrase('themes_packs_menu', 'Themes & Resource Packs'));
		rpcTitle = Language.getPhrase('options.menus.themes_packs.presence', 'Themes & Packs Menu');

		// --- Theme section --------------------------------------------------

		var themeModeOption:Option = new Option(
			Language.getPhrase('options.settings.theme_mode.name', 'Theme Mode'),
			Language.getPhrase('options.settings.theme_mode.description', 'Choose between a light or dark menu theme.'),
			'menuThemeMode',
			STRING,
			['Light', 'Dark'],
			'theme_mode'
		);
		themeModeOption.onChange = onThemeModeChange;
		addOption(themeModeOption);

		var accentOption:Option = new Option(
			Language.getPhrase('options.settings.accent_color.name', 'Accent Color'),
			Language.getPhrase('options.settings.accent_color.description', 'Pick the menu accent color used for highlights and selections.'),
			'menuAccentColor',
			STRING,
			OptionsMenuTheme.ACCENT_CHOICES.copy(),
			'accent_color'
		);
		accentOption.onChange = onAccentChange;
		addOption(accentOption);

		addSpacer();

		// --- Resource pack section ------------------------------------------
		rebuildPackList();

		var rescanOption:Option = new Option(
			Language.getPhrase('options.settings.rescan_packs.name', 'Rescan Packs'),
			Language.getPhrase('options.settings.rescan_packs.description', 'Rescan the mods/resourcepacks folder for newly installed packs.'),
			'pack_rescan',
			ACTION,
			null,
			'rescan_packs'
		);
		rescanOption.onChange = onRescanPacks;
		addOption(rescanOption);

		// BaseOptionsMenu builds the option UI in its constructor, so add all
		// rows before calling super (same pattern used by other option screens).
		super();
	}

	/**
	 * (Re)creates the pack action options based on installed packs.
	 */
	private function rebuildPackList():Void
	{
		// Remove existing pack options (theme options keep their variables,
		// so pack_* names won't collide with them).
		for (row in packRows)
			super.removeOptionByName('pack_' + row.pack.id);
		super.removeOptionByName('pack_none');
		packRows = [];

		ResourcePackManager.scan();

		for (pack in ResourcePackManager.packs)
		{
			var label:String = Language.getPhrase('options.menus.themes_packs.toggle', 'Toggle: {1}', [pack.name]);

			var option:Option = new Option(
				label,
				pack.description.length > 0 ? pack.description : Language.getPhrase('options.menus.themes_packs.no_description', 'No description.'),
				'pack_' + pack.id,
				ACTION,
				null,
				'pack_' + pack.id
			);
			option.onChange = makePackToggle(pack);
			addOption(option);

			packRows.push({pack: pack});
		}

		if (ResourcePackManager.packs.length == 0)
		{
			var noneOption:Option = new Option(
				Language.getPhrase('options.menus.themes_packs.no_packs', 'No resource packs installed'),
				Language.getPhrase('options.menus.themes_packs.no_packs_desc', 'Place packs in mods/resourcepacks/<pack>/ with a pack.json manifest.'),
				'pack_none',
				ACTION,
				null,
				'no_packs'
			);
			noneOption.selectable = false;
			addOption(noneOption);
		}
	}

	private function addSpacer():Void
	{
		var spacer:Option = new Option(
			Language.getPhrase('options.menus.themes_packs.section_title', 'Resource Packs'),
			Language.getPhrase('options.menus.themes_packs.section_description', 'Installed packs can replace supported game resources.'),
			'spacer_themes_packs',
			ACTION,
			null,
			'spacer'
		);
		spacer.selectable = false;
		addOption(spacer);
	}

	private function makePackToggle(pack:ResourcePack):Void->Void
	{
		return function():Void
		{
			if (ResourcePackManager.isActive(pack.id))
				ResourcePackManager.setActive(null);
			else
				ResourcePackManager.setActive(pack.id);
		};
	}

	private function onThemeModeChange():Void
	{
		ClientPrefs.syncThemeModeFlags();
		OptionsMenuTheme.syncAccent();
	}

	private function onAccentChange():Void
	{
		ClientPrefs.data.menuAccentColor = OptionsMenuTheme.normalizeAccent(ClientPrefs.data.menuAccentColor);
		OptionsMenuTheme.syncAccent();
	}

	private function onRescanPacks():Void
	{
		rebuildPackList();
		rebuildOptionsVisuals();
		FlxG.sound.play(Paths.sound('confirmMenu'));
	}

	override function destroy()
	{
		packRows = [];
		super.destroy();
	}
}

typedef PackRow = {
	var pack:ResourcePack;
}
