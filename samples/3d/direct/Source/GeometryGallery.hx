package;

import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.render3d.PickResult3D;

/** 展示几何拾取、父子变换、材质复用和网格级透明排序。 */
class GeometryGallery extends Node3D {
	private var _box:Mesh3D;
	private var _near:Mesh3D;
	private var _far:Mesh3D;
	private var _nearFirst:Bool = true;
	private var _row:Node3D = new Node3D();
	private var _elapsed:Float = 0;
	private var _selected:Mesh3D;
	private var _original:Material3D;
	private var _highlight:Material3D = new Material3D(0xffe878);

	public function new() {
		super();
		var sphere:Mesh3D = new Mesh3D(Geometry3D.sphere(0.82, 40, 24), 0x44e6d4);
		sphere.setPosition(-2.12, 0.2, 0);
		addChild(sphere);

		_box = new Mesh3D(Geometry3D.box(1.15, 1.48, 1.15), 0xff9957);
		_box.setPosition(0, 0.2, 0);
		_box.rotationX = 20;
		_box.rotationY = -32;
		addChild(_box);

		// 近处的紫色平面先加入，透明队列应当优先绘制远处的蓝色平面。
		var sheet:Geometry3D = Geometry3D.plane(1.32, 1.32);
		_near = new Mesh3D(sheet, 0xe58aff);
		_near.material.alpha = 0.62;
		_near.setPosition(2.2, 0.32, 0.35);
		_near.rotationZ = -12;
		_far = new Mesh3D(sheet, 0x50afff);
		_far.material.alpha = 0.75;
		_far.setPosition(1.97, 0.02, -0.3);
		_far.rotationZ = 12;
		addChild(_near);
		addChild(_far);

		// 同一排方块共用几何和材质，通过父节点移动，视锥外的方块应被剔除。
		var tile:Geometry3D = Geometry3D.box(0.22, 0.15, 0.16);
		var shared:Material3D = new Material3D(0x6385ae);
		_row.y = -1.35;
		_row.rotationX = 18;
		for (i in 0...35) {
			var item:Mesh3D = new Mesh3D(tile, 0xffffff, shared);
			item.x = (i - 17) * 0.35;
			_row.addChild(item);
		}
		addChild(_row);
	}

	public function animate(dt:Float):Void {
		_elapsed += dt;
		_box.rotationY = (_box.rotationY + dt * 26) % 360;
		_row.x = 1.8 * Math.sin(_elapsed);
	}

	public function swapSheets():String {
		var first:Mesh3D = _nearFirst ? _near : _far;
		removeChild(first);
		addChild(first);
		_nearFirst = !_nearFirst;
		return _nearFirst ? "紫色平面先加入，重叠颜色应保持不变。" : "蓝色平面先加入，重叠颜色应保持不变。";
	}

	public function select(hit:PickResult3D):String {
		if (_selected != null) _selected.material = _original;
		_selected = null;
		_original = null;
		if (hit == null) return "未命中。点击几何体可查看命中位置。";
		_selected = hit.mesh;
		_original = _selected.material;
		_highlight.alpha = _original.alpha;
		_selected.material = _highlight;
		var p:Vector3D = hit.point;
		return '三角形 ${hit.triangle}    世界坐标 (${round(p.x)}, ${round(p.y)}, ${round(p.z)})    距近裁剪面 ${round(hit.distance)}';
	}

	private static inline function round(value:Float):Float {
		return Math.round(value * 100) / 100;
	}
}
