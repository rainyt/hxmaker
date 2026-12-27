package hx.navigation3d;

import hx.geom.Vector3D;

/** 路点由所属图创建并持有；世界位置代表角色脚底，读取位置返回副本。 */
@:allow(hx.navigation3d)
class NavNode3D {
	/** 图内唯一编号；移除节点后不复用。 */
	public var id(default, null):Int;

	/** 项目自定义名称，不要求唯一。 */
	public var name:String;

	/** 所属图；节点被移除或图被销毁后为 null。 */
	public var graph(default, null):NavMap3D;

	/** 世界脚底坐标副本；修改路点请调用图的 moveNode。 */
	public var position(get, never):Vector3D;

	/** 是否参与搜索；切换时增加图版本。 */
	public var enabled(get, set):Bool;

	private var _point:Vector3D;

	// 同步查询期间复用节点上的搜索数据，结束时释放父节点引用。
	private var _parent:NavNode3D;
	private var _score:Float = Math.POSITIVE_INFINITY;
	private var _priority:Float = 0;
	private var _heapIndex:Int = -1;
	private var _outgoing:Array<NavEdge3D>;

	private var _active:Bool = true;

	private function new(graph:NavMap3D, id:Int, position:Vector3D, name:String) {
		this.graph = graph;
		this.id = id;
		this._point = position.clone();
		this.name = name;
	}

	private function get_position():Vector3D {
		return _point.clone();
	}

	private function get_enabled():Bool {
		return _active;
	}

	private function set_enabled(value:Bool):Bool {
		if (graph == null)
			throw "导航节点已经移除";
		if (value != _active) {
			_active = value;
			graph.touch();
		}
		return value;
	}

	private inline function distanceTo(other:NavNode3D):Float {
		var dx:Float = _point.x - other._point.x, dy:Float = _point.y - other._point.y, dz:Float = _point.z - other._point.z;
		return Math.sqrt(dx * dx + dy * dy + dz * dz);
	}

	private function detach():Void {
		_outgoing = null;
		graph = null;
	}
}
