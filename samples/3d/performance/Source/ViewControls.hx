package;

/** 仅在修改控件时读取请求，采样帧不访问 DOM。 */
class ViewControls {
	private static var _sliders:Array<String> = ["renderScale", "exposure", "contrast", "saturation", "focus", "focusRange", "blur"];

	public static function bind(change:Void->Void, refresh:Void->Void):Void {
		for (id in ["views", "viewSize", "viewInterval", "fxaa"]) Panel.el(id).onchange = function(_) change();
		for (id in _sliders) Panel.el(id).oninput = function(_) change();
		Panel.el("refreshViews").onclick = function(_) refresh();
	}

	public static function show(s:SampleViews):Void {
		Panel.el("postSettings").hidden = s == null;
		if (s == null) return;
		Panel.select("views").value = s.mode;
		Panel.select("viewSize").value = Std.string(s.width);
		Panel.select("viewInterval").value = Std.string(s.interval);
		Panel.input("fxaa").checked = s.fxaa;
		Panel.input("renderScale").value = Std.string(s.scale);
		Panel.input("exposure").value = Std.string(s.exposure);
		Panel.input("contrast").value = Std.string(s.contrast);
		Panel.input("saturation").value = Std.string(s.saturation);
		Panel.input("focus").value = Std.string(s.focus);
		Panel.input("focusRange").value = Std.string(s.range);
		Panel.input("blur").value = Std.string(s.blur);
		labels();
	}

	private static function labels():Void {
		for (id in _sliders) {
			var unit:String = id == "blur" ? " px" : id == "focus" || id == "focusRange" ? "" : "%";
			Panel.text(id + "Value", Panel.input(id).value + unit);
		}
		var off:Bool = Panel.select("views").value == "off";
		Panel.select("viewSize").disabled = Panel.select("viewInterval").disabled = Panel.input("refreshViews").disabled = off;
	}

	public static function read():SampleViews {
		var s:SampleViews = new SampleViews();
		s.mode = Panel.select("views").value;
		s.width = Std.parseInt(Panel.select("viewSize").value);
		s.interval = Std.parseInt(Panel.select("viewInterval").value);
		s.fxaa = Panel.input("fxaa").checked;
		s.scale = Std.parseInt(Panel.input("renderScale").value);
		s.exposure = Std.parseInt(Panel.input("exposure").value);
		s.contrast = Std.parseInt(Panel.input("contrast").value);
		s.saturation = Std.parseInt(Panel.input("saturation").value);
		s.focus = Std.parseFloat(Panel.input("focus").value);
		s.range = Std.parseFloat(Panel.input("focusRange").value);
		s.blur = Std.parseInt(Panel.input("blur").value);
		labels();
		return s;
	}
}
