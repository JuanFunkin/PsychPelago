package states;

import backend.PlayableCharacters;
import objects.Character;
import objects.HealthIcon;

/** Picks the character that replaces the player in every song. **/
class CharacterSelectState extends MusicBeatState
{
	var names:Array<String>;
	var selected:Int = 0;
	var preview:Character;
	var icon:HealthIcon;
	var nameText:FlxText;
	var askText:FlxText;
	var danceTimer:Float = 0;
	var singTimer:Float = 0;

	override function create()
	{
		super.create();
		Mods.currentModDirectory = '';

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFF33587A;
		bg.screenCenter();
		add(bg);

		nameText = new FlxText(0, 40, FlxG.width, '', 40);
		nameText.setFormat(Paths.font('vcr.ttf'), 40, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(nameText);

		var help:FlxText = new FlxText(0, FlxG.height - 40, FlxG.width,
			'LEFT/RIGHT choose   UP/DOWN try a pose   ACCEPT select   BACK return', 18);
		help.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(help);

		askText = new FlxText(0, FlxG.height - 84, FlxG.width, '', 24);
		askText.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.YELLOW, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(askText);
		refreshAsk();
		FlxG.mouse.visible = true;

		names = PlayableCharacters.list();
		selected = Std.int(Math.max(0, names.indexOf(PlayableCharacters.selected)));
		show();
	}

	function refreshAsk()
		askText.text = 'CTRL - Ask before each song (Recommended): ${PlayableCharacters.askEachSong ? 'ON' : 'OFF'}';

	override function destroy()
	{
		FlxG.mouse.visible = false;
		super.destroy();
	}

	function show()
	{
		if (preview != null)
		{
			remove(preview);
			preview.destroy();
			preview = null;
		}
		if (icon != null)
		{
			remove(icon);
			icon.destroy();
			icon = null;
		}

		var name:String = names[selected];
		var current:String = name == PlayableCharacters.selected ? '  (SELECTED)' : '';
		nameText.text = '< ${PlayableCharacters.displayName(name).toUpperCase()} >$current';

		preview = new Character(0, 0, name == '' ? 'bf' : name, true);
		preview.screenCenter();
		preview.y += 30;
		preview.alpha = name == '' ? 0.4 : 1;
		add(preview);

		if (name != '')
		{
			icon = new HealthIcon(preview.healthIcon, true);
			icon.setPosition((FlxG.width - icon.width) / 2, 90);
			add(icon);
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		singTimer -= elapsed;
		danceTimer += elapsed;
		if (danceTimer >= 0.5 && singTimer <= 0)
		{
			danceTimer = 0;
			preview.dance();
		}

		var step:Int = (controls.UI_LEFT_P ? -1 : 0) + (controls.UI_RIGHT_P ? 1 : 0);
		if (step != 0)
		{
			selected = FlxMath.wrap(selected + step, 0, names.length - 1);
			FlxG.sound.play(Paths.sound('scrollMenu'));
			show();
		}

		if (controls.UI_UP_P || controls.UI_DOWN_P)
		{
			preview.playAnim(controls.UI_UP_P ? 'singUP' : 'singDOWN', true);
			singTimer = 0.8;
		}

		if (FlxG.keys.justPressed.CONTROL || (FlxG.mouse.justPressed && FlxG.mouse.overlaps(askText)))
		{
			PlayableCharacters.askEachSong = !PlayableCharacters.askEachSong;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			refreshAsk();
		}

		if (controls.ACCEPT)
		{
			PlayableCharacters.selected = names[selected];
			FlxG.sound.play(Paths.sound('confirmMenu'));
			MusicBeatState.switchState(new FreeplayState());
		}
		else if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new FreeplayState());
		}
	}
}
