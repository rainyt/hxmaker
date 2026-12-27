package hx.collision3d;

import hx.collision3d.TriangleDistance3D.TrianglePair3D;
import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

/** 封闭凸楔形代理，沿局部 +Z 升高；在世界空间求距，支持可逆仿射节点变换。 */
class RampCollider3D extends Collider3D {
	/** 局部宽、高、深，均为正有限数值；修改后查询自动使用新尺寸。 */
	public var size:Vector3D;

	private var _triangles:Array<RampTriangle3D> = [];
	private var _planes:Array<RampPlane3D> = [];
	private var _bounds:Bounds3D;
	private var _matrix:Matrix3D = new Matrix3D();
	private var _cachedNode:Node3D;
	private var _cachedVersion:Int = -1;
	private var _size:Vector3D = new Vector3D();
	private var _offset:Vector3D = new Vector3D();

	/** 创建沿局部 +Z 上升的实心坡道；底面 Y=0，宽、高、深均以局部单位计。 */
	public function new(width:Float, height:Float, depth:Float, node:Node3D = null) {
		super(node);
		size = new Vector3D(width, height, depth);
		validate();
	}

	/** 校验对象生命周期与参数范围；无效时抛出中文异常。 */
	override public function validate():Void {
		super.validate();
		CollisionMath3D.vector(size);
		if (size.x <= 0 || size.y <= 0 || size.z <= 0)
			throw "坡道尺寸必须为正";
	}

	private function refresh():Void {
		var matrix:Matrix3D = null;
		var version:Int = 0;
		if (node != null) {
			node.copyWorldTo(_matrix);
			matrix = _matrix;
			version = node.worldVersion;
		}
		if (_bounds != null && node == _cachedNode && version == _cachedVersion && size != null && offset != null
			&& _size.equals(size) && _offset.equals(offset)) return;
		validate();
		if (matrix != null && Math.abs(matrix.determinant) < 1e-12)
			throw "坡道节点变换不可退化";

		var x:Float = size.x / 2, z:Float = size.z / 2;
		var local:Array<Vector3D> = [
			new Vector3D(-x, 0, -z),
			new Vector3D(x, 0, -z),
			new Vector3D(-x, 0, z),
			new Vector3D(x, 0, z),
			new Vector3D(-x, size.y, z),
			new Vector3D(x, size.y, z)
		];
		var points:Array<Vector3D> = [];
		var middle:Vector3D = new Vector3D();
		var minX:Float = Math.POSITIVE_INFINITY, minY:Float = minX, minZ:Float = minX;
		var maxX:Float = Math.NEGATIVE_INFINITY, maxY:Float = maxX, maxZ:Float = maxX;
		for (p in local) {
			var v:Vector3D = p.add(offset);
			if (matrix != null)
				v = matrix.transformVector(v);
			CollisionMath3D.vector(v);
			points.push(v);
			minX = Math.min(minX, v.x);
			minY = Math.min(minY, v.y);
			minZ = Math.min(minZ, v.z);
			maxX = Math.max(maxX, v.x);
			maxY = Math.max(maxY, v.y);
			maxZ = Math.max(maxZ, v.z);
			middle = middle.add(v);
		}
		middle.scaleBy(1 / 6);
		CollisionMath3D.vector(middle);
		var nextTriangles:Array<RampTriangle3D> = [],
			nextPlanes:Array<RampPlane3D> = [];
		for (face in [[0, 1, 3, 2], [0, 4, 5, 1], [2, 3, 5, 4], [0, 2, 4], [1, 5, 3]]) {
			var a:Vector3D = points[face[0]],
				b:Vector3D = points[face[1]],
				c:Vector3D = points[face[2]],
				normal:Vector3D = b.subtract(a).crossProduct(c.subtract(a));
			if (!Math.isFinite(normal.length) || normal.length < 1e-12)
				throw "坡道表面退化或超出数值范围";
			normal.normalize();
			if (normal.dotProduct(middle.subtract(a)) > 0)
				normal.scaleBy(-1);
			nextPlanes.push({normal: normal, constant: -normal.dotProduct(a)});
			for (i in 1...(face.length - 1))
				nextTriangles.push({
					a: a,
					b: points[face[i]],
					c: points[face[i + 1]],
					normal: normal
				});
		}
		_bounds = new Bounds3D(minX, minY, minZ, maxX, maxY, maxZ);
		_triangles = nextTriangles;
		_planes = nextPlanes;
		_cachedNode = node;
		_cachedVersion = version;
		_size.copyFrom(size);
		_offset.copyFrom(offset);
	}

	/** 返回世界空间轴对齐包围盒，包含所属节点的变换。 */
	override public function getWorldBounds():Bounds3D {
		refresh();
		return _bounds;
	}

	private function lineIntersects(start:Vector3D, end:Vector3D):Bool {
		var near:Float = 0., far:Float = 1.;
		for (plane in _planes) {
			var a:Float = plane.normal.dotProduct(start) + plane.constant;
			var b:Float = plane.normal.dotProduct(end) + plane.constant;
			if (a > 0 && b > 0)
				return false;
			if (a <= 0 && b <= 0)
				continue;
			var t:Float = a / (a - b);
			if (a > b)
				near = Math.max(near, t);
			else
				far = Math.min(far, t);
			if (near > far)
				return false;
		}
		return true;
	}

	/** 计算世界竖直胶囊与代理的距离；高度包含两端半球，负分离量表示重叠。 */
	override public function sampleCapsule(center:Vector3D, radius:Float, height:Float):CollisionSample3D {
		refresh();
		var half:Float = height / 2 - radius,
			start:Vector3D = new Vector3D(center.x, center.y - half, center.z),
			end:Vector3D = new Vector3D(center.x, center.y + half, center.z);
		var best:TrianglePair3D = null, face:Vector3D = null;
		for (triangle in _triangles) {
			var pair:TrianglePair3D = TriangleDistance3D.segmentTriangle(start, end, triangle.a, triangle.b, triangle.c);
			if (best == null
				|| pair.distanceSquared < best.distanceSquared - 1e-16
				|| (Math.abs(pair.distanceSquared - best.distanceSquared) <= 1e-16 && triangle.normal.y > face.y)) {
				best = pair;
				face = triangle.normal;
			}
		}
		if (!Math.isFinite(best.distanceSquared))
			throw "坡道距离超出数值范围";
		if (lineIntersects(start, end) || best.distanceSquared < 1e-20) {
			var depth:Float = Math.POSITIVE_INFINITY, direction:Vector3D = null;
			// 中心线进入凸体时，按最小可分离面保守推出，避免产生不确定的零距离法线。
			for (plane in _planes) {
				var amount:Float = radius + half * Math.abs(plane.normal.y) - (plane.normal.dotProduct(center) + plane.constant);
				if (amount < depth) {
					depth = amount;
					direction = plane.normal;
				}
			}
			return {
				separation: -Math.max(0, depth),
				normal: direction.clone(),
				point: best.surface.clone(),
				surfaceNormal: direction.clone()
			};
		}
		var distance:Float = Math.sqrt(best.distanceSquared),
			normal:Vector3D = best.line.subtract(best.surface);
		normal.scaleBy(1 / distance);
		if (!Math.isFinite(distance))
			throw "坡道距离超出数值范围";
		return {
			separation: distance - radius,
			normal: normal,
			point: best.surface.clone(),
			surfaceNormal: face.clone()
		};
	}

	/** 查询世界射线最近命中；最大距离从射线起点计算，无命中返回 null。 */
	override public function raycast(ray:Ray3D, maxDistance:Float):CollisionHit3D {
		refresh();
		var origin:Vector3D = ray.origin, direction:Vector3D = ray.direction;
		var near:Float = 0., far:Float = Math.min(ray.maxDistance, maxDistance), normal:Vector3D = null, inside:Vector3D = null, nearest:Float = Math.NEGATIVE_INFINITY;
		for (plane in _planes) {
			var distance:Float = plane.normal.dotProduct(origin) + plane.constant,
				denominator:Float = plane.normal.dotProduct(direction);
			if (distance > nearest) {
				nearest = distance;
				inside = plane.normal;
			}
			if (Math.abs(denominator) < 1e-12) {
				if (distance > 0)
					return null;
				continue;
			}
			var t:Float = -distance / denominator;
			if (denominator < 0) {
				if (t > near) {
					near = t;
					normal = plane.normal;
				}
			} else
				far = Math.min(far, t);
			if (near > far)
				return null;
		}
		if (!Math.isFinite(near))
			return null;
		return new CollisionHit3D(this, ray.at(near), normal == null ? inside : normal, near);
	}

	/** 幂等注销代理并清空世界几何缓存，不销毁借用节点。 */
	override public function dispose():Void {
		if (isDisposed)
			return;
		super.dispose();
		_triangles.resize(0);
		_planes.resize(0);
		_bounds = null;
		_cachedNode = null;
	}
}

private typedef RampTriangle3D = {var a:Vector3D; var b:Vector3D; var c:Vector3D; var normal:Vector3D;}
private typedef RampPlane3D = {var normal:Vector3D; var constant:Float;}
