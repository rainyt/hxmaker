package hx.render3d;

import hx.display3d.Camera3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.material3d.RenderTexture3D;
import hx.geom.Rectangle;

/** 一路独立的副视图。viewport 使用主画面左上角起算的归一化坐标，留空时只写入纹理。 */
class CameraView3D {
	@:allow(hx.display3d.Scene3D)
	@:allow(hx.material3d.RenderTexture3D)
	private var _scene:Scene3D;
	public var camera(default, null):Camera3D;
	public var target(default, null):RenderTexture3D;
	/** 可选的场景子树，留空时绘制整个场景。 */
	public var root:Node3D;
	public var viewport:Rectangle;
	public var enabled(default, set):Bool = true;
	public var sky:Bool = true;
	public var clearColor:Int = 0x132135;
	/** 每隔多少绘制帧刷新一次，0 为仅在首次或显式请求时更新。 */
	public var interval:Int = 1;

	public function new(camera:Camera3D, target:RenderTexture3D, viewport:Rectangle = null) {
		if (camera == null || target == null || target.disposed) throw "副视图需要相机和有效的渲染纹理";
		this.camera = camera;
		this.target = target;
		this.viewport = viewport;
	}

	private function set_enabled(value:Bool):Bool {
		if (enabled != value && _scene != null) _scene.changeViews(value ? 1 : -1);
		return enabled = value;
	}

	public inline function requestRender():Void target.invalidate();
}
