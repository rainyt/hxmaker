package;

import hx.display3d.Camera3D;
import hx.geom.Rectangle;
import hx.geom.Vector3D;
import hx.material3d.RenderTexture3D;
import hx.render3d.CameraView3D;
import hx.render3d.PostProcess3D;

/** 直绘和实验室共用的镜头参数。只保存可导出的请求值，不持有场景或设备资源。 */
class SampleViews {
	public var mode:String = "off";
	public var width:Int = 320;
	public var interval:Int = 1;
	public var scale:Int = 100;
	public var fxaa:Bool = false;
	public var exposure:Int = 100;
	public var contrast:Int = 100;
	public var saturation:Int = 100;
	public var focus:Float = 7.5;
	public var range:Float = 2;
	public var blur:Int = 0;

	public function new() {}

	private static function number(name:String, fallback:Float, min:Float, max:Float):Float {
		var value:Float = Std.parseFloat(SafeWeb.query(name) ?? "");
		return !Math.isFinite(value) ? fallback : Math.max(min, Math.min(max, value));
	}

	public function readQuery():Void {
		var views:String = SafeWeb.query("views");
		if (["off", "texture", "inset", "both"].indexOf(views) >= 0) mode = views;
		var size:Int = Std.int(number("viewSize", width, 160, 640));
		if (size == 160 || size == 320 || size == 640) width = size;
		var every:Int = Std.int(number("viewInterval", interval, 0, 4));
		if (every == 0 || every == 1 || every == 2 || every == 4) interval = every;
		var aa:String = SafeWeb.query("fxaa");
		if (aa == "on" || aa == "off") fxaa = aa == "on";
		scale = Math.round(number("renderScale", scale, 25, 200));
		exposure = Math.round(number("exposure", exposure, 0, 200));
		contrast = Math.round(number("contrast", contrast, 0, 200));
		saturation = Math.round(number("saturation", saturation, 0, 200));
		focus = Math.round(number("focus", focus, 0.1, 20) * 10) / 10;
		range = Math.round(number("focusRange", range, 0.1, 10) * 10) / 10;
		blur = Math.round(number("blur", blur, 0, 12));
	}

	public function process(post:PostProcess3D):PostProcess3D {
		post.scale = scale / 100;
		post.fxaa = fxaa;
		post.exposure = exposure / 100;
		post.contrast = contrast / 100;
		post.saturation = saturation / 100;
		post.focusDistance = focus;
		post.focusRange = range;
		post.blurRadius = blur;
		return post.active() ? post : null;
	}

	public function inset(y:Float, rect:Rectangle):CameraView3D {
		var camera:Camera3D = new Camera3D();
		camera.orthographicHeight = 5.8;
		camera.setPosition(3, y + 8, 4);
		camera.lookAt(new Vector3D(0, y, 0));
		var view:CameraView3D = new CameraView3D(camera, new RenderTexture3D(width, Std.int(width * 9 / 16)), rect);
		view.interval = interval;
		return view;
	}
}
