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
	private var _tangents:Array<Float>;
	private var _tangentVersion:Int = -1;

	public function normals():Array<Float> {
		if (_normals == null) _normals = new SkinNormals3D();
		return _normals.update(_geometry, skin);
	}


	/** CPU 蒙皮切线：方向随混合矩阵线性变换，w 手性乘混合矩阵行列式符号；由着色器正交化。 */
	public function tangents():Array<Float> {
		var source:Array<Float> = _geometry.ensureTangents();
		if (source == null) return null;
		if (_tangentVersion == skin.version && _tangents != null) return _tangents;
		if (_tangents == null || _tangents.length != source.length) _tangents = source.copy();
		var weights:Array<Float> = _geometry.influences;
		for (i in 0..._geometry.vertexCount) {
			var a:Float = 0, b:Float = 0, c:Float = 0;
			var d:Float = 0, e:Float = 0, f:Float = 0;
			var g:Float = 0, h:Float = 0, k:Float = 0;
			for (j in 0...4) {
				var index:Int = i * 8 + j;
				var w:Float = weights[index + 4];
				if (w == 0) continue;
				var m:Array<Float> = skin.matrices[Std.int(weights[index])].rawData;
				a += w * m[0]; b += w * m[1]; c += w * m[2];
				d += w * m[4]; e += w * m[5]; f += w * m[6];
				g += w * m[8]; h += w * m[9]; k += w * m[10];
			}
			var p:Int = i * 4;
			var x:Float = source[p], y:Float = source[p + 1], z:Float = source[p + 2];
			_tangents[p] = a * x + d * y + g * z;
			_tangents[p + 1] = b * x + e * y + h * z;
			_tangents[p + 2] = c * x + f * y + k * z;
			var handedness:Float = (a * (e * k - f * h) - d * (b * k - c * h) + g * (b * f - c * e)) < 0 ? -1 : 1;
			_tangents[p + 3] = source[p + 3] * handedness;
		}
		_tangentVersion = skin.version;
		return _tangents;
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
