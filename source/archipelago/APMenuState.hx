package archipelago;

import archipelago.APClient;
import flixel.input.keyboard.FlxKey;
import openfl.events.KeyboardEvent;
import states.FreeplayState;
import states.MainMenuState;

private typedef Row =
{
	var label:Void->String;
	@:optional var change:Int->Void;
	@:optional var accept:Void->Void;
	@:optional var input:PsychUIInputText;
	@:optional var header:Bool;
}

/** Connection, YAML setup and console settings. **/
class APMenuState extends MusicBeatState
{
	static inline var VISIBLE_ROWS:Int = 16;
	static inline var ROW_HEIGHT:Int = 34;
	static inline var TOP:Int = 80;

	static var lastSelected:Int = 1;

	var rows:Array<Row> = [];
	var texts:Array<FlxText> = [];
	var selected:Int = 0;
	var scroll:Int = 0;
	var message:FlxText;
	var songs:Array<archipelago.APSongs.APLocalSong>;
	var waitingKey:Bool = false;
	var waitingConnection:Bool = false;
	var wasTyping:Bool = false;

	override function create()
	{
		super.create();
		persistentUpdate = true;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence('In the Archipelago Menu', null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFF4B3F72;
		bg.screenCenter();
		add(bg);

		var shade:FlxSprite = new FlxSprite(60, 20).makeGraphic(FlxG.width - 120, FlxG.height - 40, FlxColor.BLACK);
		shade.alpha = 0.65;
		add(shade);

		var title:FlxText = new FlxText(0, 30, FlxG.width, 'ARCHIPELAGO', 32);
		title.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, CENTER);
		add(title);

		songs = APSongs.collect();
		buildRows();

		for (row in rows)
		{
			var text:FlxText = new FlxText(100, 0, FlxG.width - 200, '', 24);
			text.setFormat(Paths.font('vcr.ttf'), row.header == true ? 20 : 24, FlxColor.WHITE, LEFT);
			texts.push(text);
			add(text);
			if (row.input != null) add(row.input);
		}

		message = new FlxText(80, FlxG.height - 84, FlxG.width - 160, '', 18);
		message.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.YELLOW, CENTER);
		add(message);

		var help:FlxText = new FlxText(0, FlxG.height - 36, FlxG.width, 'UP/DOWN move   LEFT/RIGHT change   ACCEPT select or type   BACK return', 16);
		help.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.GRAY, CENTER);
		add(help);

		selected = lastSelected;
		FlxG.mouse.visible = true;
		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, captureKey);
		refresh();
	}

	function buildRows()
	{
		var settings = APData.settings;

		header('CONNECTION');
		inputRow('Server', settings.server, function(value) settings.server = value);
		inputRow('Slot name', settings.slotName, function(value) settings.slotName = value);
		inputRow('Password', settings.password, function(value) settings.password = value, true);
		rows.push({
			label: function() return APGame.client.status == Connected ? '> GO TO FREEPLAY' : '> CONNECT',
			accept: connect
		});
		rows.push({
			label: function() return '> DISCONNECT (back to the normal Freeplay)',
			accept: function()
			{
				waitingConnection = false;
				APGame.client.leave();
			}
		});

		header('YOUR YAML');
		rows.push({
			label: function() return '> CHOOSE SONGS  (${APSongs.selected().length} of ${songs.length})',
			accept: function()
			{
				persistentUpdate = false;
				openSubState(new APSongSelectSubState(songs));
			}
		});
		rows.push({
			label: function() return 'Starting songs: < ${Std.int(Math.min(settings.startingSongs, APSongs.maxStartingSongs()))} >',
			change: function(step)
			{
				var max:Int = APSongs.maxStartingSongs();
				var current:Int = Std.int(Math.min(settings.startingSongs, max));
				settings.startingSongs = FlxMath.wrap(current + step, 1, max);
			}
		});
		number('Checks per song', function() return settings.checksPerSong, function(v) settings.checksPerSong = v, 1, 3);
		number('Funk Tokens', function() return settings.funkTokens, function(v) settings.funkTokens = v, 1, 50);
		number('Tokens required', function() return settings.tokensRequired, function(v) settings.tokensRequired = v, 10, 100, 5, '%');
		number('Minimum accuracy', function() return settings.minimumAccuracy, function(v) settings.minimumAccuracy = v, 0, 100, 5, '%');
		rows.push({
			label: function() return 'Minimum difficulty: < ${['Any', 'Normal', 'Hard'][settings.minimumDifficulty]} >',
			change: function(step) settings.minimumDifficulty = FlxMath.wrap(settings.minimumDifficulty + step, 0, 2)
		});
		rows.push({
			label: function() return 'DeathLink: < ${settings.deathLink ? 'On' : 'Off'} >',
			change: function(_) settings.deathLink = !settings.deathLink,
			accept: function() settings.deathLink = !settings.deathLink
		});
		toggleGoal();
		rows.push({
			label: function() return settings.goalAllSongs ? 'Goal song: (not used)' : 'Goal song: < ${settings.goalSong} >',
			change: function(step)
			{
				var names:Array<String> = ['random'].concat([for (song in APSongs.selected()) APSongs.label(song)]);
				var index:Int = Std.int(Math.max(0, names.indexOf(settings.goalSong)));
				settings.goalSong = names[FlxMath.wrap(index + step, 0, names.length - 1)];
			}
		});
		rows.push({label: function() return '> EXPORT YAML', accept: export});

		header('TEXT CLIENT');
		rows.push({
			label: function() return waitingKey ? 'Press the new key... (ESC cancels)' : 'Open/close key: ${(settings.consoleKey : FlxKey).toString()}',
			accept: function()
			{
				waitingKey = true;
				APConsole.ignoreKeys = true;
			}
		});
		number('Opacity', function() return settings.consoleOpacity, function(v) settings.consoleOpacity = v, 10, 100, 5, '%');
		number('Width', function() return settings.consoleWidth, function(v) settings.consoleWidth = v, 25, 100, 5, '%');
		number('Height', function() return settings.consoleHeight, function(v) settings.consoleHeight = v, 20, 95, 5, '%');
		number('Font size', function() return settings.consoleFontSize, function(v) settings.consoleFontSize = v, 10, 32);
		toggle('Pause the song when opened', function() return settings.consolePauses, function(v) settings.consolePauses = v);
		toggle('Messages while closed', function() return settings.consolePopups, function(v) settings.consolePopups = v);
		number('Message time', function() return settings.popupSeconds, function(v) settings.popupSeconds = v, 2, 30, 1, 's');
		rows.push({label: function() return '> SHOW / HIDE TEXT CLIENT', accept: function() APConsole.instance.toggle()});
	}

	function toggleGoal()
	{
		var settings = APData.settings;
		var flip = function() settings.goalAllSongs = !settings.goalAllSongs;
		rows.push({
			label: function() return 'Goal: < ${settings.goalAllSongs ? 'Clear all songs (no tokens)' : 'Final song (Funk Tokens)'} >',
			change: function(_) flip(),
			accept: flip
		});
	}

	function header(name:String)
		rows.push({label: function() return '--- $name ---', header: true});

	function number(name:String, get:Void->Int, set:Int->Void, min:Int, max:Int, step:Int = 1, unit:String = '')
	{
		rows.push({
			label: function() return '$name: < ${get()}$unit >',
			change: function(direction)
			{
				set(Std.int(Math.max(min, Math.min(max, get() + direction * step))));
				APConsole.instance.layout();
			}
		});
	}

	function toggle(name:String, get:Void->Bool, set:Bool->Void)
	{
		rows.push({
			label: function() return '$name: < ${get() ? 'On' : 'Off'} >',
			change: function(_) set(!get()),
			accept: function() set(!get())
		});
	}

	function inputRow(name:String, value:String, set:String->Void, secret:Bool = false)
	{
		var input:PsychUIInputText = new PsychUIInputText(340, 0, 500, value, 20);
		input.passwordMask = secret;
		input.onChange = function(_, current) set(current);
		rows.push({
			label: function() return '$name:',
			input: input,
			accept: function() PsychUIInputText.focusOn = input
		});
	}

	function connect()
	{
		var settings = APData.settings;
		if (APGame.client.status == Connected)
		{
			MusicBeatState.switchState(new FreeplayState());
			return;
		}
		APData.save();
		waitingConnection = true;
		APGame.client.connect(settings.server, settings.slotName, settings.password);
	}

	function export()
	{
		try
		{
			var path:String = APSongs.exportYaml();
			message.text = 'Saved to $path (inside the game folder).\nPut it in the Players folder of Archipelago.';
		}
		catch (e:Dynamic)
			message.text = 'Could not export: $e';
		APData.save();
	}

	function captureKey(event:KeyboardEvent)
	{
		if (!waitingKey) return;

		var key:FlxKey = event.keyCode;
		if (key != FlxKey.ESCAPE && key != FlxKey.ENTER && key != FlxKey.BACKSPACE && key.toString() != null)
			APData.settings.consoleKey = event.keyCode;
		waitingKey = false;
		wasTyping = true; // Do not let this same press move the menu.
		refresh();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		var client:APClient = APGame.client;
		if (waitingConnection)
		{
			if (client.status == Connected)
			{
				waitingConnection = false;
				FlxG.sound.play(Paths.sound('confirmMenu'));
				MusicBeatState.switchState(new FreeplayState());
				return;
			}
			if (client.status == Offline) waitingConnection = false;
			message.text = client.statusText;
		}

		var typing:Bool = PsychUIInputText.focusOn != null;
		ClientPrefs.toggleVolumeKeys(!typing);
		if (typing || wasTyping || waitingKey || APConsole.instance.isOpen)
		{
			// One frame of grace so the key that ended the typing does nothing else.
			if (typing && FlxG.keys.justPressed.ESCAPE) PsychUIInputText.focusOn = null;
			wasTyping = typing;
			if (!waitingKey) APConsole.ignoreKeys = false;
			refresh();
			return;
		}

		if (controls.UI_UP_P) move(-1);
		if (controls.UI_DOWN_P) move(1);
		if (FlxG.mouse.wheel != 0) move(-FlxG.mouse.wheel);

		var row:Row = rows[selected];
		if (row.change != null && (controls.UI_LEFT_P || controls.UI_RIGHT_P))
		{
			row.change(controls.UI_LEFT_P ? -1 : 1);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		}

		if (controls.ACCEPT && row.accept != null) row.accept();
		else if (FlxG.mouse.justPressed)
		{
			for (i => text in texts)
				if (text.visible && rows[i].header != true && FlxG.mouse.overlaps(text))
				{
					selected = i;
					if (rows[i].accept != null) rows[i].accept();
					else if (rows[i].change != null) rows[i].change(FlxG.mouse.x < FlxG.width / 2 ? 1 : -1);
				}
		}
		else if (controls.BACK)
		{
			APData.save();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
		}

		refresh();
	}

	function move(step:Int)
	{
		do
			selected = FlxMath.wrap(selected + step, 0, rows.length - 1)
		while (rows[selected].header == true);
		message.text = '';
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function refresh()
	{
		scroll = Std.int(Math.max(0, Math.min(rows.length - VISIBLE_ROWS, selected - Std.int(VISIBLE_ROWS / 2))));
		for (i => row in rows)
		{
			var shown:Bool = i >= scroll && i < scroll + VISIBLE_ROWS;
			var y:Float = TOP + (i - scroll) * ROW_HEIGHT;
			var text:FlxText = texts[i];
			text.visible = shown;
			text.y = y;
			text.text = row.label();
			text.color = row.header == true ? 0xFF9F8CFF : (i == selected ? FlxColor.YELLOW : FlxColor.WHITE);
			if (row.input != null)
			{
				row.input.visible = row.input.active = shown;
				row.input.y = y + 2;
			}
		}
	}

	override function closeSubState()
	{
		persistentUpdate = true;
		super.closeSubState();
		wasTyping = true;
	}

	override function destroy()
	{
		lastSelected = selected;
		APConsole.ignoreKeys = false;
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, captureKey);
		PsychUIInputText.focusOn = null;
		ClientPrefs.toggleVolumeKeys(true);
		super.destroy();
	}
}
