package hx.navigation3d;

import hx.geom.Vector3D;

/** 路点图与规则网格共用的同步 A* 查询。坐标表示世界脚底位置。 */
@:allow(hx.navigation3d)
class NavMap3D {
	public var isDisposed(default, null):Bool = false;
	public var revision(get, never):Int;
	public var nodes(get, never):Array<NavNode3D>;

	private var _version:NavVersion3D = {value: 0};
	private var _nodes:Array<NavNode3D> = [];
	private var _nextId:Int = 0;
	private var _heap:Array<NavNode3D> = [];
	private var _touched:Array<NavNode3D> = [];
	private var _goal:NavNode3D;

	private function new() {}

	private inline function get_revision():Int return _version.value;
	private function get_nodes():Array<NavNode3D> return _nodes.copy();
	private inline function touch():Void _version.value++;

	private inline function alive():Void {
		if (isDisposed) throw "导航图已经销毁";
	}

	private static function vector(value:Vector3D):Void {
		if (value == null || !Math.isFinite(value.x) || !Math.isFinite(value.y) || !Math.isFinite(value.z))
			throw "导航位置必须是有限三维坐标";
	}

	private function createNode(position:Vector3D, name:String):NavNode3D {
		var node:NavNode3D = new NavNode3D(this, _nextId++, position, name);
		_nodes.push(node);
		return node;
	}

	private inline function accepts(node:NavNode3D):Bool {
		return node != null && node.graph == this && node.enabled;
	}

	/** 按三维距离选取可接入的启用节点。过滤器应只作判定，不修改图。 */
	public function nearest(position:Vector3D, maxDistance:Float, filter:NavNode3D->Bool = null):NavNode3D {
		checkNearest(position, maxDistance);
		return nearestInRows(position, maxDistance, filter, 0, _nodes.length, _nodes.length, 1);
	}

	private function checkNearest(position:Vector3D, maxDistance:Float):Void {
		alive();
		vector(position);
		if (!Math.isFinite(maxDistance) || maxDistance < 0) throw "接入距离必须非负有限";
	}

	private function nearestInRows(position:Vector3D, maxDistance:Float, filter:NavNode3D->Bool, offset:Int, count:Int,
			stride:Int, rows:Int):NavNode3D {
		var best:NavNode3D = null;
		var limit:Float = maxDistance * maxDistance;
		for (row in 0...rows) {
			for (i in offset...(offset + count)) {
				var node:NavNode3D = _nodes[i];
				if (!node.enabled) continue;
				var point:Vector3D = node._point;
				var dx:Float = point.x - position.x, dy:Float = point.y - position.y, dz:Float = point.z - position.z;
				var distance:Float = dx * dx + dy * dy + dz * dz;
				if (distance > limit || (distance == limit && best != null)) continue;
				if (filter != null && !filter(node)) continue;
				best = node;
				limit = distance;
			}
			offset += stride;
		}
		return best;
	}

	/** 最短路径包含起终点。预算只计真正展开的节点，起点与终点相同也需一次展开。 */
	public function findPath(start:NavNode3D, goal:NavNode3D, maxVisited:Int = 4096):NavPath3D {
		alive();
		if (maxVisited < 1) throw "搜索预算必须为正整数";
		if (!accepts(start)) return failure(INVALID_START, 0);
		if (!accepts(goal)) return failure(INVALID_GOAL, 0);
		_goal = goal;
		try {
			var path:NavPath3D = search(start, maxVisited);
			resetSearch();
			return path;
		} catch (error:Dynamic) {
			resetSearch();
			throw error;
		}
	}

	private function search(start:NavNode3D, maxVisited:Int):NavPath3D {
		var visited:Int = 0;
		offer(null, start, 0);
		while (_heap.length > 0) {
			if (visited >= maxVisited) return failure(SEARCH_LIMIT, visited);
			var node:NavNode3D = pop();
			visited++;
			if (node == _goal) {
				var route:Array<NavNode3D> = [];
				var current:NavNode3D = node;
				while (current != null) {
					route.push(current);
					current = current._parent;
				}
				route.reverse();
				return new NavPath3D(FOUND, _version, visited, node._score, route);
			}
			expand(node);
		}
		return failure(UNREACHABLE, visited);
	}

	private function failure(status:NavPathStatus3D, visited:Int):NavPath3D {
		return new NavPath3D(status, _version, visited, Math.POSITIVE_INFINITY, []);
	}

	private function resetSearch():Void {
		for (node in _touched) {
			node._parent = null;
			node._score = Math.POSITIVE_INFINITY;
			node._heapIndex = -1;
		}
		_touched.resize(0);
		_heap.resize(0);
		_goal = null;
	}

	private function expand(node:NavNode3D):Void {
		throw "导航图需要提供相邻节点";
	}

	private function estimate(node:NavNode3D):Float return 0;

	/** 二叉最小堆，每个候选仅占一个位置。找到更短路线时原地上浮。 */
	private function offer(parent:NavNode3D, node:NavNode3D, score:Float):Void {
		if (!Math.isFinite(score)) throw "导航累计成本超出有限范围";
		if (score >= node._score) return;
		var priority:Float = score + estimate(node);
		if (!Math.isFinite(priority)) throw "导航估计成本超出有限范围";
		if (node._score == Math.POSITIVE_INFINITY) _touched.push(node);
		node._score = score;
		node._priority = priority;
		node._parent = parent;
		var index:Int = node._heapIndex;
		if (index < 0) {
			index = _heap.length;
			_heap.push(node);
		}
		while (index > 0) {
			var above:Int = (index - 1) >> 1;
			if (!before(node, _heap[above])) break;
			place(index, _heap[above]);
			index = above;
		}
		place(index, node);
	}

	private inline function before(a:NavNode3D, b:NavNode3D):Bool {
		if (a._priority != b._priority) return a._priority < b._priority;
		if (a._score != b._score) return a._score > b._score;
		return a.id < b.id;
	}

	private inline function place(index:Int, node:NavNode3D):Void {
		_heap[index] = node;
		node._heapIndex = index;
	}

	private function pop():NavNode3D {
		var first:NavNode3D = _heap[0], last:NavNode3D = _heap.pop();
		first._heapIndex = -1;
		if (_heap.length > 0) {
			var index:Int = 0;
			while (index * 2 + 1 < _heap.length) {
				var child:Int = index * 2 + 1;
				if (child + 1 < _heap.length && before(_heap[child + 1], _heap[child])) child++;
				if (!before(_heap[child], last)) break;
				place(index, _heap[child]);
				index = child;
			}
			place(index, last);
		}
		return first;
	}

	private function detachNodes():Void {
		for (node in _nodes) node.detach();
		_nodes.resize(0);
		touch();
	}

	public function dispose():Void {
		if (isDisposed) return;
		detachNodes();
		isDisposed = true;
	}
}

/** 路径仅保留版本引用，使历史快照不会延长整张图的生命周期。 */
typedef NavVersion3D = {
	var value:Int;
}
