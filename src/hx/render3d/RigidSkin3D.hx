package hx.render3d;

import haxe.ds.ObjectMap;
import hx.animation3d.Skin3D;
import hx.animation3d.SkinBinding3D;
import hx.assets.ModelAsset;
import hx.display3d.Mesh3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.formats.gltf.GltfData.GltfSkinData;
import hx.geom.Matrix3D;
import hx.geometry3d.Geometry3D;

/**
 * 节点分段模型的刚性蒙皮。
 * 每个部件绑定到一个关节节点、权重恒为 1，顶点按 rest 姿态烘焙到模型空间；
 * 与原节点变换数学等价，可复用 Skin3D 与 SkinBatch3D 的合批路径，资产无需改写。
 */
@:allow(hx.display3d.Model3D)
class RigidSkin3D {
	/** 回落普通节点渲染时的节点数量上限，避免关节矩阵超出移动端 uniform 预算。 */
	public static inline var MAX_NODES:Int = 32;

	/** 首次为资产准备关节表、rest 全局矩阵和烘焙几何缓存。 */
	static function prepare(asset:ModelAsset):Void {
		if (asset._rigidSkinData != null) return;
		var data = asset._data;
		var count:Int = data.nodes.length;
		var rest = asset._rest;
		var locals:Array<Matrix3D> = [];
		for (i in 0...count) {
			var node = data.nodes[i];
			var m:Matrix3D;
			if (node.matrix != null) m = new Matrix3D(node.matrix);
			else {
				m = new Matrix3D();
				Model3D.compose(m.rawData, rest.translations[i], rest.rotations[i], rest.scales[i]);
			}
			locals.push(m);
		}
		var globals:Array<Matrix3D> = [];
		for (i in 0...count) globals.push(null);
		function resolve(index:Int):Matrix3D {
			var cached:Matrix3D = globals[index];
			if (cached != null) return cached;
			var g:Matrix3D = new Matrix3D(locals[index].rawData);
			var parent:Int = data.parents[index];
			// 列主序下 append(parent) 得到 parent × local。
			if (parent >= 0) g.append(resolve(parent));
			globals[index] = g;
			return g;
		}
		var inverseBindMatrices:Array<Array<Float>> = [];
		for (i in 0...count) {
			resolve(i);
			var inverse:Matrix3D = new Matrix3D(globals[i].rawData);
			if (!inverse.invert()) throw "刚性蒙皮节点变换不可逆：" + data.nodes[i].name;
			inverseBindMatrices.push(inverse.rawData.copy());
		}
		asset._restGlobals = globals;
		asset._rigidSkinData = {joints: [for (i in 0...count) i], inverseBindMatrices: inverseBindMatrices};
		asset._rigidGeometry = [];
		for (i in 0...count) asset._rigidGeometry.push(new ObjectMap());
	}

	/** 关节按节点索引一一对应，顶点权重里的关节号就是节点索引。 */
	static function skinData(asset:ModelAsset):GltfSkinData {
		prepare(asset);
		return asset._rigidSkinData;
	}

	/** 本体部件按所属节点的 rest 全局矩阵烘焙，结果在资产内按节点与源几何缓存共享。 */
	static function bakedGeometry(asset:ModelAsset, nodeIndex:Int, geometry:Geometry3D):Geometry3D {
		prepare(asset);
		var cache:ObjectMap<Geometry3D, Geometry3D> = asset._rigidGeometry[nodeIndex];
		var baked:Geometry3D = cache.get(geometry);
		if (baked != null) return baked;
		baked = bake(geometry, asset._restGlobals[nodeIndex], nodeIndex);
		cache.set(geometry, baked);
		return baked;
	}

	/** 外部挂件按其局部变换与挂点关节的 rest 全局矩阵烘焙到模型空间。 */
	static function bakedAttachment(asset:ModelAsset, jointIndex:Int, mesh:Mesh3D):Geometry3D {
		prepare(asset);
		var world:Matrix3D = localMatrix(mesh);
		world.append(asset._restGlobals[jointIndex]);
		return bake(mesh.geometry, world, jointIndex);
	}

	/** 把局部几何烘焙到模型绑定姿态：位置乘矩阵、法线用逆转置并归一化，每顶点绑定单一关节。 */
	static function bake(geometry:Geometry3D, world:Matrix3D, joint:Int):Geometry3D {
		var count:Int = geometry.vertexCount;
		var source:Array<Float> = geometry.getVertexData();
		var m:Array<Float> = world.rawData;
		var vertices:Array<Float> = [for (_ in 0...count * 4) 0.0];
		var influences:Array<Float> = [for (_ in 0...count * 8) 0.0];
		for (i in 0...count) {
			var p:Int = i * 4;
			var x:Float = source[p], y:Float = source[p + 1], z:Float = source[p + 2];
			vertices[p] = m[0] * x + m[4] * y + m[8] * z + m[12];
			vertices[p + 1] = m[1] * x + m[5] * y + m[9] * z + m[13];
			vertices[p + 2] = m[2] * x + m[6] * y + m[10] * z + m[14];
			vertices[p + 3] = source[p + 3];
			var k:Int = i * 8;
			influences[k] = joint;
			influences[k + 4] = 1;
		}
		var sourceNormals:Array<Float> = geometry.normals();
		var normals:Array<Float> = [for (_ in 0...count * 3) 0.0];
		var inverse:Matrix3D = new Matrix3D(m);
		var invertible:Bool = inverse.invert();
		var q:Array<Float> = invertible ? inverse.rawData : null;
		for (i in 0...count) {
			var p:Int = i * 3;
			var x:Float = sourceNormals[p], y:Float = sourceNormals[p + 1], z:Float = sourceNormals[p + 2];
			var nx:Float, ny:Float, nz:Float;
			if (invertible) {
				// 逆转置：n' = (M⁻¹)ᵀ n。
				nx = q[0] * x + q[1] * y + q[2] * z;
				ny = q[4] * x + q[5] * y + q[6] * z;
				nz = q[8] * x + q[9] * y + q[10] * z;
			} else {
				nx = x; ny = y; nz = z;
			}
			var length:Float = Math.sqrt(nx * nx + ny * ny + nz * nz);
			if (length > 1e-12) {
				nx /= length; ny /= length; nz /= length;
			} else {
				nx = 0; ny = 0; nz = 1;
			}
			normals[p] = nx;
			normals[p + 1] = ny;
			normals[p + 2] = nz;
		}
		var uvs:Array<Float> = geometry.uvs == null ? null : geometry.uvs.copy();
		var indices:Array<Int> = geometry.indexed ? [for (i in 0...geometry.elementCount) geometry.indexAt(i)] : null;
		return new Geometry3D(vertices, uvs, influences, normals, indices);
	}

	/** 按节点当前 TRS 组合局部矩阵，公式与 Node3D 的局部变换一致（挂件没有导入姿态基矩阵）。 */
	static function localMatrix(node:Node3D):Matrix3D {
		var rad:Float = Math.PI / 180;
		var cx:Float = Math.cos(node.rotationX * rad), sx:Float = Math.sin(node.rotationX * rad);
		var cy:Float = Math.cos(node.rotationY * rad), sy:Float = Math.sin(node.rotationY * rad);
		var cz:Float = Math.cos(node.rotationZ * rad), sz:Float = Math.sin(node.rotationZ * rad);
		var m:Array<Float> = [for (_ in 0...16) 0.0];
		m[15] = 1;
		var sxr:Float = node.scaleX, syr:Float = node.scaleY, szr:Float = node.scaleZ;
		m[0] = cz * cy * sxr;
		m[1] = sz * cy * sxr;
		m[2] = -sy * sxr;
		m[4] = (cz * sy * sx - sz * cx) * syr;
		m[5] = (sz * sy * sx + cz * cx) * syr;
		m[6] = cy * sx * syr;
		m[8] = (cz * sy * cx + sz * sx) * szr;
		m[9] = (sz * sy * cx - cz * sx) * szr;
		m[10] = cy * cx * szr;
		m[12] = node.x;
		m[13] = node.y;
		m[14] = node.z;
		return new Matrix3D(m);
	}
}
