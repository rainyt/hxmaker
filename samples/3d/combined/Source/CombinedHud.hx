package;

import hx.display.Box;
import hx.display.Label;
import hx.display.Quad;
import hx.display.TextFormat;
import hx.geom.Rectangle;

/** 所有可点击区域和实际绘制的按钮共用一份坐标。工具栏空隙也拦截拾取。 */
class CombinedHud extends Box {
	private var _buttons:Array<Control> = [];
	private var _status:Label;
	private var _bar:Quad;
	private var _top:Box = new Box();
	private var _bottom:Box = new Box();
	private var _height:Float;
	private var _scale:Float;

	public function new() {
		super();
		mouseEnabled = mouseChildren = false;
		addChild(_top);
		addChild(_bottom);
		fill(_top, 16, 14, 330, 47, 0x123235);
		_bar = fill(_top, 16, 58, 330, 3, 0xffcf70);
		_status = caption(_top, "正在载入高地…", 31, 25, 18, 0xfff6dd);
		button(_top, "quality", "画质 自动", 493, 14, 145);
		button(_top, "bind", "重挂", 646, 14, 94);
		button(_top, "reload", "重载", 748, 14, 94);
		button(_top, "reset", "复位", 850, 14, 94);
		fill(_bottom, 0, 0, 960, 76, 0x102d30);
		button(_bottom, "lodge", "前往山屋", 14, 14, 138);
		button(_bottom, "navigate", "行走", 164, 14, 102);
		button(_bottom, "barrier", "路障", 274, 14, 102);
		button(_bottom, "raise", "抬高", 384, 14, 102);
		button(_bottom, "lower", "降低", 494, 14, 102);
		button(_bottom, "gate", "封路", 614, 14, 102);
		button(_bottom, "clear", "清障", 724, 14, 102);
		button(_bottom, "jump", "跳跃", 838, 14, 108);
		select("navigate");
	}

	private function fill(group:Box, x:Int, y:Int, w:Int, h:Int, color:Int):Quad {
		var quad:Quad = new Quad(w, h, color);
		quad.x = x;
		quad.y = y;
		group.addChild(quad);
		return quad;
	}

	private function caption(group:Box, value:String, x:Float, y:Float, size:Int, color:Int):Label {
		var label:Label = new Label(value, new TextFormat(null, size, color));
		label.x = x;
		label.y = y;
		group.addChild(label);
		return label;
	}

	private function button(group:Box, key:String, value:String, x:Int, y:Int, width:Int):Void {
		var panel:Quad = fill(group, x, y, width, 47, 0x22494a);
		var label:Label = caption(group, value, x + (width - value.length * 20) / 2, y + 10, 20, 0xf3f6df);
		_buttons.push({key:key, panel:panel, label:label, width:width, top:group == _top});
	}

	public function fitHud(w:Float, h:Float):Void {
		_scale = w / 960;
		_height = h / _scale;
		_top.scaleX = _top.scaleY = _bottom.scaleX = _bottom.scaleY = _scale;
		_bottom.y = h - 76 * _scale;
	}

	public function hit(x:Float, y:Float):String {
		x /= _scale;
		y /= _scale;
		var top:Bool = y < 69;
		if (!top && y < _height - 76) return "world";
		if (!top) y -= _height - 76;
		for (b in _buttons) if (top == b.top && x >= b.panel.x && x < b.panel.x + b.width
			&& y >= b.panel.y && y < b.panel.y + 47) return b.key;
		return "";
	}

	public function select(tool:String):Void {
		for (b in _buttons) {
			b.panel.data = b.key == tool ? 0x00846e : b.key == "lodge" ? 0xa34c2b : 0x22494a;
		}
	}

	public function setText(key:String, value:String):Void {
		for (b in _buttons) if (b.key == key) {
			b.label.data = value;
			b.label.x = b.panel.x + (b.width - value.length * 20) / 2;
		}
	}

	private var _progress:Int = -1;
	public function update(text:String, ratio:Float):Void {
		if (_status.data != text) _status.data = text;
		var width:Int = Std.int(330 * Math.max(0.02, Math.min(1, ratio)));
		if (width != _progress) {
			_progress = width;
			_bar.maskRect = new Rectangle(0, 0, width, 3);
		}
	}
}

private typedef Control = {
	var key:String;
	var panel:Quad;
	var label:Label;
	var width:Int;
	var top:Bool;
}
