package hx.display.graphics;

import hx.display.Graphics;
import hx.geom.Rectangle;

private typedef VectorLayer = {
	var path:GraphicsPath;
	var rebuild:Null<Rectangle->GraphicsPath>;
	var fill:String;
	var stroke:String;
	var width:Float;
	var alpha:Float;
}

/** XML 的绘制指令共享一个显示对象。缩放复用网格，换色复用路径。 */
class XmlGraphics extends Graphics {
	private var _viewport:Rectangle;
	private var _relative:Bool = false;
	private var _layers:Array<VectorLayer> = [];
	private var _color:Int = 0xffffff;
	public var color(get, set):Int;

	private function get_color():Int return _color;
	private function set_color(value:Int):Int {
		if (_color != value) {
			_color = value;
			paint();
		}
		return value;
	}

	override function __getRect():Rectangle {
		return _viewport == null ? super.__getRect() : _viewport;
	}

	override function set_width(value:Float):Float {
		if (_relative) return updateSize(value, _viewport.height).width;
		if (_viewport == null) return super.set_width(value);
		scaleX = value / _viewport.width;
		return value;
	}

	override function set_height(value:Float):Float {
		if (_relative) return updateSize(_viewport.width, value).height;
		if (_viewport == null) return super.set_height(value);
		scaleY = value / _viewport.height;
		return value;
	}

	private function updateSize(w:Float, h:Float):Rectangle {
		if (!Math.isFinite(w) || !Math.isFinite(h)) return _viewport;
		w = Math.max(0, w);
		h = Math.max(0, h);
		if (_viewport.width == w && _viewport.height == h) return _viewport;
		_viewport.width = w;
		_viewport.height = h;
		if (w > 0 && h > 0) {
			for (layer in _layers) if (layer.rebuild != null) layer.path = layer.rebuild(_viewport);
		}
		paint();
		return _viewport;
	}

	/** 只在加载时解析坐标，布局时直接计算偏移。 */
	private static function coordinate(token:String, origin:Float):Rectangle->Float {
		var axis:String = token.charAt(0);
		if (axis != "w" && axis != "h") {
			var value:Float = GraphicsPathParser.number(token) - origin;
			return rect -> value;
		}
		var suffix:String = token.substr(1);
		if (suffix != "" && !~/^[+-]/.match(suffix)) throw "无效相对坐标：" + token;
		var offset:Float = suffix == "" ? 0 : GraphicsPathParser.number(suffix);
		return rect -> (axis == "w" ? rect.width : rect.height) + offset;
	}

	private static function relativePoints(shape:Xml, ox:Float, oy:Float):Rectangle->GraphicsPath {
		var closed:Bool = shape.nodeName == "Polygon";
		var tokens:Array<String> = ~/[\s,]+/g.split(StringTools.trim(shape.get("points")));
		if (tokens.length % 2 != 0 || tokens.length < (closed ? 6 : 4)) throw "顶点对数量不正确";
		var coords:Array<Rectangle->Float> = [for (i in 0...tokens.length) coordinate(tokens[i], i % 2 == 0 ? ox : oy)];
		return function(rect:Rectangle):GraphicsPath {
			var path:GraphicsPath = new GraphicsPath();
			path.moveTo(coords[0](rect), coords[1](rect));
			var i:Int = 2;
			while (i < coords.length) {
				path.lineTo(coords[i](rect), coords[i + 1](rect));
				i += 2;
			}
			if (closed) path.closePath();
			return path;
		};
	}

	private static function num(node:Xml, key:String, fallback:Float = 0):Float {
		return node.exists(key) ? GraphicsPathParser.number(node.get(key)) : fallback;
	}

	private static function rgb(value:String):Int {
		if (value == null || !~/^(0[xX]|#)[a-fA-F0-9]{6}$/.match(value)) throw "无效矢量颜色：" + value;
		return Std.parseInt("0x" + value.substr(-6));
	}

	private function resolve(value:String):Int return value == "currentColor" ? _color : rgb(value);

	private function paint():Void {
		clear();
		if (_relative && (_viewport.width == 0 || _viewport.height == 0)) return;
		for (layer in _layers) {
			if (layer.fill != "none") fillPath(layer.path, resolve(layer.fill), layer.alpha);
			if (layer.stroke != "none" && layer.width > 0)
				strokePath(layer.path, resolve(layer.stroke), layer.width, layer.alpha);
		}
	}

	public function configure(node:Xml):Void {
		// 引用模板时只覆盖实例颜色，不清空模板中的指令。
		if (StringTools.startsWith(node.nodeName, "xml:")) {
			if (node.exists("color")) color = rgb(node.get("color"));
			return;
		}
		var ox:Float = 0, oy:Float = 0;
		_viewport = null;
		_relative = false;
		if (node.exists("viewBox")) {
			var box:Array<Float> = GraphicsPathParser.numbers(node.get("viewBox"));
			if (box.length != 4 || box[2] <= 0 || box[3] <= 0) throw "viewBox 需要最小坐标和正宽高";
			ox = box[0]; oy = box[1];
			_viewport = new Rectangle(0, 0, box[2], box[3]);
		} else if (node.exists("width") && node.exists("height") && node.get("width").indexOf("%") < 0 && node.get("height").indexOf("%") < 0) {
			var w:Float = num(node, "width"), h:Float = num(node, "height");
			if (w > 0 && h > 0) _viewport = new Rectangle(0, 0, w, h);
		}
		_color = node.exists("color") ? rgb(node.get("color")) : 0xffffff;
		_layers = [];
		if (node.exists("d")) addLayer(node, node, GraphicsPathParser.parse(node.get("d"), ox, oy));
		for (shape in node.elements()) {
			if ((shape.nodeName == "Polygon" || shape.nodeName == "Polyline") && shape.exists("points") && ~/[wh]/.match(shape.get("points"))) {
				// 通用属性和父布局会依次写入宽高，尺寸齐全后再生成相对路径。
				if (_viewport == null) _viewport = new Rectangle();
				_relative = true;
				var rebuild:Rectangle->GraphicsPath = relativePoints(shape, ox, oy);
				var path:GraphicsPath = _viewport.width > 0 && _viewport.height > 0 ? rebuild(_viewport) : null;
				addLayer(node, shape, path, rebuild);
			} else addLayer(node, shape, geometry(shape, ox, oy));
		}
		paint();
	}

	private function addLayer(root:Xml, shape:Xml, path:GraphicsPath, ?rebuild:Rectangle->GraphicsPath):Void {
		// 根节点的 fill 保留给锚点布局。
		var fill:String = shape.exists("fill") && shape != root ? shape.get("fill")
			: root.exists("fillColor") ? root.get("fillColor") : "none";
		var stroke:String = shape.exists("stroke") ? shape.get("stroke") : shape != root && shape.exists("color")
			? shape.get("color") : root.exists("stroke") ? root.get("stroke") : fill == "none" ? "currentColor" : "none";
		var line:Float = num(shape, "strokeWidth", num(shape, "thickness", num(root, "strokeWidth", 1)));
		var opacity:Float = shape == root ? 1 : num(shape, "alpha", 1);
		if (line < 0 || opacity < 0 || opacity > 1) throw "矢量线宽或透明度超出范围";
		_layers.push({path:path, rebuild:rebuild, fill:fill, stroke:stroke, width:line, alpha:opacity});
	}

	private static function geometry(s:Xml, ox:Float, oy:Float):GraphicsPath {
		var p:GraphicsPath = new GraphicsPath();
		switch s.nodeName {
			case "Path": return GraphicsPathParser.parse(s.get("d"), ox, oy);
			case "Line":
				p.moveTo(num(s,"x1")-ox, num(s,"y1")-oy).lineTo(num(s,"x2")-ox, num(s,"y2")-oy);
			case "Polyline", "Polygon":
				var a:Array<Float> = GraphicsPathParser.numbers(s.get("points"));
				if (a.length % 2 != 0 || a.length < (s.nodeName == "Polygon" ? 6 : 4)) throw "顶点对数量不正确";
				p.moveTo(a[0]-ox, a[1]-oy);
				for (i in 1...(a.length >> 1)) p.lineTo(a[i*2]-ox, a[i*2+1]-oy);
				if (s.nodeName == "Polygon") p.closePath();
			case "Rect", "RoundRect":
				var x:Float = num(s,"x")-ox, y:Float = num(s,"y")-oy;
				var w:Float = num(s,"width"), h:Float = num(s,"height");
				var r:Float = Math.min(num(s,"radius",num(s,"rx")), Math.min(w,h)/2);
				if (w <= 0 || h <= 0 || r < 0) throw "矩形尺寸或圆角无效";
				if (r == 0) return p.moveTo(x,y).lineTo(x+w,y).lineTo(x+w,y+h).lineTo(x,y+h).closePath();
				p.moveTo(x+r,y).lineTo(x+w-r,y).arc(x+w-r,y+r,r,-Math.PI/2,0)
					.lineTo(x+w,y+h-r).arc(x+w-r,y+h-r,r,0,Math.PI/2)
					.lineTo(x+r,y+h).arc(x+r,y+h-r,r,Math.PI/2,Math.PI)
					.lineTo(x,y+r).arc(x+r,y+r,r,Math.PI,1.5*Math.PI).closePath();
			case "Circle", "Ellipse", "Arc":
				var x:Float = num(s,"cx")-ox, y:Float = num(s,"cy")-oy;
				var a:Float = num(s,"rx",num(s,"r")), b:Float = num(s,"ry",num(s,"r"));
				if (a <= 0 || b <= 0) throw "半径必须为正数";
				if (s.nodeName == "Arc") return p.arc(x,y,a,num(s,"start")*Math.PI/180,num(s,"end",360)*Math.PI/180);
				var u:Float = a*0.5522847498, v:Float = b*0.5522847498;
				p.moveTo(x+a,y).bezierCurveTo(x+a,y+v,x+u,y+b,x,y+b)
					.bezierCurveTo(x-u,y+b,x-a,y+v,x-a,y)
					.bezierCurveTo(x-a,y-v,x-u,y-b,x,y-b)
					.bezierCurveTo(x+u,y-b,x+a,y-v,x+a,y).closePath();
			default: throw "未知 Graphics 绘制指令：" + s.nodeName;
		}
		return p;
	}
}
