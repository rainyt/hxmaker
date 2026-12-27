package hx.navigation3d;

import hx.geom.Vector3D;

/** 任意三维路点组成的有向图。项目负责保证每条通路适合角色尺寸和运动能力。 */
@:allow(hx.navigation3d.NavEdge3D)
class NavGraph3D extends NavMap3D {
	public var edges(get, never):Array<NavEdge3D>;
	private var _links:Array<NavEdge3D> = [];
	private var _scale:Float = 1;
	private var _dirtyCosts:Bool = false;

	public function new() {
		super();
	}

	private function get_edges():Array<NavEdge3D> return _links.copy();

	private function requireNode(node:NavNode3D):Void {
		if (node == null || node.graph != this) throw "导航节点不属于当前图";
	}

	private static function checkCost(value:Null<Float>):Void {
		if (value != null && (!Math.isFinite(value) || value < 0)) throw "导航成本必须为非负有限数值";
	}

	private function invalidateCosts():Void {
		_dirtyCosts = true;
		touch();
	}

	public function addNode(position:Vector3D, name:String = null):NavNode3D {
		alive();
		NavMap3D.vector(position);
		var node:NavNode3D = createNode(position, name);
		node._outgoing = [];
		touch();
		return node;
	}

	public function moveNode(node:NavNode3D, position:Vector3D):Void {
		alive();
		requireNode(node);
		NavMap3D.vector(position);
		if (node._point.equals(position)) return;
		node._point.copyFrom(position);
		invalidateCosts();
	}

	/** 移除节点及关联边。编号在整个图的生命周期内不会复用。 */
	public function removeNode(node:NavNode3D):Void {
		alive();
		if (node == null || node.graph != this) return;
		var count:Int = 0;
		for (edge in _links) {
			if (edge.from == node || edge.to == node) {
				if (edge.from != node) edge.from._outgoing.remove(edge);
				edge.detach();
			} else _links[count++] = edge;
		}
		_links.resize(count);
		_nodes.remove(node);
		node.detach();
		invalidateCosts();
	}

	/** 已存在同向边时返回原边。未指定成本时以两节点的三维距离计费。 */
	public function connect(from:NavNode3D, to:NavNode3D, cost:Null<Float> = null):NavEdge3D {
		alive();
		requireNode(from);
		requireNode(to);
		checkCost(cost);
		for (edge in from._outgoing) if (edge.to == to) return edge;
		var edge:NavEdge3D = new NavEdge3D(this, from, to, cost);
		from._outgoing.push(edge);
		_links.push(edge);
		if (cost != null) _dirtyCosts = true;
		touch();
		return edge;
	}

	public function connectBoth(a:NavNode3D, b:NavNode3D, cost:Null<Float> = null):Array<NavEdge3D> {
		return [connect(a, b, cost), connect(b, a, cost)];
	}

	public function disconnect(edge:NavEdge3D):Void {
		alive();
		if (edge == null || edge.graph != this) return;
		_links.remove(edge);
		edge.from._outgoing.remove(edge);
		if (edge.cost != null) _dirtyCosts = true;
		edge.detach();
		touch();
	}

	override private function expand(node:NavNode3D):Void {
		for (edge in node._outgoing)
			if (edge.enabled && edge.to.enabled) offer(node, edge.to, node._score + edge.getCost());
	}

	override private function estimate(node:NavNode3D):Float {
		// 缩放欧氏下界，零成本通路可退化为 Dijkstra。启停边不会改变全图下界。
		if (_dirtyCosts) {
			_scale = 1;
			for (edge in _links) {
				if (edge.cost == null) continue;
				var length:Float = edge.from.distanceTo(edge.to);
				if (length > 0) _scale = Math.min(_scale, edge.cost / length);
			}
			_dirtyCosts = false;
		}
		return _scale == 0 ? 0 : node.distanceTo(_goal) * _scale;
	}

	override private function detachNodes():Void {
		for (edge in _links) edge.detach();
		_links.resize(0);
		_scale = 1;
		_dirtyCosts = false;
		super.detachNodes();
	}

	public function clear():Void {
		alive();
		detachNodes();
	}
}
