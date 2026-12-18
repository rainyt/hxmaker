package hx.geom;

/** 世界射线。方向在构造时归一化，距离上限按世界单位计算。 */
class Ray3D {
	/** 公开副本，避免外部改变射线的单位长度。 */
	public var origin(get, never):Vector3D;
	public var direction(get, never):Vector3D;
	@:allow(hx.render3d.Raycaster3D) private var _origin:Vector3D;
	@:allow(hx.render3d.Raycaster3D) private var _direction:Vector3D;
	public var maxDistance(default, null):Float;

	public function new(origin:Vector3D, direction:Vector3D, ?maxDistance:Float) {
		if (origin == null || direction == null || !Math.isFinite(origin.x) || !Math.isFinite(origin.y) || !Math.isFinite(origin.z))
			throw "射线起点或方向无效";
		_origin = origin.clone();
		_direction = direction.clone();
		var length:Float = _direction.normalize();
		if (!(length > 0 && Math.isFinite(length))) throw "射线方向必须非零且有限";
		this.maxDistance = maxDistance == null ? Math.POSITIVE_INFINITY : maxDistance;
		if (!(this.maxDistance >= 0)) throw "射线距离上限无效";
	}

	private inline function get_origin():Vector3D {
		return _origin.clone();
	}

	private inline function get_direction():Vector3D {
		return _direction.clone();
	}

	public function at(distance:Float):Vector3D {
		return new Vector3D(_origin.x + _direction.x * distance, _origin.y + _direction.y * distance, _origin.z + _direction.z * distance);
	}

	/** 按三轴求交区间，平行分量单独处理以避免除零。 */
	public function intersectsBounds(box:Bounds3D, limit:Float):Bool {
		var start:Float = 0;
		var end:Float = Math.min(maxDistance, limit);
		for (axis in 0...3) {
			var delta:Float = axis == 0 ? box.x - _origin.x : axis == 1 ? box.y - _origin.y : box.z - _origin.z;
			var half:Float = axis == 0 ? box.halfX : axis == 1 ? box.halfY : box.halfZ;
			var d:Float = axis == 0 ? _direction.x : axis == 1 ? _direction.y : _direction.z;
			if (d == 0) {
				if (Math.abs(delta) > half) return false;
			} else {
				var a:Float = (delta - half) / d, b:Float = (delta + half) / d;
				start = Math.max(start, Math.min(a, b));
				end = Math.min(end, Math.max(a, b));
				if (start > end) return false;
			}
		}
		return true;
	}
}
