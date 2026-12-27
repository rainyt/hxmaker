package;

/** 只保存请求参数，便于独立复现实验室负载。 */
class LakeSettings {
	public var billboard:Bool = true;
	public var decal:Bool = true;
	public var wind:Int = 32;
	public var water:Bool = true;
	public var waves:Int = 60;
	public var ripple:Bool = true;
	public var reflection:Bool = true;
	public var interval:Int = 1;

	public function new() {}

	private static function flag(key:String):Bool return SafeWeb.query(key) != "off";

	private static function amount(key:String, fallback:Int, max:Int):Int {
		var raw:String = SafeWeb.query(key);
		if (raw == "off") return 0;
		var n:Null<Int> = Std.parseInt(raw ?? "");
		return n == null ? fallback : n < 0 ? 0 : n > max ? max : n;
	}

	public function readQuery():Void {
		billboard = flag("billboard");
		decal = flag("decal");
		water = flag("water");
		ripple = flag("ripple");
		reflection = flag("reflection");
		wind = amount("wind", 32, 50);
		waves = amount("waves", 60, 160);
		var n:Int = amount("reflectionInterval", 1, 4);
		interval = n == 2 || n == 4 ? n : 1;
	}

	public static function bind(onChange:Void->Void):Void {
		for (id in ["billboard","decal","water","ripple","reflection","reflectionInterval"])
			Panel.el(id).onchange = function(_) onChange();
		for (id in ["wind","waves"]) Panel.el(id).oninput = function(_) onChange();
	}

	public static function show(s:LakeSettings):Void {
		Panel.el("lakeSettings").hidden = s == null;
		if (s == null) return;
		Panel.input("billboard").checked = s.billboard;
		Panel.input("decal").checked = s.decal;
		Panel.input("water").checked = s.water;
		Panel.input("ripple").checked = s.ripple;
		Panel.input("reflection").checked = s.reflection;
		Panel.input("wind").value = Std.string(s.wind);
		Panel.input("waves").value = Std.string(s.waves);
		Panel.select("reflectionInterval").value = Std.string(s.interval);
		Panel.input("wind").disabled = !s.billboard;
		Panel.input("decal").disabled = Panel.input("ripple").disabled = Panel.input("reflection").disabled = Panel.input("waves").disabled = !s.water;
		Panel.select("reflectionInterval").disabled = !s.water || !s.reflection;
		Panel.text("windValue", s.wind + "%");
		Panel.text("wavesValue", Std.string(s.waves));
	}

	public static function read():LakeSettings {
		var s:LakeSettings = new LakeSettings();
		s.billboard = Panel.input("billboard").checked;
		s.decal = Panel.input("decal").checked;
		s.water = Panel.input("water").checked;
		s.ripple = Panel.input("ripple").checked;
		s.reflection = Panel.input("reflection").checked;
		s.wind = Std.parseInt(Panel.input("wind").value);
		s.waves = Std.parseInt(Panel.input("waves").value);
		s.interval = Std.parseInt(Panel.select("reflectionInterval").value);
		show(s);
		return s;
	}

	public function label():String {
		var text:String = "湖心灯塔";
		if (billboard) text += wind > 0 ? " · 风动" : " · 植被";
		if (water) {
			if (decal) text += " · 贴花";
			text += waves > 0 ? " · 波浪" : " · 静水";
			if (ripple) text += " · 涟漪";
			if (reflection) text += " · 反射 × 1/" + interval;
		}
		return text;
	}
}
