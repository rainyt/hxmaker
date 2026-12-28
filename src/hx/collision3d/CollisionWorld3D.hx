package hx.collision3d;

import hx.geom.Bounds3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

/** 查询显式注册的碰撞代理。调用方负责更新代理节点和推进角色运动。 */
class CollisionWorld3D {
	public var isDisposed(default, null):Bool = false;
	public var colliders(get, never):Array<Collider3D>;
	@:allow(hx.navigation3d.NavTerrain3D)
	private var _entries:Array<Collider3D> = [];

	public function new() {}

	private function get_colliders():Array<Collider3D> return _entries.copy();

	private function checkAlive():Void {
		if (isDisposed) throw "碰撞世界已经销毁";
	}

	public function add<T:Collider3D>(value:T):T {
		checkAlive();
		if (value == null) throw "碰撞体不能为空";
		if (value.world == this) return value;
		if (value.world != null) throw "碰撞体必须先从原世界注销";
		value.validate();
		_entries.push(value);
		value.setWorld(this);
		return value;
	}

	public function remove(value:Collider3D):Void {
		if (value != null && _entries.remove(value)) value.setWorld(null);
	}

	public function clear():Void {
		for (value in _entries) value.setWorld(null);
		_entries.resize(0);
	}

	public function dispose():Void {
		if (isDisposed) return;
		clear();
		isDisposed = true;
	}

	private inline function accepts(value:Collider3D, mask:Int, includeTriggers:Bool):Bool {
		return value.enabled && (value.layer & mask) != 0 && (includeTriggers || !value.isTrigger);
	}

	public function overlapSphere(center:Vector3D, radius:Float, mask:Int = -1, includeTriggers:Bool = false):Array<CollisionHit3D> {
		return overlapCapsule(center, radius, radius * 2, mask, includeTriggers);
	}

	/** center 为世界中心，height 包含两端半球，刚好接触时穿透深度为零。 */
	public function overlapCapsule(center:Vector3D, radius:Float, height:Float, mask:Int = -1, includeTriggers:Bool = false):Array<CollisionHit3D> {
		checkAlive();
		CollisionMath3D.capsule(center, radius, height);
		var result:Array<CollisionHit3D> = [];
		for (value in _entries) {
			if (!accepts(value, mask, includeTriggers)) continue;
			var box:Bounds3D = value.getWorldBounds();
			if (Math.abs(center.x - box.x) > radius + box.halfX || Math.abs(center.y - box.y) > height * 0.5 + box.halfY
				|| Math.abs(center.z - box.z) > radius + box.halfZ) continue;
			if (value is TerrainCollider3D) {
				var terrain:TerrainCollider3D = cast value;
				var contact:CollisionHit3D = terrain.overlap(center, radius, height);
				if (contact != null) result.push(contact);
				continue;
			}
			var sample:CollisionSample3D = value.sampleCapsule(center, radius, height);
			if (sample.separation <= 0)
				result.push(new CollisionHit3D(value, sample.point, sample.normal, 0, 0, -sample.separation, false, sample.surfaceNormal));
		}
		return result;
	}

	public function sweepSphere(center:Vector3D, radius:Float, displacement:Vector3D, mask:Int = -1, includeTriggers:Bool = false,
			skin:Float = 1e-5):CollisionHit3D {
		return sweepCapsule(center, radius, radius * 2, displacement, mask, includeTriggers, skin);
	}

	/** 沿整段世界位移扫掠，返回首个接触。skin 为世界单位的安全间距。 */
	public function sweepCapsule(center:Vector3D, radius:Float, height:Float, displacement:Vector3D, mask:Int = -1, includeTriggers:Bool = false,
			skin:Float = 1e-5):CollisionHit3D {
		return sweep(center, radius, height, displacement, mask, includeTriggers, skin, 0);
	}

	/** 沿世界 -Y 扫掠胶囊，只选朝上接触且坡度限值以内的实体表面。 */
	public function probeGround(center:Vector3D, radius:Float, height:Float, distance:Float, minNormalY:Float = 0.7,
			mask:Int = -1, skin:Float = 1e-5):CollisionHit3D {
		if (!(distance >= 0 && Math.isFinite(distance) && minNormalY > 0 && minNormalY <= 1))
			throw "地面探测距离或坡度范围无效";
		return sweep(center, radius, height, new Vector3D(0, -distance, 0), mask, false, skin, minNormalY);
	}

	private function sweep(center:Vector3D, radius:Float, height:Float, displacement:Vector3D, mask:Int,
			includeTriggers:Bool, skin:Float, minNormalY:Float):CollisionHit3D {
		checkAlive();
		CollisionMath3D.capsule(center, radius, height);
		CollisionMath3D.vector(displacement);
		var length:Float = displacement.length;
		var end:Vector3D = center.add(displacement);
		CollisionMath3D.vector(end);
		if (!Math.isFinite(length) || !Math.isFinite(skin) || skin < 0) throw "扫掠距离与接触余量无效";
		var middleX:Float = center.x + displacement.x * 0.5;
		var middleY:Float = center.y + displacement.y * 0.5;
		var middleZ:Float = center.z + displacement.z * 0.5;
		var halfX:Float = Math.abs(displacement.x) * 0.5 + radius + skin;
		var halfY:Float = Math.abs(displacement.y) * 0.5 + height * 0.5 + skin;
		var halfZ:Float = Math.abs(displacement.z) * 0.5 + radius + skin;
		var position:Vector3D = new Vector3D();
		var best:CollisionHit3D = null;
		var limit:Float = 1;
		var blocker:Float = Math.POSITIVE_INFINITY;
		var tangentEpsilon:Float = 1e-10 * length;
		for (value in _entries) {
			if (!accepts(value, mask, includeTriggers)) continue;
			var box:Bounds3D = value.getWorldBounds();
			if (Math.abs(middleX - box.x) > halfX + box.halfX || Math.abs(middleY - box.y) > halfY + box.halfY
				|| Math.abs(middleZ - box.z) > halfZ + box.halfZ) continue;
			// 高度场不一定凸，沿当前最近面的法线推进可能越过另一座山脊。
			if (value is TerrainCollider3D) {
				var terrain:TerrainCollider3D = cast value;
				var hit:CollisionHit3D = terrain.sweep(center, radius, height, displacement, length, skin, limit);
				if (hit != null) {
					if (minNormalY > 0 && (hit.conservative || hit.normal.y <= 1e-8 || hit.surfaceNormal.y < minNormalY))
						blocker = Math.min(blocker, hit.fraction);
					else if (best == null || hit.fraction < limit) {
						best = hit;
						limit = hit.fraction;
					}
				}
				continue;
			}
			var fraction:Float = 0;
			position.copyFrom(center);
			for (iteration in 0...64) {
				var sample:CollisionSample3D = value.sampleCapsule(position, radius, height);
				var closing:Float = -sample.normal.dotProduct(displacement);
				var overlap:Bool = fraction == 0 && sample.separation < -1e-8;
				var touching:Bool = sample.separation <= skin + 1e-8 && (closing > tangentEpsilon || length == 0);
				if (!overlap && !touching && closing <= tangentEpsilon) break;
				var conservative:Bool = !overlap && !touching && iteration == 63;
				if (overlap || touching || conservative) {
					var surface:Vector3D = sample.surfaceNormal == null ? sample.normal : sample.surfaceNormal;
					if (minNormalY > 0 && (conservative || sample.normal.y <= 1e-8 || surface.y < minNormalY)) {
						blocker = Math.min(blocker, fraction);
					} else if (best == null || fraction < limit) {
						best = new CollisionHit3D(value, sample.point, sample.normal, length * fraction, fraction, Math.max(0, -sample.separation),
							conservative, surface);
						limit = fraction;
					}
					break;
				}
				fraction += (sample.separation - skin) / closing;
				if (fraction > limit) break;
				position.setTo(center.x + displacement.x * fraction, center.y + displacement.y * fraction, center.z + displacement.z * fraction);
			}
		}
		// 支撑面被更近的实体挡住时，不能把角色吸附到实体后方。
		return blocker < limit ? null : best;
	}

	/** 射线会同时受 Ray3D.maxDistance 和可选的查询距离限制。 */
	public function raycast(ray:Ray3D, ?maxDistance:Float, mask:Int = -1, includeTriggers:Bool = false):CollisionHit3D {
		checkAlive();
		if (ray == null) throw "碰撞射线不能为空";
		var limit:Float = maxDistance == null ? ray.maxDistance : Math.min(ray.maxDistance, maxDistance);
		if (!(limit >= 0)) throw "射线距离无效";
		var best:CollisionHit3D = null;
		for (value in _entries) {
			if (!accepts(value, mask, includeTriggers) || !ray.intersectsBounds(value.getWorldBounds(), limit)) continue;
			var hit:CollisionHit3D = value.raycast(ray, limit);
			if (hit != null && (best == null || hit.distance < limit)) {
				best = hit;
				limit = hit.distance;
			}
		}
		return best;
	}
}
