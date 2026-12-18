package hx.geometry3d;

import hx.geom.Bounds3D;

/** 静态三角形列表。每个顶点依次存储局部坐标 x、y、z 和亮度。 */
class Geometry3D {
	private var _data:Array<Float>;
	private var _normals:Array<Float>;
	private var _radial:Bool = false;

	/** 首次光照上传时生成缺失法线。球体使用径向法线，普通三角形使用面法线。 */
	public function normals():Array<Float> {
		if (_normals != null) return _normals;
		_normals = [];
		for (triangle in 0...Std.int(vertexCount / 3)) {
			var a:Int = triangle * 12;
			var ax:Float = _data[a + 4] - _data[a], ay:Float = _data[a + 5] - _data[a + 1], az:Float = _data[a + 6] - _data[a + 2];
			var bx:Float = _data[a + 8] - _data[a], by:Float = _data[a + 9] - _data[a + 1], bz:Float = _data[a + 10] - _data[a + 2];
			for (c in 0...3) {
				var i:Int = a + 4 * c;
				var x:Float = _radial ? _data[i] : ay * bz - az * by;
				var y:Float = _radial ? _data[i + 1] : az * bx - ax * bz;
				var z:Float = _radial ? _data[i + 2] : ax * by - ay * bx;
				var length:Float = Math.sqrt(x * x + y * y + z * z);
				if (length < 1e-15) { z = 1; length = 1; }
				_normals.push(x / length);
				_normals.push(y / length);
				_normals.push(z / length);
			}
		}
		return _normals;
	}
	public var uvs(default, null):Array<Float>;
	/** 每顶点四个关节索引和四个权重，上传和动画共享只读数据。 */
	public var influences(default, null):Array<Float>;
	public var vertexCount(default, null):Int;
	public var bounds(default, null):Bounds3D;

	public function new(vertices:Array<Float>, uvs:Array<Float> = null, influences:Array<Float> = null, normals:Array<Float> = null) {
		if (vertices == null || vertices.length == 0 || vertices.length % 12 != 0)
			throw "几何数据必须由完整三角形组成";
		var minX:Float = vertices[0], maxX:Float = minX;
		var minY:Float = vertices[1], maxY:Float = minY;
		var minZ:Float = vertices[2], maxZ:Float = minZ;
		var i:Int = 0;
		while (i < vertices.length) {
			var x:Float = vertices[i++], y:Float = vertices[i++], z:Float = vertices[i++];
			var light:Float = vertices[i++];
			if (!Math.isFinite(x) || !Math.isFinite(y) || !Math.isFinite(z) || !Math.isFinite(light))
				throw "三维顶点必须使用有限数值";
			if (x < minX) minX = x;
			if (x > maxX) maxX = x;
			if (y < minY) minY = y;
			if (y > maxY) maxY = y;
			if (z < minZ) minZ = z;
			if (z > maxZ) maxZ = z;
		}
		bounds = new Bounds3D(minX, minY, minZ, maxX, maxY, maxZ);
		_data = vertices.copy();
		vertexCount = Std.int(vertices.length / 4);
		if (uvs != null && uvs.length != vertexCount * 2) throw "三维纹理坐标数量不匹配";
		if (influences != null && influences.length > 0 && influences.length != vertexCount * 8) throw "关节权重数量不匹配";
		if (normals != null && normals.length != vertexCount * 3) throw "三维法线数量不匹配";
		_normals = normals;
		this.uvs = uvs;
		this.influences = influences != null && influences.length > 0 ? influences : null;
	}

	/** 仅供上传时按索引读取，避免将可变数据暴露给调用者。 */
	public inline function getValue(index:Int):Float {
		return _data[index];
	}

	@:noCompletion public inline function getVertexData():Array<Float> {
		return _data;
	}

	/** 创建以原点为中心的长方体，六面使用不同亮度。 */
	public static function box(width:Float = 1, height:Float = 1, depth:Float = 1):Geometry3D {
		if (!(width > 0 && height > 0 && depth > 0)) throw "长方体尺寸必须为正";
		var vertices:Array<Float> = [];
		function face(a:Int, b:Int, c:Int, d:Int, light:Float):Void {
			for (corner in [a, b, c, a, c, d]) {
				vertices.push(((corner & 1) - 0.5) * width);
				vertices.push((((corner >> 1) & 1) - 0.5) * height);
				vertices.push((((corner >> 2) & 1) - 0.5) * depth);
				vertices.push(light);
			}
		}
		face(4, 5, 7, 6, 0.9);
		face(1, 0, 2, 3, 0.65);
		face(0, 4, 6, 2, 0.76);
		face(5, 1, 3, 7, 0.55);
		face(6, 7, 3, 2, 1);
		face(0, 1, 5, 4, 0.42);
		return new Geometry3D(vertices);
	}

	/** 位于 XY 平面，正面朝向正 Z。 */
	public static function plane(width:Float = 1, height:Float = 1):Geometry3D {
		if (!(width > 0 && height > 0)) throw "平面尺寸必须为正";
		var x:Float = width * 0.5, y:Float = height * 0.5;
		return new Geometry3D([
			-x, -y, 0., 1., x, -y, 0., 1., x, y, 0., 1.,
			-x, -y, 0., 1., x, y, 0., 1., -x, y, 0., 1.
		], [0., 1., 1., 1., 1., 0., 0., 1., 1., 0., 0., 0.]);
	}

	/** 经纬球体。只计算一份经线，首尾复用相同坐标，极点处跳过退化三角形。 */
	public static function sphere(radius:Float = 0.5, segments:Int = 24, rings:Int = 16):Geometry3D {
		if (!(radius > 0 && Math.isFinite(radius)) || segments < 3 || rings < 2) throw "球体半径或细分数无效";
		var vertices:Array<Float> = [];
		var grid:Array<Float> = [];
		for (row in 0...(rings + 1)) {
			var latitude:Float = Math.PI * (row / rings - 0.5);
			var y:Float = Math.sin(latitude);
			var r:Float = row == 0 || row == rings ? 0 : Math.cos(latitude);
			for (col in 0...segments) {
				var angle:Float = 2 * Math.PI * col / segments;
				var x:Float = r * Math.cos(angle), z:Float = r * Math.sin(angle);
				grid.push(x * radius);
				grid.push(y * radius);
				grid.push(z * radius);
				grid.push(0.32 + 0.68 * Math.max(0, -0.36 * x + 0.8 * y + 0.48 * z));
			}
		}
		function emit(index:Int):Void {
			for (channel in 0...4) vertices.push(grid[index * 4 + channel]);
		}
		for (row in 0...rings) {
			for (col in 0...segments) {
				var a:Int = row * segments + col;
				var d:Int = row * segments + (col + 1) % segments;
				if (row != rings - 1) {
					emit(a);
					emit(a + segments);
					emit(d + segments);
				}
				if (row != 0) {
					emit(a);
					emit(d + segments);
					emit(d);
				}
			}
		}
		var result:Geometry3D = new Geometry3D(vertices);
		result._radial = true;
		return result;
	}
}
