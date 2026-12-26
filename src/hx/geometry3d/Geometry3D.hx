package hx.geometry3d;

import hx.geom.Bounds3D;

/** 静态三角形列表。每个顶点依次存储局部坐标 x、y、z 和亮度。 */
class Geometry3D {
	private var _data:Array<Float>;
	private var _normals:Array<Float>;
	private var _radial:Bool = false;
	private var _indices:Array<Int>;
	/** 按三角形顺序提交的元素数。索引几何与 vertexCount 分开计数。 */
	public var elementCount(default, null):Int;
	public var indexed(get, never):Bool;
	private inline function get_indexed():Bool return _indices != null;
	public inline function indexAt(i:Int):Int return _indices == null ? i : _indices[i];

	/** 首次光照上传时生成缺失法线。球体使用径向法线，普通三角形使用面法线。 */
	public function normals():Array<Float> {
		if (_normals != null) return _normals;
		_normals = [for (_ in 0...(vertexCount * 3)) 0.0];
		if (!_radial) {
			for (triangle in 0...Std.int(elementCount / 3)) {
				var t:Int = triangle * 3;
				var a:Int = indexAt(t) * 4, b:Int = indexAt(t + 1) * 4, c:Int = indexAt(t + 2) * 4;
				var ax:Float = _data[b] - _data[a], ay:Float = _data[b + 1] - _data[a + 1], az:Float = _data[b + 2] - _data[a + 2];
				var bx:Float = _data[c] - _data[a], by:Float = _data[c + 1] - _data[a + 1], bz:Float = _data[c + 2] - _data[a + 2];
				for (corner in 0...3) {
					var i:Int = indexAt(t + corner) * 3;
					_normals[i] += ay * bz - az * by;
					_normals[i + 1] += az * bx - ax * bz;
					_normals[i + 2] += ax * by - ay * bx;
				}
			}
		}
		for (i in 0...vertexCount) {
			var j:Int = i * 3;
			var x:Float = _radial ? _data[i * 4] : _normals[j];
			var y:Float = _radial ? _data[i * 4 + 1] : _normals[j + 1];
			var z:Float = _radial ? _data[i * 4 + 2] : _normals[j + 2];
			var length:Float = Math.sqrt(x*x + y*y + z*z);
			if (length < 1e-15) { z = 1; length = 1; }
			_normals[j] = x / length;
			_normals[j+1] = y / length;
			_normals[j+2] = z / length;
		}
		return _normals;
	}

	/** 按需生成并缓存切线：以 UV 导数面积加权，Gram-Schmidt 正交化并由 bitangent 决定 w 手性。 */
	public function ensureTangents():Array<Float> {
		if (tangents != null || uvs == null) return tangents;
		var count:Int = vertexCount;
		var result:Array<Float> = [for (_ in 0...count * 4) 0.0];
		var acc:Array<Float> = [for (_ in 0...count * 3) 0.0];
		var accB:Array<Float> = [for (_ in 0...count * 3) 0.0];
		for (triangle in 0...Std.int(elementCount / 3)) {
			var t:Int = triangle * 3;
			var ia:Int = indexAt(t), ib:Int = indexAt(t + 1), ic:Int = indexAt(t + 2);
			var a:Int = ia * 4, b:Int = ib * 4, c:Int = ic * 4;
			var e1x:Float = _data[b] - _data[a], e1y:Float = _data[b + 1] - _data[a + 1], e1z:Float = _data[b + 2] - _data[a + 2];
			var e2x:Float = _data[c] - _data[a], e2y:Float = _data[c + 1] - _data[a + 1], e2z:Float = _data[c + 2] - _data[a + 2];
			var au:Int = ia * 2, bu:Int = ib * 2, cu:Int = ic * 2;
			var du1:Float = uvs[bu] - uvs[au], dv1:Float = uvs[bu + 1] - uvs[au + 1];
			var du2:Float = uvs[cu] - uvs[au], dv2:Float = uvs[cu + 1] - uvs[au + 1];
			var det:Float = du1 * dv2 - du2 * dv1;
			if (!(Math.abs(det) > 1e-12)) continue;
			var r:Float = det < 0 ? -1 : 1;
			var sx:Float = (e1x * dv2 - e2x * dv1) * r;
			var sy:Float = (e1y * dv2 - e2y * dv1) * r;
			var sz:Float = (e1z * dv2 - e2z * dv1) * r;
			var bx:Float = (e2x * du1 - e1x * du2) * r;
			var by:Float = (e2y * du1 - e1y * du2) * r;
			var bz:Float = (e2z * du1 - e1z * du2) * r;
			for (corner in 0...3) {
				var id:Int = corner == 0 ? ia : corner == 1 ? ib : ic;
				var k:Int = id * 3;
				acc[k] += sx;
				acc[k + 1] += sy;
				acc[k + 2] += sz;
				accB[k] += bx;
				accB[k + 1] += by;
				accB[k + 2] += bz;
			}
		}
		var normals:Array<Float> = normals();
		for (i in 0...count) {
			var p:Int = i * 3;
			var nx:Float = normals[p], ny:Float = normals[p + 1], nz:Float = normals[p + 2];
			var nlen:Float = Math.sqrt(nx * nx + ny * ny + nz * nz);
			if (!(nlen > 1e-12)) { nx = 0; ny = 0; nz = 1; }
			else { nx /= nlen; ny /= nlen; nz /= nlen; }
			var tx:Float = acc[p], ty:Float = acc[p + 1], tz:Float = acc[p + 2];
			var d:Float = nx * tx + ny * ty + nz * tz;
			tx -= nx * d; ty -= ny * d; tz -= nz * d;
			var len:Float = Math.sqrt(tx * tx + ty * ty + tz * tz);
			if (!(len > 1e-10)) {
				// 无有效 UV 梯度时输出零切线，片元着色器沿用几何法线。
				continue;
			}
			tx /= len; ty /= len; tz /= len;
			// 由法线与切线叉积反推切线空间 bitangent 方向，与累加 UV 导数的 bitangent 符号比较。
			var bx:Float = ny * tz - nz * ty;
			var by:Float = nz * tx - nx * tz;
			var bz:Float = nx * ty - ny * tx;
			var ux:Float = accB[p], uy:Float = accB[p + 1], uz:Float = accB[p + 2];
			var handed:Float = (bx * ux + by * uy + bz * uz) < 0 ? -1 : 1;
			var o:Int = i * 4;
			result[o] = tx;
			result[o + 1] = ty;
			result[o + 2] = tz;
			result[o + 3] = handed;
		}
		tangents = result;
		return tangents;
	}

	public var uvs(default, null):Array<Float>;
	/** 可选的线性 RGBA 顶点色 (COLOR_0)；缺省 null，仅材质启用顶点色时上传。 */
	public var colors(default, null):Array<Float>;
	/** 顶点色含半透明分量时启用透明队列。几何按只读资源使用。 */
	public var hasVertexAlpha(default, null):Bool = false;
	/** 可选第二套 UV (TEXCOORD_1)；缺省 null，仅 Lightmap 等显式使用时上传。 */
	public var uvs1(default, null):Array<Float>;
	/** 可选的显式切线 xyz 与手性 w；缺省为 null，首次法线贴图上传时按需生成缓存。 */
	public var tangents(default, null):Array<Float>;
	/** 每顶点四个关节索引和四个权重，上传和动画共享只读数据。 */
	public var influences(default, null):Array<Float>;
	public var vertexCount(default, null):Int;
	public var bounds(default, null):Bounds3D;

	public function new(vertices:Array<Float>, uvs:Array<Float> = null, influences:Array<Float> = null, normals:Array<Float> = null, indices:Array<Int> = null, tangents:Array<Float> = null, colors:Array<Float> = null, uvs1:Array<Float> = null) {
		if (vertices == null || vertices.length == 0 || vertices.length % 4 != 0)
			throw "几何数据必须由完整三角形组成";
		elementCount = indices == null ? Std.int(vertices.length / 4) : indices.length;
		if (elementCount == 0 || elementCount % 3 != 0) throw "三角形元素数量必须是三的倍数";
		if (indices != null) {
			var limit:Int = Std.int(vertices.length / 4);
			for (id in indices) if (id < 0 || id >= limit) throw "三维几何索引越界";
			_indices = indices.copy();
		}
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
		if (uvs1 != null && uvs1.length != vertexCount * 2) throw "第二套三维纹理坐标数量不匹配";
		if (colors != null) {
			if (colors.length == vertexCount * 3) {
				var rgba:Array<Float> = [];
				for (i in 0...vertexCount) {
					for (c in 0...3) rgba.push(colors[i * 3 + c]);
					rgba.push(1);
				}
				colors = rgba;
			}
			if (colors.length != vertexCount * 4) throw "三维顶点色数量不匹配";
			for (i in 0...colors.length) {
				var channel:Float = colors[i];
				if (!Math.isFinite(channel) || channel < 0 || channel > 1) throw "顶点色分量须在 0 到 1 之间";
				if ((i & 3) == 3 && channel < 1) hasVertexAlpha = true;
			}
		}
		if (uvs1 != null) for (coord in uvs1) if (!Math.isFinite(coord)) throw "第二套纹理坐标必须是有限数";
		if (influences != null && influences.length > 0 && influences.length != vertexCount * 8) throw "关节权重数量不匹配";
		if (normals != null && normals.length != vertexCount * 3) throw "三维法线数量不匹配";
		if (tangents != null && tangents.length != vertexCount * 4) throw "三维切线数量不匹配";
		_normals = normals;
		this.tangents = tangents;
		this.uvs = uvs;
		this.colors = colors;
		this.uvs1 = uvs1;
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
		var indices:Array<Int> = [];
		function face(a:Int, b:Int, c:Int, d:Int, light:Float):Void {
			var base:Int = Std.int(vertices.length / 4);
			for (id in [0,1,2,0,2,3]) indices.push(base + id);
			for (corner in [a, b, c, d]) {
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
		return new Geometry3D(vertices, null, null, null, indices);
	}

	/** 位于 XY 平面，正面朝向正 Z。 */
	public static function plane(width:Float = 1, height:Float = 1):Geometry3D {
		if (!(width > 0 && height > 0)) throw "平面尺寸必须为正";
		var x:Float = width * 0.5, y:Float = height * 0.5;
		return new Geometry3D([
			-x, -y, 0., 1., x, -y, 0., 1., x, y, 0., 1.,
			-x, y, 0., 1.
		], [0., 1., 1., 1., 1., 0., 0., 0.], null, null, [0,1,2,0,2,3]);
	}

	/** 经纬球体。只计算一份经线，首尾复用相同坐标，极点处跳过退化三角形。 */
	public static function sphere(radius:Float = 0.5, segments:Int = 24, rings:Int = 16):Geometry3D {
		if (!(radius > 0 && Math.isFinite(radius)) || segments < 3 || rings < 2) throw "球体半径或细分数无效";
		var indices:Array<Int> = [];
		var grid:Array<Float> = [];
		for (row in 0...(rings + 1)) {
			var latitude:Float = Math.PI * (row / rings - 0.5);
			var y:Float = Math.sin(latitude);
			var r:Float = row == 0 || row == rings ? 0 : Math.cos(latitude);
			var columns:Int = row == 0 || row == rings ? 1 : segments;
			for (col in 0...columns) {
				var angle:Float = 2 * Math.PI * col / segments;
				var x:Float = r * Math.cos(angle), z:Float = r * Math.sin(angle);
				grid.push(x * radius);
				grid.push(y * radius);
				grid.push(z * radius);
				grid.push(0.32 + 0.68 * Math.max(0, -0.36 * x + 0.8 * y + 0.48 * z));
			}
		}
		function emit(index:Int):Void {
			// 两极各保留一个顶点，所有经线共享。
			indices.push(index < segments ? 0 : index >= rings * segments ? 1 + (rings - 1) * segments : index - segments + 1);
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
		var result:Geometry3D = new Geometry3D(grid, null, null, null, indices);
		result._radial = true;
		return result;
	}
}
