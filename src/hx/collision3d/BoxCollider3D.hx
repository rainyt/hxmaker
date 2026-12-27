package hx.collision3d;

import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

/** 显式箱体代理。节点旋转和剪切时使用变换后的世界 AABB。 */
class BoxCollider3D extends Collider3D {
	public var size:Vector3D;
	private var _bounds:Bounds3D;
	private var _matrix:Matrix3D = new Matrix3D();
	private var _cachedNode:Node3D;
	private var _cachedVersion:Int = -1;
	private var _size:Vector3D = new Vector3D();
	private var _offset:Vector3D = new Vector3D();

	public function new(width:Float, height:Float, depth:Float, node:Node3D = null) {
		super(node);
		size = new Vector3D(width, height, depth);
		validate();
	}

	override public function validate():Void {
		super.validate();
		CollisionMath3D.vector(size);
		if (size.x <= 0 || size.y <= 0 || size.z <= 0) throw "碰撞箱的尺寸必须为正";
	}

	override public function getWorldBounds():Bounds3D {
		var version:Int = 0;
		if (node != null) {
			node.copyWorldTo(_matrix);
			version = node.worldVersion;
		}
		if (_bounds != null && node == _cachedNode && version == _cachedVersion && size != null && offset != null
			&& _size.equals(size) && _offset.equals(offset)) return _bounds;
		validate();
		var hx:Float = size.x * 0.5, hy:Float = size.y * 0.5, hz:Float = size.z * 0.5;
		var local:Bounds3D = new Bounds3D(offset.x - hx, offset.y - hy, offset.z - hz, offset.x + hx, offset.y + hy, offset.z + hz);
		var bounds:Bounds3D = local;
		if (node != null) {
			bounds = new Bounds3D();
			bounds.transformFrom(local, _matrix);
		}
		if (!(Math.isFinite(bounds.x) && Math.isFinite(bounds.y) && Math.isFinite(bounds.z)
			&& Math.isFinite(bounds.halfX) && Math.isFinite(bounds.halfY) && Math.isFinite(bounds.halfZ)))
			throw "碰撞箱世界边界超出有限范围";
		_size.copyFrom(size);
		_offset.copyFrom(offset);
		_cachedNode = node;
		_cachedVersion = version;
		return _bounds = bounds;
	}

	override public function sampleCapsule(center:Vector3D, radius:Float, height:Float):CollisionSample3D {
		var sample:CollisionSample3D = CollisionMath3D.sample(center, radius, height, getWorldBounds());
		// 圆角的接触法线用于滑动，箱顶法线用于判断是否可站立。
		if (sample.normal.y > 1e-8) sample.surfaceNormal = new Vector3D(0, 1, 0);
		return sample;
	}

	override public function raycast(ray:Ray3D, maxDistance:Float):CollisionHit3D {
		var box:Bounds3D = getWorldBounds();
		var origin:Vector3D = ray.origin, direction:Vector3D = ray.direction;
		var near:Float = 0, far:Float = Math.min(ray.maxDistance, maxDistance);
		var normal:Vector3D = new Vector3D();
		for (axis in 0...3) {
			var coordinate:Float = axis == 0 ? origin.x : axis == 1 ? origin.y : origin.z;
			var middle:Float = axis == 0 ? box.x : axis == 1 ? box.y : box.z;
			var half:Float = axis == 0 ? box.halfX : axis == 1 ? box.halfY : box.halfZ;
			var rate:Float = axis == 0 ? direction.x : axis == 1 ? direction.y : direction.z;
			var lo:Float = middle - half - coordinate, hi:Float = middle + half - coordinate;
			if (rate == 0) {
				if (lo > 0 || hi < 0) return null;
			} else {
				var entry:Float = (rate > 0 ? lo : hi) / rate;
				var exit:Float = (rate > 0 ? hi : lo) / rate;
				if (entry > near) {
					near = entry;
					var sign:Float = rate > 0 ? -1 : 1;
					normal.setTo(axis == 0 ? sign : 0, axis == 1 ? sign : 0, axis == 2 ? sign : 0);
				}
				far = Math.min(far, exit);
				if (near > far) return null;
			}
		}
		if (!Math.isFinite(near)) return null;
		if (normal.lengthSquared == 0) normal = CollisionMath3D.sample(origin, 0, 0, box).normal;
		return new CollisionHit3D(this, ray.at(near), normal, near);
	}

	override public function dispose():Void {
		super.dispose();
		_cachedNode = null;
		_bounds = null;
	}
}
