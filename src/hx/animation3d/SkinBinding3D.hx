package hx.animation3d;

import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;

/** 网格与骨架的绑定。仅在拾取或 CPU 回退时计算完整变形顶点。 */
class SkinBinding3D {
	public var skin(default, null):Skin3D;
	private var _geometry:Geometry3D;
	private var _active:Array<Int> = [];
	private var _vertices:Array<Float>;
	private var _version:Int = -1;
	private var _combined:Matrix3D = new Matrix3D();
	private var _temp:Bounds3D = new Bounds3D();

	public function new(skin:Skin3D, geometry:Geometry3D) {
		this.skin = skin;
		_geometry = geometry;
		var used:Array<Bool> = [for (_ in skin.matrices) false];
		var weights:Array<Float> = geometry.influences;
		for (i in 0...geometry.vertexCount) {
			for (j in 0...4) {
				if (weights[i * 8 + 4 + j] == 0) continue;
				var index:Int = Std.int(weights[i * 8 + j]);
				if (!used[index]) {
					_active.push(index);
					used[index] = true;
				}
			}
		}
	}

	/** 非负归一化权重的线性组合落在所有影响关节变换后的并集包围盒内。 */
	public function updateBounds(world:Matrix3D, result:Bounds3D):Void {
		for (i in 0..._active.length) {
			_combined.copyRawDataFrom(skin.matrices[_active[i]].rawData);
			_combined.append(world);
			if (i == 0) result.transformFrom(_geometry.bounds, _combined);
			else {
				_temp.transformFrom(_geometry.bounds, _combined);
				result.include(_temp);
			}
		}
	}

	private var _normals:SkinNormals3D;

	public function normals():Array<Float> {
		if (_normals == null) _normals = new SkinNormals3D();
		return _normals.update(_geometry, skin);
	}

	public function vertices():Array<Float> {
		if (_version == skin.version) return _vertices;
		var src:Array<Float> = _geometry.getVertexData();
		if (_vertices == null) _vertices = src.copy();
		var weights:Array<Float> = _geometry.influences;
		for (i in 0..._geometry.vertexCount) {
			var p:Int = i * 4;
			var x:Float = src[p], y:Float = src[p + 1], z:Float = src[p + 2];
			var tx:Float = 0, ty:Float = 0, tz:Float = 0;
			for (j in 0...4) {
				var k:Int = i * 8 + j;
				var w:Float = weights[k + 4];
				if (w == 0) continue;
				var m:Array<Float> = skin.matrices[Std.int(weights[k])].rawData;
				tx += (m[0] * x + m[4] * y + m[8] * z + m[12]) * w;
				ty += (m[1] * x + m[5] * y + m[9] * z + m[13]) * w;
				tz += (m[2] * x + m[6] * y + m[10] * z + m[14]) * w;
			}
			_vertices[p] = tx;
			_vertices[p + 1] = ty;
			_vertices[p + 2] = tz;
		}
		_version = skin.version;
		return _vertices;
	}
}
