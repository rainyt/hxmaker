package hx.display3d;

import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 共用底边居中的单位面片。实例只保存锚点、尺寸和乘色，朝向和风偏移按当前相机在顶点阶段求值。 */
class BillboardBatch3D extends InstancedMesh3D {
	private static var _quad:Geometry3D;
	private var _placement:Matrix3D = new Matrix3D();
	/** 保持竖直时只朝向相机的水平轴，适用于草木。关闭时跟随相机俯仰和滚转。 */
	public var upright:Bool;
	public var windResponse:Float = 0;

	private static function quad():Geometry3D {
		if (_quad == null) _quad = new Geometry3D([
			-0.5, 0., 0., 1., 0.5, 0., 0., 1., 0.5, 1., 0., 1., -0.5, 1., 0., 1.
		], [0., 1., 1., 1., 1., 0., 0., 0.], null, null, [0, 1, 2, 0, 2, 3]);
		return _quad;
	}

	public function new(material:Material3D, capacity:Int, upright:Bool = true) {
		super(quad(), material, capacity);
		this.upright = upright;
		billboard = this;
		instances.trackScale(true);
		castShadow = pickable = false;
	}

	private function place(x:Float, y:Float, z:Float, width:Float, height:Float):Matrix3D {
		if (!(width > 0 && height > 0)) throw "面片尺寸必须为正";
		var m:Array<Float> = _placement.rawData;
		m[0] = width;
		m[5] = height;
		m[10] = Math.max(width, height);
		m[12] = x;
		m[13] = y;
		m[14] = z;
		return _placement;
	}

	public inline function add(x:Float, y:Float, z:Float, width:Float, height:Float, color:Int = 0xffffff):Int {
		return addInstance(place(x, y, z, width, height), color);
	}

	public inline function moveAt(index:Int, x:Float, y:Float, z:Float, width:Float, height:Float):Void {
		setTransformAt(index, place(x, y, z, width, height));
	}
}
