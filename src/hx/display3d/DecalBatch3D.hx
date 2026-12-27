package hx.display3d;

import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 沿命中表面法线放置平面贴花。同材质的贴花使用一个实例组，共用深度测试。 */
class DecalBatch3D extends InstancedMesh3D {
	private static var _quad:Geometry3D;
	private var _placement:Matrix3D = new Matrix3D();
	/** 沿表面法线的偏移量。修改后只影响新放置的实例。 */
	public var offset:Float = 0.015;

	public function new(material:Material3D, capacity:Int) {
		super(_quad ?? (_quad = Geometry3D.plane()), material, capacity);
		decal = true;
		castShadow = pickable = false;
	}

	/** 坐标和法线使用实例组局部空间。旋转角单位为度。 */
	public function add(x:Float, y:Float, z:Float, nx:Float, ny:Float, nz:Float, width:Float, height:Float,
			angle:Float = 0, color:Int = 0xffffff):Int {
		var len:Float = Math.sqrt(nx * nx + ny * ny + nz * nz);
		if (!(len > 0 && Math.isFinite(len) && width > 0 && height > 0)) throw "贴花法线或尺寸无效";
		nx /= len;
		ny /= len;
		nz /= len;
		// 选择与法线不平行的参考轴，建立右手正交基。
		var tx:Float = nz, ty:Float = 0, tz:Float = -nx;
		if (Math.abs(ny) > 0.99) {
			tx = ny;
			ty = -nx;
			tz = 0;
		}
		var inv:Float = 1 / Math.sqrt(tx * tx + ty * ty + tz * tz);
		tx *= inv;
		ty *= inv;
		tz *= inv;
		var bx:Float = ny * tz - nz * ty, by:Float = nz * tx - nx * tz, bz:Float = nx * ty - ny * tx;
		var s:Float = Math.sin(angle * Math.PI / 180), c:Float = Math.cos(angle * Math.PI / 180);
		var m:Array<Float> = _placement.rawData;
		m[0] = (tx * c + bx * s) * width;
		m[1] = (ty * c + by * s) * width;
		m[2] = (tz * c + bz * s) * width;
		m[4] = (bx * c - tx * s) * height;
		m[5] = (by * c - ty * s) * height;
		m[6] = (bz * c - tz * s) * height;
		m[8] = nx;
		m[9] = ny;
		m[10] = nz;
		m[12] = x + nx * offset;
		m[13] = y + ny * offset;
		m[14] = z + nz * offset;
		return addInstance(_placement, color);
	}
}
