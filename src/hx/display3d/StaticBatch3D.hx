package hx.display3d;

import haxe.ds.ObjectMap;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 将静止网格的世界变换烘焙为三角形。仅保留原部件编号，不持有源节点。 */
@:allow(hx.scene3d.SceneWriter3D)
@:allow(hx.scene3d.SceneReader3D)
class StaticBatch3D extends Mesh3D {
	private var _ends:Array<Int>;
	private var _ids:Array<Int>;

	private function new(geometry:Geometry3D, source:Mesh3D, ends:Array<Int>, ids:Array<Int>) {
		super(geometry, 0xffffff, source.material);
		castShadow = source.castShadow;
		pickable = source.pickable;
		frustumCulling = source.frustumCulling;
		sourceCount = ids.length;
		_ends = ends;
		_ids = ids;
	}

	/** 根据合并后的三角形号返回构建时输入数组中的下标。 */
	public function partAt(triangle:Int):Int {
		if (triangle < 0 || triangle >= _ends[_ends.length - 1]) return -1;
		var lo:Int = 0, hi:Int = _ends.length - 1;
		while (lo < hi) {
			var mid:Int = (lo + hi) >> 1;
			if (triangle < _ends[mid]) hi = mid;
			else lo = mid + 1;
		}
		return _ids[lo];
	}

	/** 按材质、顶点格式、交互属性和 XZ 区块分组。区块大小为零时不分区。源对象不会自动移除。 */
	public static function build(sources:Array<Mesh3D>, cellSize:Float = 0):Array<StaticBatch3D> {
		if (!Math.isFinite(cellSize) || cellSize < 0) throw "静态区块尺寸无效";
		var groups:ObjectMap<Material3D, Map<String, Array<Int>>> = new ObjectMap();
		var ordered:Array<Array<Int>> = [];
		var matrix:Matrix3D = new Matrix3D();
		for (i in 0...sources.length) {
			var mesh:Mesh3D = sources[i];
			if (mesh == null || mesh.skinBinding != null || mesh.instances != null || mesh.geometry.influences != null
				|| mesh.material.alpha != 1 || mesh.material.blendTextureAlpha || (mesh.material.useVertexColor && mesh.geometry.hasVertexAlpha) || !mesh.visible)
				throw "静态合批只接收可见、不透明、无蒙皮的普通网格";
			var cells:Map<String, Array<Int>> = groups.get(mesh.material);
			if (cells == null) {
				cells = [];
				groups.set(mesh.material, cells);
			}
			var flags:Int = (mesh.geometry.uvs == null ? 0 : 1) | (mesh.castShadow ? 2 : 0) | (mesh.pickable ? 4 : 0) | (mesh.frustumCulling ? 8 : 0)
				| (mesh.geometry.colors == null ? 0 : 16) | (mesh.geometry.uvs1 == null ? 0 : 32);
			var key:String = Std.string(flags);
			if (cellSize > 0) {
				mesh.copyWorldTo(matrix);
				key += "/" + Math.floor(matrix.rawData[12] / cellSize) + "/" + Math.floor(matrix.rawData[14] / cellSize);
			}
			var group:Array<Int> = cells.get(key);
			if (group == null) {
				group = [];
				cells.set(key, group);
				ordered.push(group);
			}
			group.push(i);
		}
		return [for (ids in ordered) bake(sources, ids, matrix)];
	}

	private static function bake(sources:Array<Mesh3D>, ids:Array<Int>, matrix:Matrix3D):StaticBatch3D {
		var first:Mesh3D = sources[ids[0]];
		var vertices:Array<Float> = [], normals:Array<Float> = [];
		var uv:Array<Float> = first.geometry.uvs == null ? null : [];
		var uv1:Array<Float> = first.geometry.uvs1 == null ? null : [];
		var colors:Array<Float> = first.geometry.colors == null ? null : [];
		var tangents:Array<Float> = first.material.normalTexture != null && first.geometry.uvs != null ? [] : null;
		var indices:Array<Int> = [], ends:Array<Int> = [];
		var inverse:Matrix3D = new Matrix3D();
		var base:Int = 0;
		for (id in ids) {
			var mesh:Mesh3D = sources[id];
			var g:Geometry3D = mesh.geometry;
			mesh.copyWorldTo(matrix);
			var m:Array<Float> = matrix.rawData;
			inverse.copyRawDataFrom(m);
			if (!inverse.invert()) throw "静态合批遇到不可逆的网格变换";
			var n:Array<Float> = inverse.rawData;
			var data:Array<Float> = g.getVertexData(), normal:Array<Float> = g.normals();
			var sourceTangents:Array<Float> = tangents == null ? null : g.ensureTangents();
			var handedness:Float = (m[0] * (m[5] * m[10] - m[9] * m[6]) - m[4] * (m[1] * m[10] - m[9] * m[2])
				+ m[8] * (m[1] * m[6] - m[5] * m[2])) < 0 ? -1 : 1;
			for (i in 0...g.vertexCount) {
				var p:Int = i * 4, j:Int = i * 3;
				var x:Float = data[p], y:Float = data[p + 1], z:Float = data[p + 2];
				for (axis in 0...3) vertices.push(m[axis] * x + m[4 + axis] * y + m[8 + axis] * z + m[12 + axis]);
				vertices.push(data[p + 3]);
				// 使用逆转置处理非均匀缩放，保留顶点原有法线方向。
				for (axis in 0...3) {
					var k:Int = axis * 4;
					normals.push(n[k] * normal[j] + n[k + 1] * normal[j + 1] + n[k + 2] * normal[j + 2]);
				}
				if (uv != null) {
					uv.push(g.uvs[i * 2]);
					uv.push(g.uvs[i * 2 + 1]);
				}
				if (uv1 != null) {
					uv1.push(g.uvs1[i * 2]);
					uv1.push(g.uvs1[i * 2 + 1]);
				}
				if (colors != null) for (axis in 0...4) colors.push(g.colors[i * 4 + axis]);
				if (sourceTangents != null) {
					var t:Int = i * 4;
					var tx:Float = sourceTangents[t], ty:Float = sourceTangents[t + 1], tz:Float = sourceTangents[t + 2];
					for (axis in 0...3) tangents.push(m[axis] * tx + m[4 + axis] * ty + m[8 + axis] * tz);
					tangents.push(sourceTangents[t + 3] * handedness);
				}
			}
			// 镜像变换已经写入顶点，统一绕序，保证同一静态批次可共用倒壳剔除方向。
			if (handedness < 0) {
				for (face in 0...Std.int(g.elementCount / 3)) {
					var firstIndex:Int = face * 3;
					indices.push(base + g.indexAt(firstIndex));
					indices.push(base + g.indexAt(firstIndex + 2));
					indices.push(base + g.indexAt(firstIndex + 1));
				}
			} else for (i in 0...g.elementCount) indices.push(base + g.indexAt(i));
			base += g.vertexCount;
			ends.push(Std.int(indices.length / 3));
		}
		return new StaticBatch3D(new Geometry3D(vertices, uv, null, normals, indices, tangents, colors, uv1), first, ends, ids);
	}
}
