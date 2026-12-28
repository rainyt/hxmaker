package hx.scene3d;

import hx.collision3d.BoxCollider3D;
import hx.collision3d.Collider3D;
import hx.collision3d.CollisionMath3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.RampCollider3D;
import hx.collision3d.TerrainCollider3D;
import hx.display3d.Node3D;
import hx.display3d.Terrain3D;
import hx.geom.Matrix3D;
import hx.geom.Vector3D;
import hx.scene3d.SceneFields3D as Fields;

/** 节点上的交互描述。键在同一节点内唯一，实例绑定世界时才创建碰撞代理。 */
@:allow(hx.scene3d)
class SceneInteraction3D {
	public var node(default, null):Node3D;
	/** 当前实例文件内的节点标识。首次捕获前为空，嵌入场景时由写入器重新定位。 */
	public var nodeId(default, null):String;
	public var key(default, null):String;
	public var kind(default, null):String;
	public var layer(default, null):Int;
	public var isTrigger(default, null):Bool;
	public var enabled(default, set):Bool = true;
	public var offset(get, never):Vector3D;
	public var size(get, never):Vector3D;
	/** 由实例持有的运行时代理。导航标记及未绑定的配置返回空值。 */
	public var collider(default, null):Collider3D;

	private var _size:Vector3D;
	private var _offset:Vector3D;
	private var _matrix:Matrix3D;

	private function new(node:Node3D, key:String, kind:String, size:Vector3D, offset:Vector3D, trigger:Bool, layer:Int) {
		if (node == null || key == null || key == "") throw "交互配置需要节点和非空标识";
		if (layer == 0) throw "交互碰撞层不能为零";
		if (offset != null) CollisionMath3D.vector(offset);
		switch (kind) {
			case "box", "ramp":
				CollisionMath3D.vector(size);
				if (size.x <= 0 || size.y <= 0 || size.z <= 0) throw "交互尺寸必须为正：" + key;
			case "terrain":
				if (!(node is Terrain3D) || size != null || trigger) throw "地形交互需要地形节点且不能配置尺寸或触发器";
			case "marker":
				if (size != null || trigger || layer != 1) throw "导航标记不接受碰撞参数";
			default: throw "未知的场景交互类型：" + kind;
		}
		if (node._interactions == null) node._interactions = [];
		for (item in node._interactions) {
			if (item.key == key) throw "同一节点的交互标识重复：" + key;
			if (kind == "terrain" && item.kind == kind) throw "同一地形只能绑定一个高度场";
		}
		this.node = node;
		this.key = key;
		this.kind = kind;
		this.layer = layer;
		this.isTrigger = trigger;
		_size = size == null ? null : size.clone();
		_offset = offset == null ? new Vector3D() : offset.clone();
		node._interactions.push(this);
	}

	public static function box(node:Node3D, key:String, size:Vector3D, offset:Vector3D = null, trigger:Bool = false, layer:Int = 1):SceneInteraction3D {
		return new SceneInteraction3D(node, key, "box", size, offset, trigger, layer);
	}

	public static function ramp(node:Node3D, key:String, size:Vector3D, offset:Vector3D = null, trigger:Bool = false, layer:Int = 1):SceneInteraction3D {
		return new SceneInteraction3D(node, key, "ramp", size, offset, trigger, layer);
	}

	public static function terrain(node:Terrain3D, key:String, layer:Int = 1):SceneInteraction3D {
		return new SceneInteraction3D(node, key, "terrain", null, null, false, layer);
	}

	public static function marker(node:Node3D, key:String, offset:Vector3D = null):SceneInteraction3D {
		return new SceneInteraction3D(node, key, "marker", null, offset, false, 1);
	}

	private inline function get_offset():Vector3D return _offset.clone();
	private inline function get_size():Vector3D return _size == null ? null : _size.clone();

	private function set_enabled(value:Bool):Bool {
		if (collider != null) collider.enabled = value;
		return enabled = value;
	}

	/** 实时计算局部标记的世界位置，包含父节点变换。 */
	public function worldPoint():Vector3D {
		if (_matrix == null) _matrix = new Matrix3D();
		node.copyWorldTo(_matrix);
		return _matrix.transformVector(_offset);
	}

	private function bind(world:CollisionWorld3D):Void {
		if (kind == "marker") return;
		if (collider != null) throw "交互代理已绑定：" + key;
		collider = switch (kind) {
			case "box": new BoxCollider3D(_size.x, _size.y, _size.z, node);
			case "ramp": new RampCollider3D(_size.x, _size.y, _size.z, node);
			case "terrain": new TerrainCollider3D(cast node);
			default: throw "无效碰撞形状";
		};
		collider.offset.copyFrom(_offset);
		collider.name = key;
		collider.layer = layer;
		collider.isTrigger = isTrigger;
		collider.enabled = enabled;
		// 在注册前检查最终父变换，失败时由实例统一回滚。
		collider.getWorldBounds();
		world.add(collider);
	}

	private function unbind():Void {
		if (collider == null) return;
		collider.dispose();
		collider = null;
	}

	private function write(id:String):Dynamic {
		var data:Dynamic = {node: id, key: key, kind: kind};
		if (_size != null) data.size = [_size.x, _size.y, _size.z];
		if (_offset.x != 0 || _offset.y != 0 || _offset.z != 0) data.offset = [_offset.x, _offset.y, _offset.z];
		if (layer != 1) data.layer = layer;
		if (isTrigger) data.trigger = true;
		if (!enabled) data.enabled = false;
		return data;
	}

	private static function read(node:Node3D, data:Dynamic):SceneInteraction3D {
		if (data == null || (data.enabled != null && !(data.enabled is Bool)) || (data.trigger != null && !(data.trigger is Bool)))
			throw "交互开关必须为布尔值";
		var item:SceneInteraction3D = new SceneInteraction3D(node, Fields.text(data.key), Fields.text(data.kind),
			data.size == null ? null : Fields.vector(data.size), data.offset == null ? null : Fields.vector(data.offset),
			data.trigger == true, data.layer == null ? 1 : Fields.integer(data.layer));
		item.nodeId = data.node;
		item.enabled = data.enabled != false;
		return item;
	}
}
