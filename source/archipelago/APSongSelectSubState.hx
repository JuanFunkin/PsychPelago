package archipelago;

import archipelago.APSongs.APLocalSong;

/** Checklist of the songs that go into the YAML. **/
class APSongSelectSubState extends MusicBeatSubstate
{
	static inline var VISIBLE_ROWS:Int = 16;

	var songs:Array<APLocalSong>;
	var texts:Array<FlxText> = [];
	var selected:Int = 0;
	var scroll:Int = 0;
	var waitFrame:Bool = true;

	public function new(songs:Array<APLocalSong>)
	{
		super();
		this.songs = songs;
	}

	override function create()
	{
		super.create();

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF120E22);
		add(bg);

		var help:FlxText = new FlxText(0, 24, FlxG.width, 'ACCEPT or click: toggle song    LEFT/RIGHT: toggle the whole mod    BACK: done', 18);
		help.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, CENTER);
		add(help);

		for (i in 0...VISIBLE_ROWS)
		{
			var text:FlxText = new FlxText(100, 70 + i * 38, FlxG.width - 200, '', 24);
			text.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, LEFT);
			texts.push(text);
			add(text);
		}
		refresh();
	}

	inline function included(song:APLocalSong):Bool
		return APData.settings.excluded.indexOf(APSongs.key(song.mod, song.song)) < 0;

	function set(song:APLocalSong, value:Bool)
	{
		var key:String = APSongs.key(song.mod, song.song);
		var excluded:Array<String> = APData.settings.excluded;
		excluded.remove(key);
		if (!value) excluded.push(key);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (waitFrame || songs.length == 0)
		{
			waitFrame = false;
			if (controls.BACK) close();
			return;
		}

		var step:Int = (controls.UI_UP_P ? -1 : 0) + (controls.UI_DOWN_P ? 1 : 0) - FlxG.mouse.wheel;
		if (step != 0)
		{
			selected = FlxMath.wrap(selected + step, 0, songs.length - 1);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		}

		var current:APLocalSong = songs[selected];
		if (controls.ACCEPT) set(current, !included(current));
		if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			var value:Bool = !included(current);
			for (song in songs)
				if (song.mod == current.mod) set(song, value);
		}
		if (FlxG.mouse.justPressed)
			for (i => text in texts)
				if (scroll + i < songs.length && FlxG.mouse.overlaps(text))
				{
					selected = scroll + i;
					set(songs[selected], !included(songs[selected]));
				}

		refresh();
		if (controls.BACK)
		{
			APData.save();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}

	function refresh()
	{
		scroll = Std.int(Math.max(0, Math.min(songs.length - VISIBLE_ROWS, selected - Std.int(VISIBLE_ROWS / 2))));
		for (i => text in texts)
		{
			var index:Int = scroll + i;
			if (index >= songs.length)
			{
				text.text = '';
				continue;
			}
			var song:APLocalSong = songs[index];
			var source:String = song.vanilla ? 'Vanilla' : (song.mod == '' ? 'mods/' : song.mod);
			text.text = '[${included(song) ? 'X' : ' '}] ${song.song}  -  $source';
			text.color = index == selected ? FlxColor.YELLOW : (included(song) ? FlxColor.WHITE : FlxColor.GRAY);
		}
	}
}
