package archipelago;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.crypto.Base64;
import sys.net.Host;
import sys.net.Socket;
import sys.thread.Deque;
import sys.thread.Thread;

enum APSocketEvent
{
	Opened;
	Message(text:String);
	Closed(reason:String);
}

/**
 * Small WebSocket client (ws:// and wss://) running on its own thread.
 * The game thread only talks to it through `send`, `poll` and `close`.
 */
class APSocket
{
	static inline var TIMEOUT:Float = 10;
	static inline var MAX_MESSAGE:Int = 64 * 1024 * 1024;

	var events:Deque<APSocketEvent> = new Deque();
	var outgoing:Deque<String> = new Deque();
	var closing:Bool = false;

	var socket:Socket;
	var pending:Bytes = Bytes.alloc(65536);
	var pendingLength:Int = 0;
	var chunk:Bytes = Bytes.alloc(16384);
	var fragments:BytesBuffer = null;

	/** `urls` are tried in order until one of them accepts the connection. **/
	public function new(urls:Array<String>)
	{
		Thread.create(() -> run(urls));
	}

	public function send(text:String)
		outgoing.add(text);

	public function poll():Null<APSocketEvent>
		return events.pop(false);

	public function close()
		closing = true;

	function run(urls:Array<String>)
	{
		var opened:Bool = false;
		var lastError:String = 'Could not connect';
		for (url in urls)
		{
			if (closing) break;
			try
			{
				open(url);
				opened = true;
				break;
			}
			catch (e:Dynamic)
			{
				lastError = '$url: ${Std.string(e)}';
				shutdown();
			}
		}

		if (!opened)
		{
			events.add(Closed(lastError));
			return;
		}

		events.add(Opened);
		var reason:String = 'Disconnected';
		try
		{
			while (!closing)
			{
				var text:String = outgoing.pop(false);
				while (text != null)
				{
					writeFrame(0x1, Bytes.ofString(text));
					text = outgoing.pop(false);
				}

				var received:Bool = receive();
				if (!parseFrames()) break;
				if (!received) Sys.sleep(0.02);
			}
		}
		catch (e:Dynamic)
		{
			reason = 'Connection lost: ${Std.string(e)}';
		}
		shutdown();
		events.add(Closed(reason));
	}

	function open(url:String)
	{
		var pattern:EReg = ~/^(wss?):\/\/([^\/:]+):([0-9]+)/;
		if (!pattern.match(url)) throw 'Invalid address';

		var secure:Bool = pattern.matched(1) == 'wss';
		var host:String = pattern.matched(2);
		var port:Int = Std.parseInt(pattern.matched(3));

		pendingLength = 0;
		fragments = null;
		if (secure)
		{
			var ssl = new sys.ssl.Socket();
			ssl.setHostname(host);
			socket = ssl;
		}
		else
			socket = new Socket();

		socket.setTimeout(TIMEOUT);
		socket.connect(new Host(host), port);
		socket.setBlocking(false);

		var keyBytes:Bytes = Bytes.alloc(16);
		for (i in 0...16) keyBytes.set(i, Std.random(256));
		writeAll(Bytes.ofString('GET / HTTP/1.1\r\n'
			+ 'Host: $host:$port\r\n'
			+ 'Upgrade: websocket\r\n'
			+ 'Connection: Upgrade\r\n'
			+ 'Sec-WebSocket-Key: ${Base64.encode(keyBytes)}\r\n'
			+ 'Sec-WebSocket-Version: 13\r\n\r\n'));

		var deadline:Float = Sys.time() + TIMEOUT;
		while (Sys.time() < deadline && !closing)
		{
			var received:Bool = receive();
			var end:Int = headerEnd();
			if (end >= 0)
			{
				var header:String = pending.getString(0, end);
				if (header.indexOf(' 101') < 0) throw 'Server refused the WebSocket upgrade';
				consume(end);
				return;
			}
			if (!received) Sys.sleep(0.02);
		}
		throw 'Timed out';
	}

	function headerEnd():Int
	{
		var i:Int = 3;
		while (i < pendingLength)
		{
			if (pending.get(i - 3) == 13 && pending.get(i - 2) == 10 && pending.get(i - 1) == 13 && pending.get(i) == 10)
				return i + 1;
			i++;
		}
		return -1;
	}

	/** Reads whatever is available without waiting. **/
	function receive():Bool
	{
		var received:Bool = false;
		while (true)
		{
			var length:Int = 0;
			try
				length = socket.input.readBytes(chunk, 0, chunk.length)
			catch (e:haxe.io.Error)
			{
				if (e.match(Blocked)) break;
				throw e;
			}
			if (length <= 0) break;

			if (pendingLength + length > pending.length)
			{
				var bigger:Bytes = Bytes.alloc((pendingLength + length) * 2);
				bigger.blit(0, pending, 0, pendingLength);
				pending = bigger;
			}
			pending.blit(pendingLength, chunk, 0, length);
			pendingLength += length;
			received = true;
			if (pendingLength > MAX_MESSAGE) throw 'Message too large';
		}
		return received;
	}

	function consume(count:Int)
	{
		pendingLength -= count;
		if (pendingLength > 0) pending.blit(0, pending, count, pendingLength);
	}

	/** Returns false once the server closes the connection. **/
	function parseFrames():Bool
	{
		while (pendingLength >= 2)
		{
			var first:Int = pending.get(0);
			var second:Int = pending.get(1);
			var fin:Bool = (first & 0x80) != 0;
			var opcode:Int = first & 0x0F;
			var masked:Bool = (second & 0x80) != 0;
			var length:Int = second & 0x7F;
			var offset:Int = 2;

			if (length == 126)
			{
				if (pendingLength < 4) return true;
				length = (pending.get(2) << 8) | pending.get(3);
				offset = 4;
			}
			else if (length == 127)
			{
				if (pendingLength < 10) return true;
				for (i in 2...6)
					if (pending.get(i) != 0) throw 'Message too large';
				length = (pending.get(6) << 24) | (pending.get(7) << 16) | (pending.get(8) << 8) | pending.get(9);
				if (length < 0 || length > MAX_MESSAGE) throw 'Message too large';
				offset = 10;
			}

			var maskOffset:Int = offset;
			if (masked) offset += 4;
			if (pendingLength < offset + length) return true;

			var payload:Bytes = pending.sub(offset, length);
			if (masked)
				for (i in 0...length)
					payload.set(i, payload.get(i) ^ pending.get(maskOffset + (i & 3)));
			consume(offset + length);

			switch (opcode)
			{
				case 0x0, 0x1, 0x2:
					if (opcode != 0x0) fragments = new BytesBuffer();
					if (fragments == null) continue;
					fragments.add(payload);
					if (fragments.length > MAX_MESSAGE) throw 'Message too large';
					if (fin)
					{
						var whole:Bytes = fragments.getBytes();
						fragments = null;
						events.add(Message(whole.toString()));
					}
				case 0x8:
					return false;
				case 0x9:
					writeFrame(0xA, payload);
				default:
			}
		}
		return true;
	}

	function writeFrame(opcode:Int, payload:Bytes)
	{
		var length:Int = payload.length;
		var header:Int = length < 126 ? 2 : (length <= 0xFFFF ? 4 : 10);
		var frame:Bytes = Bytes.alloc(header + 4 + length);
		frame.set(0, 0x80 | opcode);
		if (header == 2)
			frame.set(1, 0x80 | length);
		else if (header == 4)
		{
			frame.set(1, 0x80 | 126);
			frame.set(2, length >> 8);
			frame.set(3, length & 0xFF);
		}
		else
		{
			frame.set(1, 0x80 | 127);
			for (i in 0...4) frame.set(2 + i, 0);
			for (i in 0...4) frame.set(6 + i, (length >>> (24 - i * 8)) & 0xFF);
		}

		for (i in 0...4) frame.set(header + i, Std.random(256));
		for (i in 0...length)
			frame.set(header + 4 + i, payload.get(i) ^ frame.get(header + (i & 3)));
		writeAll(frame);
	}

	function writeAll(data:Bytes)
	{
		var position:Int = 0;
		var deadline:Float = Sys.time() + TIMEOUT;
		while (position < data.length)
		{
			var written:Int = 0;
			try
				written = socket.output.writeBytes(data, position, data.length - position)
			catch (e:haxe.io.Error)
			{
				if (!e.match(Blocked)) throw e;
			}
			position += written;
			if (written <= 0)
			{
				if (Sys.time() > deadline) throw 'Send timed out';
				Sys.sleep(0.01);
			}
		}
	}

	function shutdown()
	{
		if (socket == null) return;
		try socket.close() catch (e:Dynamic) {}
		socket = null;
	}
}
