package archipelago;

import archipelago.APClient;
import backend.WeekData;

/** Connects the protocol client with the game. **/
class APGame
{
	public static var client(default, null):APClient;

	/** Message of a DeathLink waiting to be applied by PlayState. **/
	public static var pendingDeath:String = null;
	static var dyingFromLink:Bool = false;

	public static function init()
	{
		if (client != null) return;

		client = new APClient();
		APConsole.create();
		client.onLog = APConsole.instance.add;
		client.onConnected = restoreProgress;
		client.onProgress = saveProgress;
		client.onDeathLink = function(message:String)
		{
			if (FlxG.state is PlayState) pendingDeath = message;
		};

		FlxG.signals.preUpdate.add(client.update);
	}

	/** True once connected to a seed, even if the connection drops later. **/
	public static var active(get, never):Bool;

	static function get_active():Bool
		return client != null && client.hasSeed;

	static function progressId():String
		return '${client.seedName}|${client.team}|${client.slot}';

	static function restoreProgress()
	{
		for (entry in APData.settings.progress)
			if (entry.id == progressId()) client.restore(entry.locations, entry.goal);

		var missing:Array<String> = [];
		var local:Map<String, Bool> = [for (song in APSongs.collect()) APSongs.key(song.mod, song.song) => true];
		for (song in client.songs)
			if (!local.exists(APSongs.key(song.mod, song.song))) missing.push(song.song);
		if (missing.length > 0)
			client.log('Missing songs (install or enable their mod): ${missing.join(', ')}', 0xFF6060);
	}

	static function saveProgress()
	{
		if (client.slot == 0) return;
		var settings = APData.settings;
		var id:String = progressId();
		settings.progress = [for (entry in settings.progress) if (entry.id != id) entry];
		settings.progress.push({id: id, locations: [for (location in client.checked.keys()) location], goal: client.goalDone});
		while (settings.progress.length > 20) settings.progress.shift();
		APData.save();
	}

	/** The seed entry matching an installed song, if it is part of the seed. **/
	public static function find(mod:String, song:String):APSong
	{
		if (!active) return null;
		var id:String = APSongs.key(mod != null ? mod : '', song);
		for (entry in client.songs)
			if (APSongs.key(entry.mod, entry.song) == id) return entry;
		return null;
	}

	static function playing():APSong
	{
		var week:WeekData = WeekData.getCurrentWeek();
		if (week == null) return null;
		return find(week.folder, backend.Song.loadedSongName);
	}

	public static function onSongCleared(accuracy:Float)
	{
		var song:APSong = playing();
		if (song == null) return;

		if (!client.isUnlocked(song))
			client.log('${song.song} is still locked: no checks sent.', 0xFFD060);
		else if (accuracy * 100 < client.minimumAccuracy)
			client.log('${song.song}: you need ${client.minimumAccuracy}% accuracy for it to count.', 0xFFD060);
		else if (!difficultyCounts())
			client.log('${song.song}: this difficulty is too low for it to count.', 0xFFD060);
		else if (song.goal)
			client.completeGoal();
		else
			client.sendChecks(song.locations);
	}

	static function difficultyCounts():Bool
	{
		var name:String = Difficulty.getString(PlayState.storyDifficulty, false).toLowerCase();
		return switch (client.minimumDifficulty)
		{
			case 1: name != 'easy';
			case 2: name != 'easy' && name != 'normal';
			default: true;
		}
	}

	public static function onDeath()
	{
		if (!active) return;
		if (!dyingFromLink)
			client.sendDeath('${client.slotName} blue-balled on ${PlayState.SONG.song}');
		dyingFromLink = false;
	}

	/** Call every frame from PlayState while the song is running. **/
	public static function takeDeath():Bool
	{
		if (pendingDeath == null) return false;
		pendingDeath = null;
		dyingFromLink = true;
		return true;
	}

	public static function clearDeath()
	{
		pendingDeath = null;
		dyingFromLink = false;
	}
}
