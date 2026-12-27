package hx.navigation3d;

import hx.geom.Vector3D;

/** XZ 平面上的规则网格。相邻关系在搜索时按编号计算，每格只保存一个节点。 */
class NavGrid3D extends NavMap3D {
	public var columns(default, null):Int;
	public var rows(default, null):Int;
	public var cellSize(default, null):Float;
	public var diagonal(get, set):Bool;

	private var _origin:Vector3D;
	private var _diagonal:Bool;
	private var _diagonalCost:Float;

	/** origin 是第一个格子的世界中心，列沿 +X，行沿 +Z。 */
	public function new(columns:Int, rows:Int, cellSize:Float = 1, origin:Vector3D = null, diagonal:Bool = true) {
		super();
		if (columns <= 0 || rows <= 0 || columns * 1.0 * rows > 0x7fffffff || !(cellSize > 0 && Math.isFinite(cellSize)))
			throw "导航网格尺寸无效";
		_origin = origin == null ? new Vector3D() : origin.clone();
		NavMap3D.vector(_origin);
		if (!Math.isFinite(_origin.x + (columns - 1) * cellSize) || !Math.isFinite(_origin.z + (rows - 1) * cellSize))
			throw "导航网格坐标超出有限范围";
		this.columns = columns;
		this.rows = rows;
		this.cellSize = cellSize;
		_diagonalCost = cellSize * Math.sqrt(2);
		_diagonal = diagonal;
		var point:Vector3D = _origin.clone();
		for (row in 0...rows) {
			point.z = _origin.z + row * cellSize;
			for (column in 0...columns) {
				point.x = _origin.x + column * cellSize;
				createNode(point, null);
			}
		}
	}

	private inline function get_diagonal():Bool return _diagonal;

	private function set_diagonal(value:Bool):Bool {
		alive();
		if (_diagonal != value) touch();
		return _diagonal = value;
	}

	/** 越界返回 null。封锁格仍可寻址，以便重新打开或显示目标失效的原因。 */
	public inline function cell(column:Int, row:Int):NavNode3D {
		alive();
		if (column < 0 || row < 0 || column >= columns || row >= rows) return null;
		return _nodes[row * columns + column];
	}

	/** 按世界坐标查询所在格，边界取左闭右开。 */
	public function cellAt(x:Float, z:Float):NavNode3D {
		alive();
		var column:Float = (x - _origin.x) / cellSize + 0.5;
		var row:Float = (z - _origin.z) / cellSize + 0.5;
		if (!(column >= 0 && column < columns && row >= 0 && row < rows)) return null;
		return _nodes[Std.int(row) * columns + Std.int(column)];
	}

	public function setBlocked(column:Int, row:Int, blocked:Bool):Void {
		var node:NavNode3D = cell(column, row);
		if (node == null) throw "导航格超出网格范围";
		node.enabled = !blocked;
	}

	override public function nearest(position:Vector3D, maxDistance:Float, filter:NavNode3D->Bool = null):NavNode3D {
		checkNearest(position, maxDistance);
		if (Math.abs(position.y - _origin.y) > maxDistance) return null;
		var x:Float = (position.x - _origin.x) / cellSize;
		var z:Float = (position.z - _origin.z) / cellSize;
		var radius:Float = maxDistance / cellSize;
		if (x + radius <= -1 || z + radius <= -1 || x - radius >= columns || z - radius >= rows) return null;
		var left:Int = Math.floor(Math.max(0, x - radius));
		var right:Int = Math.ceil(Math.min(columns - 1, x + radius));
		var first:Int = Math.floor(Math.max(0, z - radius));
		var last:Int = Math.ceil(Math.min(rows - 1, z + radius));
		return nearestInRows(position, maxDistance, filter, first * columns + left, right - left + 1, columns, last - first + 1);
	}

	override private function estimate(node:NavNode3D):Float {
		var dx:Int = node.id % columns - _goal.id % columns;
		var dz:Int = Std.int(node.id / columns) - Std.int(_goal.id / columns);
		if (dx < 0) dx = -dx;
		if (dz < 0) dz = -dz;
		if (!diagonal) return (dx + dz) * cellSize;
		return Math.abs(dx - dz) * cellSize + Math.min(dx, dz) * _diagonalCost;
	}

	override private function expand(node:NavNode3D):Void {
		var id:Int = node.id, column:Int = id % columns;
		var left:Bool = column > 0 && _nodes[id - 1].enabled;
		var right:Bool = column + 1 < columns && _nodes[id + 1].enabled;
		var up:Bool = id >= columns && _nodes[id - columns].enabled;
		var down:Bool = id + columns < _nodes.length && _nodes[id + columns].enabled;
		var straight:Float = node._score + cellSize;
		if (left) offer(node, _nodes[id - 1], straight);
		if (right) offer(node, _nodes[id + 1], straight);
		if (up) offer(node, _nodes[id - columns], straight);
		if (down) offer(node, _nodes[id + columns], straight);
		if (!diagonal) return;
		// 斜向移动必须同时通过两侧正交格，禁止从墙角挤过。
		var slant:Float = node._score + _diagonalCost;
		if (left && up && _nodes[id - columns - 1].enabled) offer(node, _nodes[id - columns - 1], slant);
		if (right && up && _nodes[id - columns + 1].enabled) offer(node, _nodes[id - columns + 1], slant);
		if (left && down && _nodes[id + columns - 1].enabled) offer(node, _nodes[id + columns - 1], slant);
		if (right && down && _nodes[id + columns + 1].enabled) offer(node, _nodes[id + columns + 1], slant);
	}
}
