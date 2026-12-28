package hx.collision3d;

import hx.display3d.Terrain3D;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

/** 借用整片地形的已提交表面。允许世界平移，不随地形的可见性或渲染裁剪改变。 */
@:allow(hx.collision3d.CollisionWorld3D)
class TerrainCollider3D extends Collider3D {
	#if (hxmaker_3d_profile && hxmaker_terrain_profile)
	/** 专项构建累计访问的候选格，包含不同查询对同一格的重复访问。 */
	public static var candidateCells:Int = 0;
	#end
	public var terrain(default, null):Terrain3D;

	private var _matrix:Matrix3D = new Matrix3D();
	@:allow(hx.navigation3d.NavTerrain3D)
	private var _origin:Vector3D = new Vector3D();
	private var _bounds:Bounds3D;
	private var _ranges:Array<Float>;
	private var _revision:Int = -1;
	private var _worldVersion:Int = -1;
	private var _query:TerrainQuery3D = new TerrainQuery3D();

	public function new(terrain:Terrain3D) {
		super(terrain);
		if (terrain == null) throw "地形碰撞需要有效的地形节点";
		this.terrain = terrain;
		validate();
		_ranges = terrain.retainHeightRanges();
	}

	override public function validate():Void {
		super.validate();
		if (node != terrain) throw "地形碰撞代理不能更换绑定节点";
		terrain.copyWorldTo(_matrix);
		var m:Array<Float> = _matrix.rawData;
		if (_worldVersion != terrain.worldVersion) {
			if (m[0] != 1 || m[5] != 1 || m[10] != 1 || m[15] != 1 || m[1] != 0 || m[2] != 0 || m[3] != 0
				|| m[4] != 0 || m[6] != 0 || m[7] != 0 || m[8] != 0 || m[9] != 0 || m[11] != 0)
				throw "地形碰撞只支持世界平移，请检查地形及父节点的旋转和缩放";
			_worldVersion = terrain.worldVersion;
		}
		_origin.setTo(m[12] + offset.x, m[13] + offset.y, m[14] + offset.z);
		CollisionMath3D.vector(_origin);
	}

	override public function getWorldBounds():Bounds3D {
		validate();
		if (_revision != terrain.revision || _bounds == null || !_query.origin.equals(_origin)) {
			_query.origin.copyFrom(_origin);
			_revision = terrain.revision;
			_bounds = new Bounds3D(_origin.x, _origin.y + _ranges[2], _origin.z,
				_origin.x + terrain.columns * terrain.cellSize, _origin.y + _ranges[3], _origin.z + terrain.rows * terrain.cellSize);
		}
		return _bounds;
	}

	override public function raycast(ray:Ray3D, maxDistance:Float):CollisionHit3D {
		getWorldBounds();
		_query.begin(ray.origin, ray.direction, Math.min(ray.maxDistance, maxDistance), 0, 0, 0);
		_query.traceRay(terrain, _ranges[2], _ranges[3]);
		return _query.hit(this, 1, true);
	}

	override public function sampleCapsule(center:Vector3D, radius:Float, height:Float):CollisionSample3D {
		CollisionMath3D.capsule(center, radius, height);
		getWorldBounds();
		_query.begin(center, null, 0, radius, height, 0);
		_query.nearest(terrain);
		return _query.sample();
	}

	// 世界已刷新包围盒。重叠只需查半径以内，无须搜索远处的最近点。
	private function overlap(center:Vector3D, radius:Float, height:Float):CollisionHit3D {
		_query.begin(center, null, 0, radius, height, 0);
		_query.scan(terrain, 0, radius);
		return _query.separation <= 0 ? _query.hit(this, 0) : null;
	}

	private function sweep(center:Vector3D, radius:Float, height:Float, delta:Vector3D, length:Float, skin:Float, limit:Float):CollisionHit3D {
		_query.begin(center, delta, limit, radius, height, skin, length);
		_query.scan(terrain, 0, radius + skin);
		return _query.hit(this, length);
	}

	/** 导航按批读取同一版地形。复用扫掠工作区，不为每格创建命中快照。 */
	@:allow(hx.navigation3d.NavTerrain3D)
	private function supportHeight(center:Vector3D, down:Vector3D, radius:Float, height:Float, skin:Float, minNormalY:Float):Float {
		_query.begin(center, down, 1, radius, height, skin, -down.y);
		_query.scan(terrain, 0, radius + skin);
		return _query.supportHeight(center.y - height * 0.5, minNormalY);
	}

	override public function dispose():Void {
		if (isDisposed) return;
		super.dispose();
		terrain.releaseHeightRanges();
		terrain = null;
		_ranges = null;
		_bounds = null;
	}
}

/** 每个代理复用一份查询工作区。局部坐标下计算，只有最终命中才生成世界坐标快照。 */
private class TerrainQuery3D {
	public var origin:Vector3D = new Vector3D();
	public var separation(default, null):Float;

	private var _start:Vector3D = new Vector3D();
	private var _delta:Vector3D = new Vector3D();
	private var _radius:Float;
	private var _half:Float;
	private var _skin:Float;
	private var _epsilon:Float;
	private var _limit:Float;
	private var _sweeping:Bool;
	private var _found:Bool;
	private var _conservative:Bool;
	private var _point:Vector3D = new Vector3D();
	private var _normal:Vector3D = new Vector3D();
	private var _surface:Vector3D = new Vector3D();
	private var _face:Vector3D = new Vector3D();
	private var _closest:TerrainContact3D = new TerrainContact3D();

	public function new() {}

	public function begin(center:Vector3D, delta:Vector3D, limit:Float, radius:Float, height:Float, skin:Float, length:Float = 0):Void {
		_start.setTo(center.x - origin.x, center.y - origin.y, center.z - origin.z);
		if (delta == null) _delta.setTo(0, 0, 0);
		else _delta.copyFrom(delta);
		_radius = radius;
		_half = height * 0.5 - radius;
		_skin = skin;
		_epsilon = length * 1e-10;
		_limit = limit;
		_sweeping = delta != null && radius > 0;
		_found = false;
		_conservative = false;
		separation = Math.POSITIVE_INFINITY;
	}

	public function hit(owner:TerrainCollider3D, length:Float, ray:Bool = false):CollisionHit3D {
		if (!_found) return null;
		_point.incrementBy(origin);
		return new CollisionHit3D(owner, _point, _normal, _limit * length, ray ? 0 : _limit,
			Math.max(0, -separation), _conservative, _surface);
	}

	public function sample():CollisionSample3D {
		return {point: _point.add(origin), normal: _normal.clone(), surfaceNormal: _surface.clone(), separation: separation};
	}

	public inline function supportHeight(startY:Float, minNormalY:Float):Float {
		return _found && !_conservative && _normal.y > 1e-8 && _surface.y >= minNormalY
			? startY + _delta.y * _limit : Math.NaN;
	}

	/** 从水平投影所在格取得距离上界，其他更近的表面必在此水平半径内。 */
	public function nearest(terrain:Terrain3D):Void {
		var x:Int = index(_start.x, terrain.cellSize, terrain.columns);
		var z:Int = index(_start.z, terrain.cellSize, terrain.rows);
		cell(terrain, x, z);
		if (separation > -_radius) scan(terrain, 0, separation + _radius);
	}

	/** 先裁至有限的地形盒，竖直射线也不需要人为规定长度上限。 */
	public function traceRay(terrain:Terrain3D, low:Float, high:Float):Void {
		var near:Float = 0, far:Float = _limit;
		for (axis in 0...3) {
			var p:Float = axis == 0 ? _start.x : axis == 1 ? _start.y : _start.z;
			var d:Float = axis == 0 ? _delta.x : axis == 1 ? _delta.y : _delta.z;
			var min:Float = axis == 1 ? low : 0;
			var max:Float = axis == 1 ? high : (axis == 0 ? terrain.columns : terrain.rows) * terrain.cellSize;
			if (d == 0) {
				if (p < min || p > max) return;
			} else {
				var a:Float = (min - p) / d, b:Float = (max - p) / d;
				near = Math.max(near, Math.min(a, b));
				far = Math.min(far, Math.max(a, b));
				if (near > far) return;
			}
		}
		_limit = Math.min(_limit, far + 1e-10);
		scan(terrain, near, 0);
	}

	private static inline function index(value:Float, size:Float, count:Int):Int {
		return value <= 0 ? 0 : value >= count * size ? count - 1 : Std.int(value / size);
	}

	/** 将路径按行裁剪，较长的斜向扫掠也只访问路径两侧的窄带。 */
	public function scan(terrain:Terrain3D, near:Float, padding:Float):Void {
		var size:Float = terrain.cellSize;
		var z0:Float = _start.z + near * _delta.z, z1:Float = _start.z + _limit * _delta.z;
		var first:Int = index(Math.min(z0, z1) - padding, size, terrain.rows);
		var last:Int = index(Math.max(z0, z1) + padding, size, terrain.rows);
		var row:Int = _delta.z < 0 ? last : first;
		var step:Int = _delta.z < 0 ? -1 : 1;
		while (row >= first && row <= last) {
			var enter:Float = near, exit:Float = _limit;
			if (_delta.z != 0) {
				var t0:Float = (row * size - padding - _start.z) / _delta.z;
				var t1:Float = ((row + 1) * size + padding - _start.z) / _delta.z;
				enter = Math.max(near, Math.min(t0, t1));
				if (enter > _limit) break;
				exit = Math.min(exit, Math.max(t0, t1));
			}
			var x0:Float = _start.x + enter * _delta.x, x1:Float = _start.x + exit * _delta.x;
			var left:Float = Math.min(x0, x1) - padding, right:Float = Math.max(x0, x1) + padding;
			if (exit >= enter && right >= 0 && left <= terrain.columns * size) {
				var lo:Int = index(left, size, terrain.columns), hi:Int = index(right, size, terrain.columns);
				var x:Int = _delta.x < 0 ? hi : lo;
				while (x >= lo && x <= hi) {
					cell(terrain, x, row);
					x += _delta.x < 0 ? -1 : 1;
				}
			}
			row += step;
		}
	}

	/** 读取已提交区块，避免复制高度场，也避免在 flush 之前读到未显示的编辑。 */
	private function cell(terrain:Terrain3D, x:Int, z:Int):Void {
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		TerrainCollider3D.candidateCells++;
		#end
		var n:Int = terrain.chunkSize, cx:Int = Std.int(x / n), cz:Int = Std.int(z / n);
		var geometry:hx.geometry3d.Geometry3D = terrain.chunkAt(cx, cz).geometry;
		var stride:Int = (cx + 1 == terrain.chunkColumns ? terrain.columns - cx * n + 1 : n + 1) * 4;
		var i:Int = (z - cz * n) * stride + (x - cx * n) * 4;
		var a:Float = geometry.getValue(i + 1), b:Float = geometry.getValue(i + 5);
		var c:Float = geometry.getValue(i + stride + 1), d:Float = geometry.getValue(i + stride + 5);
		var size:Float = terrain.cellSize;
		triangle(x * size, a, z * size, size, b, c);
		triangle((x + 1) * size, d, (z + 1) * size, -size, c, b);
	}

	// 两个三角形沿同一条对角线划分。第二个以右下角为原点，两个轴同时反向。
	private function triangle(ax:Float, ay:Float, az:Float, size:Float, by:Float, cy:Float):Void {
		_face.setTo((ay - by) / size, 1, (ay - cy) / size);
		_face.normalize();
		var distance:Float = (_start.x - ax) * _face.x + (_start.y - ay) * _face.y + (_start.z - az) * _face.z;
		var closing:Float = -_delta.dotProduct(_face);
		if (_radius == 0) {
			if (closing == 0) return;
			var time:Float = distance / closing;
			if (time < 0 || time > _limit || (_found && time == _limit) || !Math.isFinite(time)) return;
			var x:Float = _start.x + time * _delta.x, z:Float = _start.z + time * _delta.z;
			if (!TerrainContact3D.contains(x - ax, z - az, size)) return;
			_found = true;
			_limit = time;
			_point.setTo(x, _start.y + _delta.y * time, z);
			_normal.copyFrom(_face);
			_surface.copyFrom(_face);
			separation = 0;
			return;
		}

		// 与无限平面保持间距的平行移动不会撞上共面三角形的内部接缝。
		var gap:Float = distance - _half * _face.y - _radius;
		if (_sweeping && (gap - Math.max(0, closing * _limit) > _skin + 1e-8
			|| (gap >= -1e-10 && closing <= _epsilon && _epsilon > 0))) return;
		if (!_sweeping && gap > separation) return;

		var fraction:Float = 0;
		for (iteration in 0...64) {
			_closest.compute(_start.x + fraction * _delta.x, _start.y + fraction * _delta.y, _start.z + fraction * _delta.z,
				_half, ax, ay, az, size, by, cy, _face, distance - fraction * closing);
			var gapNow:Float = _closest.distance - _radius;
			var conservative:Bool = false;
			if (_sweeping) {
				var approach:Float = -_closest.normal.dotProduct(_delta);
				if (!(fraction == 0 && gapNow < -1e-8) && _epsilon > 0 && approach <= _epsilon) return;
				if (gapNow > _skin + 1e-8) {
					if (approach <= 0) return;
					if (iteration < 63) {
						fraction += (gapNow - _skin) / approach;
						if (fraction > _limit) return;
						continue;
					}
					conservative = true;
				}
			}
			if (_found && fraction == _limit && (gapNow > separation + 1e-10
				|| (Math.abs(gapNow - separation) <= 1e-10 && _face.y <= _surface.y))) return;
			_found = true;
			_limit = fraction;
			separation = gapNow;
			_conservative = conservative;
			_point.copyFrom(_closest.point);
			_normal.copyFrom(_closest.normal);
			_surface.copyFrom(_face);
			return;
		}
	}
}

/** 竖直线段与高度场三角形的最近点。按面、边、顶点求解，内层循环不创建向量。 */
private class TerrainContact3D {
	public var point:Vector3D = new Vector3D();
	public var normal:Vector3D = new Vector3D();
	public var distance:Float;
	private var _bestSquared:Float;

	public function new() {}

	public static inline function contains(dx:Float, dz:Float, size:Float):Bool {
		var u:Float = dx / size, v:Float = dz / size;
		return u >= -1e-10 && v >= -1e-10 && u + v <= 1 + 1e-10;
	}

	public function compute(x:Float, y:Float, z:Float, half:Float, ax:Float, ay:Float, az:Float, size:Float, by:Float, cy:Float,
			face:Vector3D, plane:Float):Void {
		var low:Float = y - half, high:Float = y + half;
		var bottom:Float = plane - half * face.y, top:Float = plane + half * face.y;
		if (bottom <= 0 && top >= 0) {
			if (contains(x - ax, z - az, size)) {
				// 编辑后中心线贯穿地面时，优先向上恢复，避免将角色推出到地面下方。
				point.setTo(x, y - plane / face.y, z);
				distance = bottom / face.y;
				normal.setTo(0, 1, 0);
				return;
			}
		} else {
			var signed:Float = bottom > 0 ? bottom : top;
			var px:Float = x - signed * face.x, pz:Float = z - signed * face.z;
			if (contains(px - ax, pz - az, size)) {
				point.setTo(px, (bottom > 0 ? low : high) - signed * face.y, pz);
				distance = Math.abs(signed);
				normal.copyFrom(face);
				if (signed < 0) normal.scaleBy(-1);
				return;
			}
		}
		_bestSquared = Math.POSITIVE_INFINITY;
		edge(x, low, high, z, ax, ay, az, size, by - ay, 0);
		edge(x, low, high, z, ax, ay, az, 0, cy - ay, size);
		edge(x, low, high, z, ax + size, by, az, -size, cy - by, size);
		distance = Math.sqrt(_bestSquared);
		if (distance > 1e-12) normal.scaleBy(1 / distance);
		else normal.copyFrom(face);
	}

	/** 先投影到边的水平分量，超出胶囊轴线高度时改用对应端点投影。 */
	private function edge(x:Float, low:Float, high:Float, z:Float, ax:Float, ay:Float, az:Float, dx:Float, dy:Float, dz:Float):Void {
		var dot:Float = (x - ax) * dx + (z - az) * dz;
		var lengthXZ:Float = dx * dx + dz * dz;
		var t:Float = CollisionMath3D.clamp(dot / lengthXZ, 0, 1);
		var py:Float = ay + dy * t;
		if (py < low || py > high) {
			t = CollisionMath3D.clamp((dot + ((py < low ? low : high) - ay) * dy) / (lengthXZ + dy * dy), 0, 1);
			py = ay + dy * t;
		}
		var px:Float = ax + dx * t, pz:Float = az + dz * t;
		var nx:Float = x - px, ny:Float = CollisionMath3D.clamp(py, low, high) - py, nz:Float = z - pz;
		var squared:Float = nx * nx + ny * ny + nz * nz;
		if (squared >= _bestSquared) return;
		_bestSquared = squared;
		point.setTo(px, py, pz);
		normal.setTo(nx, ny, nz);
	}
}
