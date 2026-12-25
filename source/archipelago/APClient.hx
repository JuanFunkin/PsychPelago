package archipelago;

import archipelago.APSocket;
import haxe.Json;

typedef APSong =
{
	var name:String;
	var mod:String;
	var song:String;
	var vanilla:Bool;
	var item:Int;
	var goal:Bool;
	var locations:Array<Int>;
}

typedef APSegment =
{
	var text:String;
	var color:Int;
}

enum APStatus
{
	Offline;
	Connecting;
	Connected;
}

/**
 * Archipelago protocol client. Has no dependencies on Flixel or on the game.
 * Call `update` regularly from the main thread.
 */
class APClient
{
	public static inline var GAME:String = 'Friday Night Funkin Psych Engine';

	static inline var WHITE:Int = 0xFFFFFF;
	static inline var RECONNECT_DELAY:Float = 5;

	public var status(default, null):APStatus = Offline;
	public var statusText(default, null):String = 'Not connected';
	/** Goes up every time songs, checks or items change. **/
	public var revision(default, null):Int = 0;

	public var seedName(default, null):String = '';
	public var slot(default, null):Int = 0;
	public var team(default, null):Int = 0;
	public var slotName(default, null):String = '';

	public var songs(default, null):Array<APSong> = [];
	public var tokensRequired(default, null):Int = 0;
	public var tokenItem(default, null):Int = 0;
	/** The goal is clearing every song, without tokens or a final song. **/
	public var allSongs(default, null):Bool = false;
	public var minimumAccuracy(default, null):Int = 0;
	public var minimumDifficulty(default, null):Int = 0;
	public var deathLink(default, null):Bool = false;
	public var hasSeed(get, never):Bool;

	public var onLog:Array<APSegment>->Void;
	public var onConnected:Void->Void;
	public var onDeathLink:String->Void;
	/** Called when the set of checks or the goal flag changes, so it can be saved. **/
	public var onProgress:Void->Void;

	public var checked(default, null):Map<Int, Bool> = new Map();
	public var goalDone(default, null):Bool = false;
	var received:Array<Int> = [];

	var socket:APSocket;
	var address:String = '';
	var password:String = '';
	var wanted:Bool = false;
	var retryAt:Float = 0;
	var everConnected:Bool = false;

	var slotNames:Map<Int, String> = new Map();
	var slotGames:Map<Int, String> = new Map();
	var itemNames:Map<String, Map<String, String>> = new Map();
	var locationNames:Map<String, Map<String, String>> = new Map();
	/** Real names of mod song slots, per player of this game. **/
	var modNames:Map<Int, Map<String, String>> = new Map();
	var lastDeathTime:Float = 0;

	public function new() {}

	inline function get_hasSeed():Bool
		return songs.length > 0;

	public function connect(address:String, slotName:String, password:String)
	{
		disconnect();
		address = StringTools.trim(address);
		if (address.length < 1 || slotName.length < 1)
		{
			setStatus(Offline, 'Server and slot name are required');
			return;
		}

		this.address = address;
		this.slotName = slotName;
		this.password = password;
		wanted = true;
		everConnected = false;
		resetSeed();
		openSocket();
	}

	public function disconnect()
	{
		wanted = false;
		if (socket != null) socket.close();
		socket = null;
		setStatus(Offline, 'Not connected');
	}

	/** Forgets the current game, leaving Archipelago mode. **/
	public function leave()
	{
		disconnect();
		resetSeed();
	}

	function resetSeed()
	{
		songs = [];
		received = [];
		checked = new Map();
		goalDone = false;
		seedName = '';
		modNames = new Map();
		revision++;
	}

	function openSocket()
	{
		var urls:Array<String> = [address];
		if (address.indexOf('://') < 0)
		{
			var withPort:String = address.indexOf(':') < 0 ? '$address:38281' : address;
			var local:Bool = ~/^(localhost|127\.|192\.168\.|10\.)/.match(withPort);
			urls = local ? ['ws://$withPort', 'wss://$withPort'] : ['wss://$withPort', 'ws://$withPort'];
		}
		setStatus(Connecting, 'Connecting to $address...');
		socket = new APSocket(urls);
	}

	public function update()
	{
		if (socket == null)
		{
			if (wanted && status == Offline && Sys.time() >= retryAt) openSocket();
			return;
		}

		var current:APSocket = socket;
		var event:APSocketEvent = current.poll();
		while (event != null && socket == current)
		{
			switch (event)
			{
				case Opened:
					setStatus(Connecting, 'Logging in...');
				case Message(text):
					try
					{
						var packets:Array<Dynamic> = Json.parse(text);
						for (packet in packets) handle(packet);
					}
					catch (e:Dynamic)
						log('Bad message from server: $e', 0xFF6060);
				case Closed(reason):
					socket = null;
					// Only retry on our own if this session had already worked.
					wanted = wanted && everConnected;
					retryAt = Sys.time() + RECONNECT_DELAY;
					setStatus(Offline, wanted ? '$reason (retrying...)' : reason);
					log(statusText, 0xFF6060);
			}
			if (socket == current) event = current.poll();
		}
	}

	function handle(packet:Dynamic)
	{
		switch (Std.string(packet.cmd))
		{
			case 'RoomInfo':
				var seed:String = packet.seed_name;
				// A different room on the same address: the old progress does not apply.
				if (seedName.length > 0 && seedName != seed) resetSeed();
				seedName = seed;
				var games:Array<String> = packet.games;
				sendPacket({cmd: 'GetDataPackage', games: games});
				sendPacket({
					cmd: 'Connect',
					game: GAME,
					name: slotName,
					password: password,
					uuid: 'psychpelago-$slotName',
					version: {major: 0, minor: 6, build: 4, "class": 'Version'},
					items_handling: 7,
					tags: [],
					slot_data: true
				});

			case 'DataPackage':
				var games:Dynamic = packet.data.games;
				for (game in Reflect.fields(games))
				{
					var data:Dynamic = Reflect.field(games, game);
					itemNames.set(game, invert(data.item_name_to_id));
					locationNames.set(game, invert(data.location_name_to_id));
				}

			case 'ConnectionRefused':
				var errors:Array<String> = packet.errors;
				wanted = false;
				socket.close();
				socket = null;
				setStatus(Offline, 'Refused: ' + (errors != null ? errors.join(', ') : 'unknown reason'));
				log(statusText, 0xFF6060);

			case 'Connected':
				onSlotConnected(packet);

			case 'ReceivedItems':
				var index:Int = packet.index;
				var items:Array<Dynamic> = packet.items;
				if (index == 0) received = [];
				if (index != received.length)
				{
					sendPacket({cmd: 'Sync'});
					return;
				}
				for (item in items) received.push(Std.int(item.item));
				revision++;

			case 'RoomUpdate':
				if (packet.checked_locations != null)
				{
					var locations:Array<Int> = packet.checked_locations;
					for (location in locations) checked.set(location, true);
					revision++;
					progressChanged();
				}

			case 'Retrieved':
				var keys:Dynamic = packet.keys;
				for (key in Reflect.fields(keys))
				{
					var player:Null<Int> = Std.parseInt(key.substr(key.lastIndexOf('_') + 1));
					var data:Dynamic = Reflect.field(keys, key);
					if (player != null && data != null && data.songs != null)
						modNames.set(player, readModNames(data.songs));
				}

			case 'PrintJSON':
				var parts:Array<Dynamic> = packet.data;
				if (onLog != null) onLog(renderText(parts));

			case 'Bounced':
				var tags:Array<String> = packet.tags;
				var data:Dynamic = packet.data;
				if (tags != null && tags.indexOf('DeathLink') >= 0 && data != null && data.time != lastDeathTime)
				{
					lastDeathTime = data.time;
					var message:String = data.cause != null ? data.cause : '${data.source} died';
					log(message, 0xFF6060);
					if (deathLink && onDeathLink != null) onDeathLink(message);
				}

			case 'InvalidPacket':
				log('Server rejected a message: ${packet.text}', 0xFF6060);
		}
	}

	function onSlotConnected(packet:Dynamic)
	{
		slot = packet.slot;
		team = packet.team;

		slotNames = new Map();
		slotGames = new Map();
		var players:Array<Dynamic> = packet.players;
		for (player in players)
			if (player.team == team) slotNames.set(player.slot, player.alias);

		var info:Dynamic = packet.slot_info;
		var others:Array<String> = [];
		for (key in Reflect.fields(info))
		{
			var number:Int = Std.parseInt(key);
			var game:String = Reflect.field(info, key).game;
			slotGames.set(number, game);
			if (game == GAME && number != slot) others.push('_read_slot_data_$number');
		}

		var data:Dynamic = packet.slot_data;
		songs = data.songs;
		tokenItem = data.token_item;
		tokensRequired = data.tokens_required;
		allSongs = data.all_songs == true;
		minimumAccuracy = data.minimum_accuracy;
		minimumDifficulty = data.minimum_difficulty;
		deathLink = data.death_link == true;
		modNames.set(slot, readModNames(data.songs));

		var done:Array<Int> = packet.checked_locations;
		for (location in done) checked.set(location, true);

		everConnected = true;
		setStatus(Connected, 'Connected as $slotName');
		revision++;

		if (deathLink) sendPacket({cmd: 'ConnectUpdate', tags: ['DeathLink']});
		if (others.length > 0) sendPacket({cmd: 'Get', keys: others});

		// The owner may add checks it saved while offline.
		if (onConnected != null) onConnected();
		flushChecks();
		checkAllSongs();
		if (goalDone) sendPacket({cmd: 'StatusUpdate', status: 30});
	}

	/** Restores progress saved by a previous session of the same seed. **/
	public function restore(locations:Array<Int>, goal:Bool)
	{
		for (location in locations) checked.set(location, true);
		goalDone = goalDone || goal;
		revision++;
	}

	function flushChecks()
	{
		var all:Array<Int> = [for (location in checked.keys()) location];
		if (all.length > 0) sendPacket({cmd: 'LocationChecks', locations: all});
	}

	public function sendChecks(locations:Array<Int>)
	{
		var fresh:Array<Int> = [for (location in locations) if (!checked.exists(location)) location];
		if (fresh.length < 1) return;

		for (location in fresh) checked.set(location, true);
		revision++;
		progressChanged();
		if (status == Connected) sendPacket({cmd: 'LocationChecks', locations: fresh});
		else log('Offline: ${fresh.length} check(s) saved, they will be sent on reconnect.', 0xFFD060);
		checkAllSongs();
	}

	public function clearedCount():Int
	{
		var count:Int = 0;
		for (song in songs)
			if (isCleared(song)) count++;
		return count;
	}

	function checkAllSongs()
		if (allSongs && hasSeed && clearedCount() == songs.length) completeGoal();

	public function completeGoal()
	{
		if (goalDone) return;
		goalDone = true;
		revision++;
		progressChanged();
		if (status == Connected) sendPacket({cmd: 'StatusUpdate', status: 30});
		log('Goal complete!', 0x60FF80);
	}

	inline function progressChanged()
		if (onProgress != null) onProgress();

	public function say(text:String)
	{
		if (status == Connected) sendPacket({cmd: 'Say', text: text});
		else log('Not connected.', 0xFF6060);
	}

	public function sendDeath(cause:String)
	{
		if (status != Connected || !deathLink) return;
		lastDeathTime = Sys.time();
		sendPacket({cmd: 'Bounce', tags: ['DeathLink'], data: {time: lastDeathTime, source: slotName, cause: cause}});
	}

	public function itemCount(item:Int):Int
	{
		var count:Int = 0;
		for (id in received)
			if (id == item) count++;
		return count;
	}

	public function tokens():Int
		return itemCount(tokenItem);

	public function isUnlocked(song:APSong):Bool
		return song.goal ? tokens() >= tokensRequired : itemCount(song.item) > 0;

	public function isCleared(song:APSong):Bool
	{
		if (song.goal) return goalDone;
		for (location in song.locations)
			if (!checked.exists(location)) return false;
		return true;
	}

	function sendPacket(packet:Dynamic)
		if (socket != null) socket.send(Json.stringify([packet]));

	function setStatus(status:APStatus, text:String)
	{
		this.status = status;
		statusText = text;
		revision++;
	}

	public function log(text:String, color:Int = WHITE)
		if (onLog != null) onLog([{text: text, color: color}]);

	static function invert(table:Dynamic):Map<String, String>
	{
		var result:Map<String, String> = new Map();
		for (name in Reflect.fields(table))
			result.set(Std.string(Reflect.field(table, name)), name);
		return result;
	}

	static function readModNames(songs:Array<Dynamic>):Map<String, String>
	{
		var result:Map<String, String> = new Map();
		for (song in songs)
			if (song.vanilla != true) result.set(song.name, song.song);
		return result;
	}

	/** "Mod Song 003 - Check 1" becomes "Real Name - Check 1". **/
	function realName(name:String, player:Int):String
	{
		var names:Map<String, String> = modNames.get(player);
		if (names == null) return name;

		var split:Int = name.indexOf(' - Check ');
		var base:String = split < 0 ? name : name.substr(0, split);
		var real:String = names.get(base);
		if (real == null) return name;
		return split < 0 ? real : real + name.substr(split);
	}

	function lookup(tables:Map<String, Map<String, String>>, player:Int, id:String):String
	{
		var game:String = slotGames.get(player);
		var table:Map<String, String> = game != null ? tables.get(game) : null;
		var name:String = table != null ? table.get(id) : null;
		if (name == null)
		{
			var shared:Map<String, String> = tables.get('Archipelago');
			name = shared != null ? shared.get(id) : null;
		}
		if (name == null) return '#$id';
		return game == GAME ? realName(name, player) : name;
	}

	function renderText(parts:Array<Dynamic>):Array<APSegment>
	{
		var result:Array<APSegment> = [];
		for (part in parts)
		{
			var text:String = part.text != null ? part.text : '';
			var color:Int = WHITE;
			switch (Std.string(part.type))
			{
				case 'player_id':
					var player:Int = Std.parseInt(text);
					color = player == slot ? 0xEE00EE : 0xFAFAD2;
					var name:String = slotNames.get(player);
					if (name != null) text = name;
				case 'item_id':
					var flags:Int = part.flags != null ? part.flags : 0;
					color = (flags & 1) != 0 ? 0xAF99EF : (flags & 2) != 0 ? 0x6D8BE8 : (flags & 4) != 0 ? 0xFA8072 : 0x00EEEE;
					text = lookup(itemNames, part.player, text);
				case 'location_id':
					color = 0x00FF7F;
					text = lookup(locationNames, part.player, text);
				case 'entrance_name':
					color = 0x6495ED;
				case 'hint_status':
					color = 0xFFD060;
			}
			result.push({text: text, color: color});
		}
		return result;
	}
}
