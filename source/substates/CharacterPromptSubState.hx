package substates;

import backend.PlayableCharacters;

/** Asked before a song: play it with the chosen character or with the song's own? **/
class CharacterPromptSubState extends MusicBeatSubstate
{
	var onChoose:Bool->Void;
	var options:Array<FlxText> = [];
	var selected:Int = 0;
	var waitFrame:Bool = true;
	var mouseWasVisible:Bool = false;

	public function new(onChoose:Bool->Void)
	{
		super();
		this.onChoose = onChoose;
	}

	override function create()
	{
		super.create();

		var shade:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		shade.alpha = 0.75;
		add(shade);

		var name:String = PlayableCharacters.displayName(PlayableCharacters.selected);
		var question:FlxText = new FlxText(50, 230, FlxG.width - 100, 'Use $name in this song?', 40);
		question.setFormat(Paths.font('vcr.ttf'), 40, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(question);

		var hint:FlxText = new FlxText(50, 290, FlxG.width - 100,
			'Pick NO for songs with their own animations, like Blazin.', 18);
		hint.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.GRAY, CENTER);
		add(hint);

		for (i => label in ['YES', 'NO'])
		{
			var option:FlxText = new FlxText(FlxG.width / 2 - 220 + i * 290, 380, 150, label, 48);
			option.setFormat(Paths.font('vcr.ttf'), 48, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			options.push(option);
			add(option);
		}

		mouseWasVisible = FlxG.mouse.visible;
		FlxG.mouse.visible = true;
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		refresh();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (waitFrame)
		{
			// The press that opened this window must not answer it
			waitFrame = false;
			return;
		}

		if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			selected = 1 - selected;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			refresh();
		}

		var clicked:Int = -1;
		if (FlxG.mouse.justPressed)
			for (i => option in options)
				if (FlxG.mouse.overlaps(option)) clicked = i;

		if (controls.ACCEPT || clicked >= 0)
		{
			if (clicked >= 0) selected = clicked;
			FlxG.sound.play(Paths.sound('confirmMenu'));
			onChoose(selected == 0);
			close();
		}
		else if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}

	function refresh()
	{
		for (i => option in options)
			option.color = i == selected ? FlxColor.YELLOW : FlxColor.WHITE;
	}

	override function destroy()
	{
		FlxG.mouse.visible = mouseWasVisible;
		super.destroy();
	}
}
