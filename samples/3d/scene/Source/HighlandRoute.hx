package;

import hx.collision3d.BoxCollider3D;
import hx.collision3d.CharacterMoveResult3D;
import hx.collision3d.CollisionHit3D;
import hx.collision3d.TerrainCollider3D;
import hx.controls3d.CharacterController3D;
import hx.display3d.InstancedMesh3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.navigation3d.NavAgent3D;
import hx.navigation3d.NavAgentState3D;
import hx.navigation3d.NavNode3D;
import hx.navigation3d.NavPathStatus3D;
import hx.navigation3d.NavTerrain3D;

/** 试走时临时生成的路径标记和红色路障均不写入场景。 */
class HighlandRoute {
	public var agent(default, null):NavAgent3D;
	public var closed(get, never):Bool;
	public var barriers(get, never):Int;
	private inline function get_closed():Bool return _gate != null;
	private inline function get_barriers():Int return _barriers.length;

	private var _map:NavTerrain3D;
	private var _ground:TerrainCollider3D;
	private var _root:Node3D;
	private var _dots:InstancedMesh3D;
	private var _goal:Mesh3D;
	private var _matrix:Matrix3D = new Matrix3D();
	private var _box:Geometry3D = Geometry3D.box();
	private var _barriers:Array<BoxCollider3D> = [];
	private var _gate:BoxCollider3D;
	private var _dirty:Bool = false;
	private var _version:Int;
	private var _plans:Int = -1;
	private var _passed:Int = 0;
	private var _rebuilt:Int;

	public function new(root:Node3D, ground:TerrainCollider3D, controller:CharacterController3D) {
		_ground = ground;
		_root = root;
		_map = new NavTerrain3D(ground, controller);
		_version = ground.terrain.revision;
		_rebuilt = _map.rebuiltCells;
		agent = _map.createAgent();
		agent.speed = 2.2;
		var material:Material3D = new Material3D();
		material.lit = false;
		_dots = new InstancedMesh3D(Geometry3D.sphere(0.062, 8, 4), material, _map.columns * _map.rows);
		_dots.pickable = _dots.castShadow = false;
		_root.addChild(_dots);
		_goal = new Mesh3D(Geometry3D.sphere(0.17, 12, 6), 0xffcd48);
		_goal.pickable = _goal.castShadow = _goal.visible = false;
		_goal.material.lit = false;
		_root.addChild(_goal);
	}

	public function click(ray:Ray3D, tool:String):String {
		var hit:CollisionHit3D = _ground.world.raycast(ray);
		if (hit == null) return "请点击高地。";
		if (hit.collider != _ground) {
			if (tool != "barrier") return "目标被路障占用，请点击地面。";
			if (!(hit.collider is BoxCollider3D) || !_barriers.contains(cast hit.collider))
				return "场景实体不能作为临时路障移除。";
			var block:BoxCollider3D = cast hit.collider;
			remove(block);
			return "已移除路障。";
		}
		if (tool == "moveBarrier") {
			var index:Int = _barriers.length - 1;
			while (index >= 0 && _barriers[index] == _gate) index--;
			if (index < 0) return "请先布置一个路障。";
			var block:BoxCollider3D = _barriers[index];
			if (!canPlace(hit.point.x, hit.point.z, block.node.scaleX, block.node.scaleZ)) return "请避开角色和复位点。";
			block.node.x = hit.point.x;
			block.node.z = hit.point.z;
			align(block, _ground.getWorldBounds());
			_dirty = true;
			return "已移动最近放置的路障。";
		}
		if (tool == "barrier") {
			var p:Vector3D = hit.point;
			if (!add(p.x, p.z, 0.85, 0.85, false)) return "请避开角色和复位点。";
			return "已放置路障，点击红色路障可移除。";
		}
		return moveTo(hit.point);
	}

	public inline function invalidate():Void _dirty = true;

	public function moveTo(point:Vector3D):String {
		sync();
		var goal:NavNode3D = _map.cellAt(point.x, point.z);
		if (goal == null) return "目标超出地形范围。";
		if (!agent.setDestination(goal)) return agent.failureReason + "，通路变化后会重试。";
		return "正在前往金色目标。可以在青色路径上设置路障。";
	}

	/** 横跨整片高地，用于观察断路和恢复。 */
	public function toggleGate():String {
		if (_gate != null) {
			remove(_gate);
			return "已打开通道。";
		}
		var bounds:Bounds3D = _ground.getWorldBounds();
		if (!add(bounds.x, bounds.z + bounds.halfZ * 0.2, bounds.halfX * 2, 0.32, true))
			return "角色或复位点占用通道，暂时不能封路。";
		return "已横向封路，再点一次可打开通道。";
	}

	private function canPlace(x:Float, z:Float, width:Float, depth:Float):Bool {
		var feet:Vector3D = agent.controller.position;
		var margin:Float = agent.controller.radius + agent.controller.skinWidth + _map.cellSize;
		var bounds:Bounds3D = _ground.getWorldBounds();
		if ((Math.abs(feet.x - x) <= width / 2 + margin && Math.abs(feet.z - z) <= depth / 2 + margin)
			|| (Math.abs(bounds.x - x) <= width / 2 + margin && Math.abs(bounds.z + bounds.halfZ * 0.55 - z) <= depth / 2 + margin))
			return false;
		return true;
	}

	private function add(x:Float, z:Float, width:Float, depth:Float, gate:Bool):Bool {
		if (!canPlace(x, z, width, depth)) return false;
		var bounds:Bounds3D = _ground.getWorldBounds();
		var mesh:Mesh3D = new Mesh3D(_box, gate ? 0xb94236 : 0xe45a37);
		mesh.pickable = false;
		mesh.setPosition(x, 0, z);
		_root.addChild(mesh);
		var stripe:Mesh3D = new Mesh3D(_box, 0xffcc78);
		stripe.pickable = false;
		stripe.setScale(1.01, 0.065, 1.01);
		stripe.y = 0.36;
		mesh.addChild(stripe);
		var block:BoxCollider3D = new BoxCollider3D(1, 1, 1, mesh);
		if (gate) _gate = block;
		mesh.setScale(width, 1, depth);
		align(block, bounds);
		_ground.world.add(block);
		_barriers.push(block);
		_dirty = true;
		return true;
	}

	private function align(block:BoxCollider3D, bounds:Bounds3D):Void {
		var mesh:Node3D = block.node;
		var bottom:Float = bounds.y - bounds.halfY - 0.1;
		var top:Float = bounds.y + bounds.halfY + 0.65;
		if (block != _gate) {
			var ray:Ray3D = new Ray3D(new Vector3D(mesh.x, top, mesh.z), new Vector3D(0, -1, 0));
			var hit:CollisionHit3D = _ground.raycast(ray, ray.maxDistance);
			if (hit != null) top = hit.point.y + 0.9;
		}
		mesh.y = (bottom + top) * 0.5;
		mesh.scaleY = top - bottom;
	}

	private function remove(block:BoxCollider3D):Void {
		if (block == _gate) _gate = null;
		_barriers.remove(block);
		_root.removeChild(block.node);
		block.dispose();
		_dirty = true;
	}

	public function clear():Void {
		while (_barriers.length > 0) remove(_barriers[_barriers.length - 1]);
	}

	/** 只在地形或路障变动后同步，多个编辑操作可合并到同一帧。 */
	public function sync():Void {
		if (_version != _ground.terrain.revision) {
			_version = _ground.terrain.revision;
			var bounds:Bounds3D = _ground.getWorldBounds();
			for (block in _barriers) align(block, bounds);
			_dirty = true;
		}
		if (!_dirty) return;
		_map.sync();
		_rebuilt = _map.rebuiltCells;
		_dirty = false;
	}

	public function stop():Void {
		agent.stop();
		_dots.clearInstances();
		_goal.visible = false;
		_plans = agent.planCount;
	}

	public function update(dt:Float):CharacterMoveResult3D {
		var grounded:Bool = agent.controller.grounded;
		var move:CharacterMoveResult3D = agent.update(dt);
		// 脚下刚发生大幅升降时，首次规划可能早于控制器恢复接地。
		if (move.grounded && (!grounded || Math.abs(move.displacement.y) > 1e-7) && agent.state == NO_PATH
			&& agent.path == null && agent.destination != null && agent.destination.enabled) {
			var feet:Vector3D = agent.controller.position;
			if (_map.canAttach(feet, _map.cellAt(feet.x, feet.z))) agent.repath();
		}
		return move;
	}

	/** 改道时重建路线，逐个经过路点时只刷新颜色。 */
	public function display():Void {
		if (_plans != agent.planCount) {
			_plans = agent.planCount;
			_passed = 0;
			_dots.clearInstances();
			if (agent.path != null && agent.path.isCurrent && agent.path.status == FOUND) {
				var m:Array<Float> = _matrix.rawData;
				for (point in agent.path.points) {
					m[12] = point.x;
					m[13] = point.y + 0.085;
					m[14] = point.z;
					_dots.addInstance(_matrix, 0x00fffa);
				}
			}
			if (agent.destination != null) {
				var goal:Vector3D = agent.destination.position;
				_goal.setPosition(goal.x, goal.y + 0.2, goal.z);
				_goal.visible = true;
			}
		}
		while (_passed < agent.waypointIndex && _passed < _dots.count) _dots.setColorAt(_passed++, 0x407375);
		if (agent.state == ARRIVED && _goal.visible) {
			_goal.visible = false;
			_dots.clearInstances();
		}
	}

	public function summary():String {
		var state:String = switch (agent.state) {
			case IDLE: "手动";
			case MOVING: "寻路中";
			case ARRIVED: "已到达";
			case NO_PATH, STALE, BLOCKED: agent.failureReason;
			case PAUSED: "已暂停";
		};
		return state + " · 规划 " + agent.planCount + " 次 · 最近更新 " + _rebuilt + " 格";
	}

	public function dispose():Void {
		clear();
		agent.dispose();
		_map.dispose();
		_root.removeChild(_dots);
		_root.removeChild(_goal);
	}
}
