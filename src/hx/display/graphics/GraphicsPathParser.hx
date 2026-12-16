package hx.display.graphics;

/** 只接受明确支持的路径命令，遇到残缺参数立即报错。 */
class GraphicsPathParser {
	private static final _number:EReg = ~/^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/;
	private static final _token:EReg = ~/[a-zA-Z]|[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/;
	private static final _separator:EReg = ~/^[,\s]*$/;

	public static function number(value:String):Float {
		if (value == null || !_number.match(StringTools.trim(value))) throw "无效矢量数值：" + value;
		var n:Float = Std.parseFloat(value);
		if (!Math.isFinite(n)) throw "矢量数值超出范围";
		return n;
	}

	private static function tokens(value:String):Array<String> {
		if (value == null) throw "缺少路径或坐标";
		var result:Array<String> = [];
		var offset:Int = 0;
		while (_token.matchSub(value, offset)) {
			var pos:{pos:Int, len:Int} = _token.matchedPos();
			if (!_separator.match(value.substring(offset, pos.pos))) throw "无效路径字符，位置 " + offset;
			result.push(_token.matched(0));
			offset = pos.pos + pos.len;
		}
		if (!_separator.match(value.substr(offset))) throw "无效路径结尾";
		return result;
	}

	public static function numbers(value:String):Array<Float> {
		return [for (s in tokens(value)) number(s)];
	}

	public static function parse(value:String, ox:Float = 0, oy:Float = 0):GraphicsPath {
		var parts:Array<String> = tokens(value);
		if (parts.length == 0 || parts[0].toUpperCase() != "M") throw "路径必须以 M 或 m 开始";
		var path:GraphicsPath = new GraphicsPath();
		var i:Int = 0;
		var cmd:String = "";
		var x:Float = -ox, y:Float = -oy, startX:Float = x, startY:Float = y;
		function read():Float {
			if (i >= parts.length) throw "路径参数不足：" + cmd;
			return number(parts[i++]);
		}
		while (i < parts.length) {
			if (parts[i].toUpperCase() != parts[i].toLowerCase()) cmd = parts[i++];
			var relative:Bool = cmd != cmd.toUpperCase();
			var dx:Float = relative ? x : -ox, dy:Float = relative ? y : -oy;
			switch cmd.toUpperCase() {
				case "M":
					x = dx + read(); y = dy + read();
					path.moveTo(x, y);
					startX = x; startY = y;
					cmd = relative ? "l" : "L";
				case "H", "V", "L":
					if (cmd.toUpperCase() != "V") x = dx + read();
					if (cmd.toUpperCase() != "H") y = dy + read();
					path.lineTo(x, y);
				case "Q", "C":
					var ax:Float = dx + read(), ay:Float = dy + read();
					var bx:Float = dx + read(), by:Float = dy + read();
					if (cmd.toUpperCase() == "Q") {
						x = bx; y = by;
						path.quadraticCurveTo(ax, ay, x, y);
					} else {
						x = dx + read(); y = dy + read();
						path.bezierCurveTo(ax, ay, bx, by, x, y);
					}
				case "Z":
					path.closePath();
					x = startX; y = startY;
					cmd = "";
				default: throw "不支持的路径命令或多余参数：" + cmd;
			}
		}
		return path;
	}
}
