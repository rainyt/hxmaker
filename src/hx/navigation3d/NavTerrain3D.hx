package hx.navigation3d;

import haxe.ds.ObjectMap;
import hx.collision3d.BoxCollider3D;
import hx.collision3d.Collider3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.TerrainCollider3D;
import hx.controls3d.CharacterController3D;
import hx.display3d.MeshChunk3D;
import hx.display3d.Terrain3D;
import hx.geom.Bounds3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;

/** 一个已提交的高度场和一组角色尺寸对应一张导航图。节点始终位于格心，坐标表示世界脚底。 */
class NavTerrain3D extends NavMap3D {
	public var columns(default, null):Int;
	public var rows(default, null):Int;
	public var cellSize(default, null):Float;
	/** 上次同步重新采样的地形格数及重建出边的格数。 */
	public var sampledCells(default, null):Int = 0;
	public var rebuiltCells(default, null):Int = 0;

	private var _ground:TerrainCollider3D;
	private var _controller:CharacterController3D;
	private var _terrain:Terrain3D;
	private var _world:CollisionWorld3D;
	private var _origin:Vector3D = new Vector3D();
	private var _center:Vector3D = new Vector3D();
	private var _down:Vector3D = new Vector3D();
	private var _radius:Float;
	private var _height:Float;
	private var _skin:Float;
	private var _minY:Float;
	private var _step:Float;
	private var _snap:Float;
	private var _grade:Float;
	private var _padding:Float;
	private var _terrainVersion:Int = -1;
	private var _chunkVersions:Array<Int> = [];
	private var _obstacles:ObjectMap<Collider3D, NavObstacle3D> = new ObjectMap();
	private var _boxes:Array<NavObstacle3D> = [];
	private var _removed:Array<Collider3D> = [];

	// 八个方向按行排列，固定编号使路径目标在编辑后仍可复用。
	private static final DX:Array<Int> = [-1, 0, 1, -1, 1, -1, 0, 1];
	private static final DZ:Array<Int> = [-1, -1, -1, 0, 0, 1, 1, 1];
	private var _offsets:Array<Int>;
	private var _links:Array<Int> = [];
	private var _floor:Array<Float> = [];
	private var _walkable:Array<Bool> = [];
	private var _flags:Array<Int> = [];
	private var _pending:Array<Int> = [];
	private var _edges:Array<Int> = [];

	public function new(ground:TerrainCollider3D, controller:CharacterController3D) {
		super();
		if (ground == null || ground.isDisposed || controller == null || controller.isDisposed)
			throw "地形导航需要有效的地形代理和角色控制器";
		_ground = ground;
		_controller = controller;
		_world = controller.world;
		_terrain = ground.terrain;
		columns = _terrain.columns;
		rows = _terrain.rows;
		cellSize = _terrain.cellSize;
		_offsets = [for (i in 0...8) DX[i] + DZ[i] * columns];
		var point:Vector3D = new Vector3D();
		for (id in 0...(columns * rows)) {
			createNode(point, null);
			_links.push(0);
			_floor.push(0);
			_walkable.push(false);
			_flags.push(0);
		}
		sync();
	}

	public inline function cell(column:Int, row:Int):NavNode3D {
		alive();
		if (column < 0 || row < 0 || column >= columns || row >= rows) return null;
		return _nodes[row * columns + column];
	}

	/** 创建与当前角色匹配的跟随器。调用方拥有代理，同一帧只推进一次控制器。 */
	public function createAgent():NavAgent3D {
		alive();
		var agent:NavAgent3D = new NavAgent3D(this, _controller);
		agent.canAttach = canAttach;
		agent.maxAttachDistance = Math.max(cellSize * 2, cellSize + Math.max(_step, _snap) + _skin);
		agent.arrivalRadius = Math.min(agent.arrivalRadius, cellSize * 0.18);
		return agent;
	}

	/** 输入世界坐标。保留被封锁格，便于解除封锁后继续前往同一目标。 */
	public function cellAt(x:Float, z:Float):NavNode3D {
		alive();
		var u:Float = (x - _origin.x) / cellSize, v:Float = (z - _origin.z) / cellSize;
		if (!(u >= 0 && u < columns && v >= 0 && v < rows)) return null;
		return _nodes[Std.int(v) * columns + Std.int(u)];
	}

	override public function nearest(position:Vector3D, maxDistance:Float, filter:NavNode3D->Bool = null):NavNode3D {
		checkNearest(position, maxDistance);
		var x:Float = position.x - _origin.x, z:Float = position.z - _origin.z;
		if (x + maxDistance < 0 || z + maxDistance < 0 || x - maxDistance >= columns * cellSize || z - maxDistance >= rows * cellSize)
			return null;
		var left:Int = index(x - maxDistance, columns), right:Int = index(x + maxDistance, columns);
		var top:Int = index(z - maxDistance, rows), bottom:Int = index(z + maxDistance, rows);
		return nearestInRows(position, maxDistance, filter, top * columns + left, right - left + 1, columns, bottom - top + 1);
	}

	private inline function index(value:Float, count:Int):Int {
		return value <= 0 ? 0 : value >= count * cellSize ? count - 1 : Std.int(value / cellSize);
	}

	/** 复用图上的通行限制接入相邻路点，避免从障碍一侧直接接入另一侧。 */
	public function canAttach(position:Vector3D, target:NavNode3D):Bool {
		var start:NavNode3D = cellAt(position.x, position.z);
		if (start == null || !start.enabled || target == null || target.graph != this || !target.enabled) return false;
		if (Math.abs(start._point.y - position.y) > Math.max(_snap, _step) + _grade * cellSize * 0.71 + _skin) return false;
		if (start == target) return true;
		var mask:Int = _links[start.id];
		for (i in 0...8) if ((mask & (1 << i)) != 0 && start.id + _offsets[i] == target.id) return true;
		return false;
	}

	/** 在所有地形提交、碰撞修改之后及寻路之前调用。返回本批次检查的格子数。 */
	public function sync():Int {
		alive();
		if (_controller.isDisposed || _world.isDisposed || _ground.world != _world || !_ground.enabled || _ground.isTrigger
			|| (_controller.collisionMask & _ground.layer) == 0) throw "地形代理必须是角色碰撞世界内可行走的实体";
		var bounds:Bounds3D = _ground.getWorldBounds();
		var x:Float = _ground._origin.x, z:Float = _ground._origin.z, y:Float = _ground._origin.y;
		var full:Bool = _terrainVersion < 0 || x != _origin.x || z != _origin.z || y != _origin.y
			|| _radius != _controller.radius || _height != _controller.height || _skin != _controller.skinWidth
			|| _minY != _controller.minGroundNormalY || _step != _controller.stepOffset || _snap != _controller.groundSnapDistance;
		sampledCells = rebuiltCells = 0;
		if (full) {
			_controller.validate();
			_origin.setTo(x, y, z);
			_radius = _controller.radius;
			_height = _controller.height;
			_skin = _controller.skinWidth;
			_minY = _controller.minGroundNormalY;
			_step = _controller.stepOffset;
			_snap = _controller.groundSnapDistance;
			_grade = Math.sqrt(Math.max(0, 1 / (_minY * _minY) - 1));
			_padding = _radius + _skin + cellSize * 0.5;
			mark(0, 0, columns - 1, rows - 1, 3);
		}
		if (full || _terrainVersion != _terrain.revision) {
			var margin:Int = Math.ceil((_radius + _skin) / cellSize);
			var size:Int = _terrain.chunkSize;
			for (row in 0..._terrain.chunkRows) for (column in 0..._terrain.chunkColumns) {
				var chunk:MeshChunk3D = _terrain.chunkAt(column, row);
				var id:Int = row * _terrain.chunkColumns + column;
				if (!full && _chunkVersions[id] != chunk.revision)
					mark(column * size - margin, row * size - margin, (column + 1) * size - 1 + margin, (row + 1) * size - 1 + margin, 3);
				_chunkVersions[id] = chunk.revision;
			}
			_terrainVersion = _terrain.revision;
		}
		collectObstacles();
		var count:Int = _pending.length;
		if (count == 0) return 0;
		_center.y = bounds.y + bounds.halfY + _height * 0.5 + 2 * _skin;
		_down.y = -(2 * bounds.halfY + 4 * _skin);
		var changed:Bool = false;
		for (id in _pending) {
			var col:Int = id % columns, row:Int = Std.int(id / columns);
			if ((_flags[id] & 2) != 0) sample(id, col, row);
			if (refreshNode(id, col, row)) changed = true;
			// 邻格的斜向通行还依赖两侧正交格。先更新所有节点，再统一计算出边。
			for (j in (row > 0 ? row - 1 : 0)...(row + 2 > rows ? rows : row + 2))
				for (i in (col > 0 ? col - 1 : 0)...(col + 2 > columns ? columns : col + 2)) {
					var other:Int = j * columns + i;
					if ((_flags[other] & 4) == 0) {
						_edges.push(other);
						_flags[other] |= 4;
					}
				}
		}
		rebuiltCells = _edges.length;
		for (id in _edges) {
			_flags[id] = 0;
			var mask:Int = links(id);
			if (_links[id] != mask) {
				_links[id] = mask;
				changed = true;
			}
		}
		_pending.resize(0);
		_edges.resize(0);
		if (changed) touch();
		return count;
	}

	private function mark(left:Int, top:Int, right:Int, bottom:Int, flags:Int):Void {
		if (left < 0) left = 0;
		if (top < 0) top = 0;
		if (right >= columns) right = columns - 1;
		if (bottom >= rows) bottom = rows - 1;
		for (row in top...(bottom + 1)) for (col in left...(right + 1)) {
			var id:Int = row * columns + col;
			if (_flags[id] == 0) _pending.push(id);
			_flags[id] |= flags;
		}
	}

	private function markBox(box:NavObstacle3D):Void {
		var x:Float = box.x - _origin.x, z:Float = box.z - _origin.z;
		var w:Float = box.halfX + _padding, d:Float = box.halfZ + _padding;
		if (x + w < 0 || z + d < 0 || x - w > columns * cellSize || z - d > rows * cellSize) return;
		mark(index(x - w, columns), index(z - d, rows), index(x + w, columns), index(z + d, rows), 1);
	}

	private inline function obstacle(value:Collider3D):Bool {
		return value != _ground && value.enabled && !value.isTrigger && (value.layer & _controller.collisionMask) != 0;
	}

	/** 记录旧、新占用范围。重叠障碍统一按当前世界判定，移除其中一个不会打开另一个占用的格子。 */
	private function collectObstacles():Void {
		for (value in _obstacles.keys()) {
			if (value.world != _world || !obstacle(value)) _removed.push(value);
		}
		for (value in _removed) {
			markBox(_obstacles.get(value));
			_obstacles.remove(value);
		}
		_removed.resize(0);
		_boxes.resize(0);
		for (value in _world._entries) {
			if (!obstacle(value)) continue;
			var old:NavObstacle3D = _obstacles.get(value), box:Bounds3D = value.getWorldBounds();
			if (old != null && old.x == box.x && old.y == box.y && old.z == box.z && old.halfX == box.halfX
				&& old.halfY == box.halfY && old.halfZ == box.halfZ) {
				_boxes.push(old);
				continue;
			}
			if (old != null) markBox(old);
			var next:NavObstacle3D = {x: box.x, y: box.y, z: box.z, halfX: box.halfX, halfY: box.halfY, halfZ: box.halfZ, step: (value is BoxCollider3D)};
			markBox(next);
			_obstacles.set(value, next);
			_boxes.push(next);
		}
	}

	private function sample(id:Int, col:Int, row:Int):Void {
		sampledCells++;
		// 与碰撞同读已提交的两片三角形。任一半格过陡时保守封锁，避免跨过窄山脊。
		var size:Int = _terrain.chunkSize;
		var cx:Int = Std.int(col / size), cz:Int = Std.int(row / size);
		var geometry:Geometry3D = _terrain.chunkAt(cx, cz).geometry;
		var stride:Int = (cx + 1 == _terrain.chunkColumns ? columns - cx * size + 1 : size + 1) * 4;
		var i:Int = (row - cz * size) * stride + (col - cx * size) * 4 + 1;
		var a:Float = geometry.getValue(i), b:Float = geometry.getValue(i + 4);
		var c:Float = geometry.getValue(i + stride), d:Float = geometry.getValue(i + stride + 4);
		var limit:Float = _grade * cellSize;
		var valid:Bool = (b - a) * (b - a) + (c - a) * (c - a) <= limit * limit + 1e-12
			&& (b - d) * (b - d) + (c - d) * (c - d) <= limit * limit + 1e-12;
		_center.x = _origin.x + (col + 0.5) * cellSize;
		_center.z = _origin.z + (row + 0.5) * cellSize;
		var height:Float = valid ? _ground.supportHeight(_center, _down, _radius, _height, _skin, _minY) : Math.NaN;
		_walkable[id] = Math.isFinite(height);
		_floor[id] = _walkable[id] ? height : _origin.y + (b + c) * 0.5;
	}

	private function refreshNode(id:Int, col:Int, row:Int):Bool {
		var x:Float = _origin.x + (col + 0.5) * cellSize, z:Float = _origin.z + (row + 0.5) * cellSize;
		var floor:Float = _floor[id], feet:Float = floor, ceiling:Float = Math.POSITIVE_INFINITY;
		var enabled:Bool = _walkable[id];
		if (enabled) for (box in _boxes) {
			var dx:Float = Math.abs(x - box.x) - box.halfX, dz:Float = Math.abs(z - box.z) - box.halfZ;
			if (dx > _padding || dz > _padding) continue;
			var top:Float = box.y + box.halfY, bottom:Float = box.y - box.halfY;
			if (top <= floor - _skin) continue;
			// 只把落地的低箱体作为台阶。其他代理按世界包围盒检查净空。
			if (_step > 0 && box.step && bottom <= floor && top <= floor + _step) {
				if (dx <= 0 && dz <= 0) feet = Math.max(feet, top + _skin);
			} else ceiling = Math.min(ceiling, bottom);
		}
		if (ceiling < feet + _height + _skin) enabled = false;
		var node:NavNode3D = _nodes[id];
		var point:Vector3D = node._point;
		if (point.x == x && point.z == z && Math.abs(point.y - feet) <= 1e-9 && enabled == node._active) return false;
		point.setTo(x, feet, z);
		node._active = enabled;
		return true;
	}

	private function links(id:Int):Int {
		var from:NavNode3D = _nodes[id];
		if (!from.enabled) return 0;
		var x:Int = id % columns, z:Int = Std.int(id / columns), mask:Int = 0;
		for (i in 0...8) {
			var dx:Int = DX[i], dz:Int = DZ[i];
			if (x + dx < 0 || x + dx >= columns || z + dz < 0 || z + dz >= rows) continue;
			var to:NavNode3D = _nodes[id + _offsets[i]];
			if (!to.enabled) continue;
			var diagonal:Bool = dx != 0 && dz != 0;
			if (diagonal && (!_nodes[id + dx].enabled || !_nodes[id + dz * columns].enabled)) continue;
			var rise:Float = to._point.y - from._point.y;
			var slope:Float = cellSize * _grade * (diagonal ? Math.sqrt(2) : 1);
			if (Math.abs(rise) <= Math.max(slope, rise > 0 ? _step : _snap) + 1e-7) mask |= 1 << i;
		}
		return mask;
	}

	override private function expand(node:NavNode3D):Void {
		var mask:Int = _links[node.id];
		for (i in 0...8) if ((mask & (1 << i)) != 0) {
			var other:NavNode3D = _nodes[node.id + _offsets[i]];
			if (other.enabled) offer(node, other, node._score + node.distanceTo(other));
		}
	}

	override private function estimate(node:NavNode3D):Float return node.distanceTo(_goal);

	override public function dispose():Void {
		if (isDisposed) return;
		super.dispose();
		_ground = null;
		_world = null;
		_controller = null;
		_terrain = null;
		_obstacles.clear();
		_boxes.resize(0);
		_removed.resize(0);
		_chunkVersions.resize(0);
		_links.resize(0);
		_floor.resize(0);
		_walkable.resize(0);
		_flags.resize(0);
		_pending.resize(0);
		_edges.resize(0);
	}
}

private typedef NavObstacle3D = {
	var x:Float;
	var y:Float;
	var z:Float;
	var halfX:Float;
	var halfY:Float;
	var halfZ:Float;
	var step:Bool;
}
