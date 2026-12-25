package archipelago;

import backend.WeekData;

typedef APLocalSong =
{
	var mod:String;
	var song:String;
	var vanilla:Bool;
}

/** Finds the songs installed in the game (vanilla and mods) and writes the player's YAML. **/
class APSongs
{
	/** Must match VANILLA_SONGS in the apworld. **/
	static final VANILLA:Array<String> = [
		'Tutorial', 'Bopeebo', 'Fresh', 'Dad Battle', 'Spookeez', 'South', 'Monster', 'Pico', 'Philly Nice', 'Blammed',
		'Satin Panties', 'High', 'Milf', 'Cocoa', 'Eggnog', 'Winter Horrorland', 'Senpai', 'Roses', 'Thorns',
		'Ugh', 'Guns', 'Stress', 'Darnell', 'Lit Up', '2Hot', 'Blazin'
	];

	/** Songs of every enabled week that shows up in Freeplay, locked or not. **/
	public static function collect():Array<APLocalSong>
	{
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);

		var result:Array<APLocalSong> = [];
		var seen:Map<String, Bool> = new Map();
		for (weekName in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(weekName);
			var mod:String = week.folder != null ? week.folder : '';
			for (data in week.songs)
			{
				var name:String = data[0];
				var id:String = key(mod, name);
				if (seen.exists(id)) continue;
				seen.set(id, true);
				result.push({mod: mod, song: name, vanilla: mod == '' && VANILLA.indexOf(name) >= 0});
			}
		}
		return result;
	}

	public static function key(mod:String, song:String):String
		return mod + '|' + Paths.formatToSongPath(song);

	public static function label(song:APLocalSong):String
		return song.vanilla ? song.song : '${song.mod}|${song.song}';

	public static function selected():Array<APLocalSong>
	{
		var excluded:Array<String> = APData.settings.excluded;
		return [for (song in collect()) if (excluded.indexOf(key(song.mod, song.song)) < 0) song];
	}

	/** Every selected song can start unlocked, except the final one. **/
	public static function maxStartingSongs():Int
		return Std.int(Math.max(1, selected().length - (APData.settings.goalAllSongs ? 0 : 1)));

	/** Returns the path of the written file. Throws with a readable message on failure. **/
	public static function exportYaml():String
	{
		#if sys
		var settings = APData.settings;
		var songs:Array<APLocalSong> = selected();
		if (songs.length < 2) throw 'Choose at least 2 songs';
		if (settings.slotName.length < 1 || settings.slotName.length > 16) throw 'The slot name needs 1 to 16 characters';

		var vanilla:Array<String> = [for (song in songs) if (song.vanilla) song.song];
		var mods:Array<String> = [for (song in songs) if (!song.vanilla) '${song.mod}|${song.song}'];
		if (mods.length > 300) throw 'At most 300 mod songs';

		var goal:String = settings.goalSong;
		var found:Bool = false;
		for (song in songs)
			if (label(song) == goal) found = true;
		if (!found) goal = 'random';

		// JSON strings are valid YAML, which takes care of quoting.
		var quote = function(value:Dynamic) return haxe.Json.stringify(value);
		var lines:Array<String> = [
			'name: ' + quote(settings.slotName),
			'description: PsychPelago',
			'game: ' + quote(APClient.GAME),
			quote(APClient.GAME) + ':',
			'  vanilla_songs: ' + quote(vanilla),
			'  mod_songs: ' + quote(mods),
			'  starting_songs: ' + Std.int(Math.min(settings.startingSongs, maxStartingSongs())),
			'  goal: ' + (settings.goalAllSongs ? 'all_songs' : 'final_song'),
			'  checks_per_song: ' + settings.checksPerSong,
			'  goal_song: ' + quote(goal),
			'  funk_tokens: ' + settings.funkTokens,
			'  funk_tokens_required: ' + settings.tokensRequired,
			'  minimum_accuracy: ' + settings.minimumAccuracy,
			'  minimum_difficulty: ' + ['any', 'normal', 'hard'][settings.minimumDifficulty],
			'  death_link: ' + settings.deathLink
		];

		if (!FileSystem.exists('archipelago')) FileSystem.createDirectory('archipelago');
		var fileName:String = ~/[^A-Za-z0-9_-]/g.replace(settings.slotName, '_');
		var path:String = 'archipelago/$fileName.yaml';
		File.saveContent(path, lines.join('\n') + '\n');
		return path;
		#else
		throw 'Only available on desktop';
		#end
	}
}
