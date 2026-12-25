package archipelago;

typedef APSettings =
{
	var server:String;
	var slotName:String;
	var password:String;

	var startingSongs:Int;
	var checksPerSong:Int;
	var funkTokens:Int;
	var tokensRequired:Int;
	var minimumAccuracy:Int;
	var minimumDifficulty:Int;
	var deathLink:Bool;
	var goalSong:String;
	var goalAllSongs:Bool;
	/** Songs left out of the YAML. New mod songs are included by default. **/
	var excluded:Array<String>;

	var consoleKey:Int;
	var consoleOpacity:Int;
	var consoleWidth:Int;
	var consoleHeight:Int;
	var consoleFontSize:Int;
	var consolePauses:Bool;
	var consolePopups:Bool;
	var popupSeconds:Int;

	/** Checks done in each seed, so nothing is lost if the game closes while offline. **/
	var progress:Array<APProgress>;
}

typedef APProgress =
{
	var id:String;
	var locations:Array<Int>;
	var goal:Bool;
}

class APData
{
	public static var settings(get, null):APSettings;

	static function get_settings():APSettings
	{
		if (settings == null)
		{
			settings = {
				server: 'archipelago.gg:38281',
				slotName: 'Player',
				password: '',
				startingSongs: 3,
				checksPerSong: 2,
				funkTokens: 10,
				tokensRequired: 80,
				minimumAccuracy: 0,
				minimumDifficulty: 0,
				deathLink: false,
				goalSong: 'random',
				goalAllSongs: false,
				excluded: [],
				consoleKey: flixel.input.keyboard.FlxKey.F8,
				consoleOpacity: 75,
				consoleWidth: 50,
				consoleHeight: 45,
				consoleFontSize: 16,
				consolePauses: false,
				consolePopups: true,
				popupSeconds: 6,
				progress: []
			};

			var saved:Dynamic = FlxG.save.data.archipelago;
			if (saved != null)
				for (field in Reflect.fields(settings))
					if (Reflect.field(saved, field) != null)
						Reflect.setField(settings, field, Reflect.field(saved, field));
		}
		return settings;
	}

	public static function save()
	{
		FlxG.save.data.archipelago = settings;
		FlxG.save.flush();
	}
}
