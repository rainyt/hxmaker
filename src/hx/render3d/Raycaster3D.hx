package hx.render3d;

import hx.display3d.Mesh3D;
import hx.display3d.InstancedMesh3D.InstanceData3D;
import hx.display3d.Node3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;

/** 两阶段拾取。先排除世界包围盒，再在局部空间做双面三角形求交。 */
class Raycaster3D {
	private var _inverse:Matrix3D = new Matrix3D();
	private var _best:Mesh3D;
	private var _distance:Float;
	private var _triangle:Int;
	private var _instanceIndex:Int;
	private var _instanceWorld:Matrix3D = new Matrix3D();
	private var _instanceBounds:hx.geom.Bounds3D = new hx.geom.Bounds3D();

	public function new() {}

	public function intersect(root:Node3D, ray:Ray3D):PickResult3D {
		if (root == null || ray == null) throw "拾取需要场景根节点和射线";
		_best = null;
		_distance = ray.maxDistance;
		visit(root, ray);
		if (_best == null) return null;
		var part:Int = (_best is hx.display3d.StaticBatch3D) ? cast(_best, hx.display3d.StaticBatch3D).partAt(_triangle) : -1;
		var result:PickResult3D = new PickResult3D(_best, ray.at(_distance), _distance, _triangle, _instanceIndex, part);
		_best = null;
		return result;
	}

	private function visit(node:Node3D, ray:Ray3D):Void {
		if (!node.visible) return;
		var world:Matrix3D = node.updateWorld();
		if (node is Mesh3D) {
			var mesh:Mesh3D = cast node;
			if (mesh.pickable && mesh.material.alpha > 0 && ray.intersectsBounds(mesh.updateBounds(world), _distance)) {
				if (mesh.instances == null) intersectMesh(mesh, world, ray, -1);
				else {
					var blocks:Int = Math.ceil(mesh.instances.count / InstanceData3D.BLOCK_SIZE);
					for (block in 0...blocks) {
						if (blocks > 1) {
							_instanceBounds.transformFrom(mesh.instances.blockAt(block), world);
							if (!ray.intersectsBounds(_instanceBounds, _distance)) continue;
						}
						var first:Int = block * InstanceData3D.BLOCK_SIZE;
						var end:Int = Std.int(Math.min(first + InstanceData3D.BLOCK_SIZE, mesh.instances.count));
						for (index in first...end) {
							mesh.instances.getTransformAt(index, _instanceWorld);
							_instanceWorld.append(world);
							_instanceBounds.transformFrom(mesh.geometry.bounds, _instanceWorld);
							if (ray.intersectsBounds(_instanceBounds, _distance)) intersectMesh(mesh, _instanceWorld, ray, index);
						}
					}
				}
			}
		}
		if (node.spatialIndex != null) {
			var ids:Array<Int> = node.spatialIndex.query(null, null, ray, _distance);
			if (ids != null) {
				for (id in ids) visit(node.getChildAt(id), ray);
				return;
			}
		}
		for (i in 0...node.numChildren) visit(node.getChildAt(i), ray);
	}

	private function intersectMesh(mesh:Mesh3D, world:Matrix3D, ray:Ray3D, instanceIndex:Int):Void {
		_inverse.copyRawDataFrom(world.rawData);
		if (!_inverse.invert()) return;
		// 不归一化变换后的方向，使三角形返回的参数仍是世界距离。
		var m:Array<Float> = _inverse.rawData;
		var o:Vector3D = ray._origin, d:Vector3D = ray._direction;
		var ox:Float = m[0] * o.x + m[4] * o.y + m[8] * o.z + m[12];
		var oy:Float = m[1] * o.x + m[5] * o.y + m[9] * o.z + m[13];
		var oz:Float = m[2] * o.x + m[6] * o.y + m[10] * o.z + m[14];
		var dx:Float = m[0] * d.x + m[4] * d.y + m[8] * d.z;
		var dy:Float = m[1] * d.x + m[5] * d.y + m[9] * d.z;
		var dz:Float = m[2] * d.x + m[6] * d.y + m[10] * d.z;
		var g:Geometry3D = mesh.drawGeometry;
		var count:Int = Std.int(g.elementCount / 3);
		var vertices:Array<Float> = mesh.skinBinding == null ? g.getVertexData() : mesh.skinBinding.vertices();
		for (triangle in 0...count) {
			// Möller–Trumbore 求交，直接使用标量避免为每个三角形创建临时向量。
			var t:Int = triangle * 3;
			var i:Int = g.indexAt(t) * 4, b:Int = g.indexAt(t + 1) * 4, c:Int = g.indexAt(t + 2) * 4;
			var ax:Float = vertices[i], ay:Float = vertices[i + 1], az:Float = vertices[i + 2];
			var ex:Float = vertices[b] - ax, ey:Float = vertices[b + 1] - ay, ez:Float = vertices[b + 2] - az;
			var fx:Float = vertices[c] - ax, fy:Float = vertices[c + 1] - ay, fz:Float = vertices[c + 2] - az;
			var px:Float = dy * fz - dz * fy, py:Float = dz * fx - dx * fz, pz:Float = dx * fy - dy * fx;
			var det:Float = ex * px + ey * py + ez * pz;
			if (det * det <= 1e-24 * (ex * ex + ey * ey + ez * ez) * (px * px + py * py + pz * pz)) continue;
			var tx:Float = ox - ax, ty:Float = oy - ay, tz:Float = oz - az;
			var u:Float = (tx * px + ty * py + tz * pz) / det;
			if (u < -1e-9 || u > 1.000000001) continue;
			var qx:Float = ty * ez - tz * ey, qy:Float = tz * ex - tx * ez, qz:Float = tx * ey - ty * ex;
			var v:Float = (dx * qx + dy * qy + dz * qz) / det;
			if (v < -1e-9 || u + v > 1.000000001) continue;
			var distance:Float = (fx * qx + fy * qy + fz * qz) / det;
			if (!(distance >= 0 && distance <= _distance) || (distance == _distance && _best != null)) continue;
			_best = mesh;
			_instanceIndex = instanceIndex;
			_distance = distance;
			_triangle = triangle;
		}
	}
}
