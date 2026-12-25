package backend;

import haxe.Json;

/**
 * Player skins. Everything inside "playable characters/" uses the same layout as a mod:
 * characters/name.json, images/characters/..., images/icons/...
 * The selected character replaces the player in every song.
 */
class PlayableCharacters
{
	public static inline var FOLDER:String = 'playable characters/';

	/** Characters that come with the game, listed when their files exist. **/
	static final BUILT_IN:Array<String> = ['bf', 'pico-playable'];

	/** These songs depend on special animations, so they are never replaced. **/
	static final LOCKED:Array<String> = ['pico-blazin'];

	static final VARIANTS:Array<String> = ['-pixel', '-car', '-christmas', '-holding-gf'];

	/** Empty string means "whatever the song uses". **/
	public static var selected(get, set):String;

	static function get_selected():String
		return FlxG.save.data.playableCharacter != null ? FlxG.save.data.playableCharacter : '';

	static function set_selected(value:String):String
	{
		FlxG.save.data.playableCharacter = value;
		FlxG.save.flush();
		return value;
	}

	/** Ask before every Freeplay song whether to use the skin. On by default. **/
	public static var askEachSong(get, set):Bool;

	static function get_askEachSong():Bool
		return FlxG.save.data.askPlayableCharacter != false;

	static function set_askEachSong(value:Bool):Bool
	{
		FlxG.save.data.askPlayableCharacter = value;
		FlxG.save.flush();
		return value;
	}

	// Answer for the song being played
	static var useSkin:Bool = true;
	static var confirmed:Bool = false;

	/** The player said yes or no for the next song. A yes also covers songs like Blazin. **/
	public static function answer(use:Bool)
	{
		useSkin = confirmed = use;
	}

	/** No question was asked: the skin is used, except where it would break the song. **/
	public static function resetAnswer()
	{
		useSkin = true;
		confirmed = false;
	}

	public static function createFolder()
	{
		#if MODS_ALLOWED
		try
		{
			for (path in ['', 'characters', 'images', 'images/characters', 'images/icons'])
				if (!FileSystem.exists(FOLDER + path)) FileSystem.createDirectory(FOLDER + path);

			if (!FileSystem.exists(FOLDER + 'readme.txt'))
				File.saveContent(FOLDER + 'readme.txt', 'Put your playable characters here, like in a mod:\n\n'
					+ 'characters/name.json\n'
					+ 'images/characters/  (spritesheet .png and .xml)\n'
					+ 'images/icons/       (icon-name.png)\n\n'
					+ 'Optional: characters/name-dead.json (game over) and characters/name-pixel.json (week 6).\n'
					+ 'Use names that no other character has. Then press TAB in Freeplay.\n');
		}
		catch (e:Dynamic)
			trace('Could not create the playable characters folder: $e');
		#end
	}

	static function exists(name:String):Bool
		return Paths.fileExists('characters/$name.json', TEXT);

	/** The choices of the selector, starting with the default one. **/
	public static function list():Array<String>
	{
		var result:Array<String> = [''];
		for (name in BUILT_IN)
			if (exists(name)) result.push(name);

		#if MODS_ALLOWED
		var folder:String = FOLDER + 'characters';
		if (FileSystem.exists(folder))
		{
			var files:Array<String> = FileSystem.readDirectory(folder);
			files.sort(Reflect.compare);
			for (file in files)
			{
				if (!file.endsWith('.json')) continue;
				var name:String = file.substr(0, file.length - 5);
				var isVariant:Bool = name.endsWith('-dead');
				for (suffix in VARIANTS)
					if (name.endsWith(suffix)) isVariant = true;
				if (!isVariant && result.indexOf(name) < 0) result.push(name);
			}
		}
		#end
		return result;
	}

	public static function displayName(name:String):String
	{
		return switch (name)
		{
			case '': 'Default';
			case 'bf': 'Boyfriend';
			case 'pico-playable': 'Pico';
			default: name;
		}
	}

	/** Which character to show when a song asks for `original` as the player. **/
	public static function apply(original:String):String
	{
		var skin:String = selected;
		if (!useSkin || skin == '' || original == null || !exists(skin)) return original;
		if (!confirmed && LOCKED.indexOf(original) >= 0) return original;

		// Choosing bf or pico keeps the song's own version of them (bf-car, bf-pixel...)
		var family:String = skin.split('-')[0];
		if (BUILT_IN.indexOf(skin) >= 0 && (original == family || original.startsWith(family + '-'))) return original;

		for (suffix in VARIANTS)
		{
			if (!original.endsWith(suffix)) continue;
			var variant:String = (skin == 'pico-playable' ? 'pico' : skin) + suffix;
			if (exists(variant)) return variant;
		}
		return skin;
	}

	/** Game over character for a replaced player. **/
	public static function deathCharacter(character:String):String
	{
		if (character == 'pico-playable') return 'pico-dead';
		if (exists('$character-dead')) return '$character-dead';

		// The character itself may carry the death animations
		try
		{
			var path:String = Paths.getPath('characters/$character.json', TEXT);
			#if MODS_ALLOWED
			var raw:String = FileSystem.exists(path) ? File.getContent(path) : openfl.utils.Assets.getText(path);
			#else
			var raw:String = openfl.utils.Assets.getText(path);
			#end
			var animations:Array<Dynamic> = Json.parse(raw).animations;
			for (animation in animations)
				if (animation.anim == 'firstDeath') return character;
		}
		catch (e:Dynamic) {}
		return 'bf-dead';
	}
}
