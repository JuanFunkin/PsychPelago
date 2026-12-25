package archipelago;

import archipelago.APClient.APSegment;
import flixel.input.keyboard.FlxKey;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldType;
import openfl.text.TextFormat;

/**
 * Text client drawn over the whole game. It lives outside of Flixel so it works in every state.
 * While it is open the game ignores the keyboard and the mouse.
 * While it is closed, new messages show up for a few seconds and fade away.
 */
class APConsole extends Sprite
{
	static inline var MAX_LINES:Int = 200;
	static inline var MAX_POPUPS:Int = 6;
	static inline var FADE_TIME:Int = 800;

	public static var instance(default, null):APConsole;

	/** Set while the menu is waiting for a new key, so the old one does not open the console. **/
	public static var ignoreKeys:Bool = false;

	public var isOpen(default, null):Bool = false;

	var panel:Sprite = new Sprite();
	var popups:Sprite = new Sprite();
	var popupList:Array<{box:Sprite, expires:Int}> = [];
	var background:Sprite = new Sprite();
	var output:TextField = new TextField();
	var input:TextField = new TextField();
	var lines:Array<Array<APSegment>> = [];
	var history:Array<String> = [];
	var historyIndex:Int = 0;
	var focusNextFrame:Bool = false;
	var mouseWasVisible:Bool = false;

	public static function create()
	{
		if (instance != null) return;
		instance = new APConsole();
		Lib.current.stage.addChild(instance);
	}

	function new()
	{
		super();
		addChild(popups);
		addChild(panel);
		panel.addChild(background);

		output.multiline = true;
		output.wordWrap = true;
		panel.addChild(output);

		input.type = TextFieldType.INPUT;
		input.maxChars = 300;
		panel.addChild(input);
		panel.visible = false;
		popups.mouseEnabled = popups.mouseChildren = false;

		var stage = Lib.current.stage;
		// High priority so these run before the game's own listeners.
		stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown, false, 100);
		stage.addEventListener(Event.RESIZE, function(_) layout());
		stage.addEventListener(Event.ENTER_FRAME, onFrame);
		addEventListener(MouseEvent.MOUSE_WHEEL, function(event:MouseEvent)
		{
			output.scrollV -= event.delta > 0 ? 2 : -2;
		});
		layout();
	}

	/** Applies size, opacity and font from the settings. **/
	public function layout()
	{
		var settings = APData.settings;
		var stage = Lib.current.stage;
		var w:Float = Math.max(320, stage.stageWidth * settings.consoleWidth / 100);
		var h:Float = Math.max(180, stage.stageHeight * settings.consoleHeight / 100);
		var size:Int = settings.consoleFontSize;
		var inputHeight:Float = size + 12;

		panel.x = 8;
		panel.y = stage.stageHeight - h - 8;
		placePopups();

		background.graphics.clear();
		background.graphics.beginFill(0x000000, settings.consoleOpacity / 100);
		background.graphics.drawRect(0, 0, w, h);
		background.graphics.endFill();
		background.graphics.beginFill(0xFFFFFF, 0.12);
		background.graphics.drawRect(4, h - inputHeight - 4, w - 8, inputHeight);
		background.graphics.endFill();

		var format:TextFormat = new TextFormat('_sans', size, 0xFFFFFF);
		output.defaultTextFormat = format;
		input.defaultTextFormat = format;
		input.setTextFormat(format);
		output.x = 6;
		output.y = 4;
		output.width = w - 12;
		output.height = h - inputHeight - 12;
		input.x = 8;
		input.y = h - inputHeight - 1;
		input.width = w - 16;
		input.height = inputHeight - 4;
		redraw();
	}

	public function add(segments:Array<APSegment>)
	{
		lines.push(segments);
		while (lines.length > MAX_LINES) lines.shift();
		if (isOpen) redraw();
		else if (APData.settings.consolePopups) popup(segments);
	}

	function popup(segments:Array<APSegment>)
	{
		var settings = APData.settings;
		var width:Float = Math.max(320, Lib.current.stage.stageWidth * settings.consoleWidth / 100);

		var field:TextField = new TextField();
		field.defaultTextFormat = new TextFormat('_sans', settings.consoleFontSize, 0xFFFFFF);
		field.multiline = field.wordWrap = true;
		field.selectable = false;
		field.width = width - 12;
		field.x = 6;
		field.y = 2;

		var text:String = [for (segment in segments) segment.text].join('');
		field.text = text;
		var position:Int = 0;
		for (segment in segments)
		{
			var end:Int = position + segment.text.length;
			if (end > position && end <= field.text.length)
				field.setTextFormat(new TextFormat(null, null, segment.color), position, end);
			position = end;
		}
		field.height = field.textHeight + 6;

		var box:Sprite = new Sprite();
		box.graphics.beginFill(0x000000, settings.consoleOpacity / 100);
		box.graphics.drawRect(0, 0, width, field.height + 2);
		box.graphics.endFill();
		box.addChild(field);
		popups.addChild(box);

		popupList.push({box: box, expires: Lib.getTimer() + settings.popupSeconds * 1000});
		while (popupList.length > MAX_POPUPS) popups.removeChild(popupList.shift().box);
		placePopups();
	}

	/** Newest message at the bottom. **/
	function placePopups()
	{
		var y:Float = Lib.current.stage.stageHeight - 8;
		var i:Int = popupList.length - 1;
		while (i >= 0)
		{
			var box:Sprite = popupList[i].box;
			y -= box.height + 2;
			box.x = 8;
			box.y = y;
			i--;
		}
	}

	function clearPopups()
	{
		for (entry in popupList) popups.removeChild(entry.box);
		popupList = [];
	}

	function updatePopups()
	{
		var now:Int = Lib.getTimer();
		var removed:Bool = false;
		while (popupList.length > 0 && popupList[0].expires <= now)
		{
			popups.removeChild(popupList.shift().box);
			removed = true;
		}
		for (entry in popupList)
			entry.box.alpha = Math.min(1, (entry.expires - now) / FADE_TIME);
		if (removed) placePopups();
	}

	function redraw()
	{
		var text:StringBuf = new StringBuf();
		var colors:Array<{from:Int, to:Int, color:Int}> = [];
		var position:Int = 0;
		for (i => line in lines)
		{
			if (i > 0)
			{
				text.add('\n');
				position++;
			}
			for (segment in line)
			{
				// Newlines inside a message would be counted the same way, so keep them.
				text.add(segment.text);
				colors.push({from: position, to: position + segment.text.length, color: segment.color});
				position += segment.text.length;
			}
		}

		output.text = text.toString();
		var length:Int = output.text.length;
		for (range in colors)
			if (range.to > range.from && range.to <= length)
				output.setTextFormat(new TextFormat(null, null, range.color), range.from, range.to);
		output.scrollV = output.maxScrollV;
	}

	public function toggle()
	{
		isOpen = !isOpen;
		panel.visible = isOpen;
		if (isOpen)
		{
			clearPopups();
			var state = FlxG.state;
			if (APData.settings.consolePauses && state is PlayState) (cast state : PlayState).pauseForConsole();

			mouseWasVisible = FlxG.mouse.visible;
			FlxG.mouse.visible = true;
			FlxG.keys.reset(); // Releases whatever was being held
			FlxG.keys.enabled = false;
			FlxG.mouse.enabled = false;
			layout();
			// Waiting a frame keeps the toggle key from being typed into the box.
			focusNextFrame = true;
		}
		else
		{
			Lib.current.stage.focus = null;
			FlxG.mouse.visible = mouseWasVisible;
			FlxG.keys.reset();
			FlxG.keys.enabled = true;
			FlxG.mouse.enabled = true;
		}
	}

	function onFrame(_)
	{
		if (!isOpen)
		{
			updatePopups();
			return;
		}
		if (focusNextFrame)
		{
			focusNextFrame = false;
			input.text = '';
		}
		// Clicking elsewhere or changing state must not take the focus away.
		if (Lib.current.stage.focus != input) Lib.current.stage.focus = input;
	}

	function onKeyDown(event:KeyboardEvent)
	{
		if (ignoreKeys) return;

		var key:FlxKey = event.keyCode;
		var isToggle:Bool = event.keyCode == APData.settings.consoleKey;
		if (!isOpen)
		{
			if (!isToggle || PsychUIInputText.focusOn != null) return;
			toggle();
			event.stopImmediatePropagation();
			return;
		}

		// A letter or number used as the console key only closes it while the box is empty.
		var code:Int = event.keyCode;
		var printable:Bool = (code >= 65 && code <= 90) || (code >= 48 && code <= 57) || code == 32;
		if (key == FlxKey.ESCAPE || (isToggle && (!printable || input.text.length == 0)))
		{
			toggle();
			event.stopImmediatePropagation();
			return;
		}

		switch (key)
		{
			case ENTER:
				var message:String = StringTools.trim(input.text);
				input.text = '';
				if (message.length > 0)
				{
					history.push(message);
					historyIndex = history.length;
					APGame.client.say(message);
				}
			case UP | DOWN:
				if (history.length > 0)
				{
					historyIndex = Std.int(Math.max(0, Math.min(history.length, historyIndex + (key == FlxKey.UP ? -1 : 1))));
					input.text = historyIndex < history.length ? history[historyIndex] : '';
					input.setSelection(input.text.length, input.text.length);
				}
			case PAGEUP:
				output.scrollV -= 5;
			case PAGEDOWN:
				output.scrollV += 5;
			default:
		}
	}
}
