package hx.timeline;

/** 只读取时间轴协议，不依赖界面加载器。 */
class TimelineParser {
	private static var _identifier:EReg = ~/^[a-zA-Z_][a-zA-Z0-9_]*$/;
	private static var _number:EReg = ~/^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$/;
	private static var _integer:EReg = ~/^[0-9]+$/;

	private static function integer(node:Xml, name:String, fallback:Int = -1):Int {
		var raw:String = node.get(name);
		if (raw == null && fallback >= 0) return fallback;
		if (raw == null || !_integer.match(raw) || Std.parseFloat(raw) > 2147483647)
			throw '无效的整数 $name=$raw';
		return Std.parseInt(raw);
	}

	private static function flag(node:Xml, name:String):Bool {
		return switch node.get(name) {
			case null, "false": false;
			case "true": true;
			default: throw '无效的布尔值 $name';
		};
	}

	public static function parse(xml:Xml):TimelineData {
		var data:TimelineData = read(xml);
		validate(data);
		return data;
	}

	// 直接创建播放器时由构造函数统一校验，避免重复扫描轨道。
	@:allow(hx.timeline.TimelineAnimate)
	private static function read(xml:Xml):TimelineData {
		if (xml.nodeName != "timeline" || xml.get("version") != "1") throw "需要版本为 1 的 timeline 节点";
		var data:TimelineData = {
			id: xml.get("id"), endFrame: integer(xml, "endFrame"), fps: integer(xml, "fps", 30),
			auto: flag(xml, "auto"), playTimes: integer(xml, "playTimes", 1),
			direction: xml.get("direction") ?? "forward", yoyo: flag(xml, "yoyo"), tracks: []
		};
		for (node in xml.elements()) {
			if (node.nodeName != "track") throw '未知轨道节点 ${node.nodeName}';
			var track:TimelineTrack = {target: node.get("target"), property: node.get("property"), keys: []};
			for (key in node.elements()) {
				if (key.nodeName != "key") throw '未知关键帧节点 ${key.nodeName}';
				var raw:String = key.get("value");
				var frame:Int = integer(key, "frame");
				if (raw == null || !_number.match(raw)) throw '${track.target}.${track.property} 第 $frame 帧数值无效';
				track.keys.push({frame: frame, value: Std.parseFloat(raw), tween: key.get("tween"), ease: key.get("ease")});
			}
			data.tracks.push(track);
		}
		return data;
	}

	public static function validate(data:TimelineData):Void {
		if (data.id == null || !_identifier.match(data.id)) throw "时间轴 id 无效";
		if (data.endFrame <= 0 || (data.fps != null && (data.fps < 1 || data.fps > 120))
			|| (data.playTimes != null && data.playTimes < 0)) throw "时间轴长度、帧率或播放次数无效";
		if (data.direction != null && data.direction != "forward" && data.direction != "reverse") throw "播放方向无效";
		if (data.tracks.length == 0) throw "时间轴缺少轨道";
		var seen:Map<String, Bool> = [];
		for (track in data.tracks) {
			var name:String = track.target + "." + track.property;
			if (track.target == null || track.target == "" || seen.exists(name) || track.keys.length == 0)
				throw '轨道缺少目标、重复或没有关键帧 $name';
			seen.set(name, true);
			switch track.property {
				case "x", "y", "width", "height", "alpha", "scaleX", "scaleY", "rotation",
					"left", "right", "top", "bottom", "centerX", "centerY":
				default: throw '不支持的属性 $name';
			}
			var previous:Int = -1;
			for (key in track.keys) {
				if (key.frame <= previous || key.frame > data.endFrame || !Math.isFinite(key.value)
					|| (key.tween != null && key.tween != "linear" && key.tween != "hold"))
					throw '$name 第 ${key.frame} 帧顺序、数值或补间方式无效';
				TimelineEasing.resolve(key.ease);
				previous = key.frame;
			}
		}
	}
}
