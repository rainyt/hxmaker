package hx.navigation3d;

import hx.controls3d.CharacterController3D;
import hx.collision3d.CharacterMoveResult3D;
import hx.collision3d.CollisionHit3D;
import hx.geom.Vector3D;

/** 借用导航图和运动学控制器。由调用方每帧驱动一次，再推进相机和动画。 */
class NavAgent3D {
	public var graph(default, null):NavMap3D;
	public var controller(default, null):CharacterController3D;
	public var state(default, null):NavAgentState3D = IDLE;
	public var path(default, null):NavPath3D;
	public var destination(default, null):NavNode3D;
	public var failureReason(default, null):String = "";
	public var waypointIndex(default, null):Int = 0;
	public var planCount(default, null):Int = 0;
	public var isDisposed(default, null):Bool = false;
	public var paused(default, null):Bool = false;

	public var speed:Float = 3;
	public var arrivalRadius:Float = 0.08;
	public var heightTolerance:Float = 0.25;
	public var maxAttachDistance:Float = 6;
	public var maxAttachHeight:Float = 0.25;
	public var blockedTimeout:Float = 1.5;
	public var maxVisited:Int = 4096;
	public var autoRepath:Bool = true;
	/** 替换默认的接入高度和胶囊扫掠判定。回调只检查候选，不能修改导航图。 */
	public var canAttach:Vector3D->NavNode3D->Bool;

	private var _revision:Int = -1;
	private var _stalled:Float = 0;
	private var _bestDistance:Float = Math.POSITIVE_INFINITY;
	private var _velocity:Vector3D = new Vector3D();

	public function new(graph:NavMap3D, controller:CharacterController3D) {
		if (graph == null || graph.isDisposed || controller == null || controller.isDisposed)
			throw "导航代理需要有效图和角色控制器";
		this.graph = graph;
		this.controller = controller;
	}

	private inline function alive():Void {
		if (isDisposed || graph.isDisposed || controller.isDisposed || controller.world.isDisposed)
			throw "导航代理已经失效";
	}

	private function attachable(position:Vector3D, node:NavNode3D):Bool {
		var point:Vector3D = node._point;
		var delta:Vector3D = point.subtract(position);
		if (delta.lengthSquared > maxAttachDistance * maxAttachDistance) return false;
		if (canAttach != null) return canAttach(position.clone(), node);
		if (Math.abs(delta.y) > maxAttachHeight) return false;
		// 地面路点可能采用表面高度，忽略控制器为贴地保留的安全间距。
		if (Math.abs(delta.y) <= controller.skinWidth + 1e-7) delta.y = 0;
		if (delta.lengthSquared < 1e-16) return true;
		var center:Vector3D = new Vector3D(position.x, position.y + controller.height * 0.5, position.z);
		var hit:CollisionHit3D = controller.world.sweepCapsule(center, controller.radius, controller.height, delta,
			controller.collisionMask, false, controller.skinWidth);
		return hit == null || (!hit.conservative && hit.fraction >= 1 - 1e-6);
	}

	/** 设置目标并同步规划，新目标解除暂停。可显式指定起点，仍需安全接入。 */
	public function setDestination(goal:NavNode3D, start:NavNode3D = null):Bool {
		alive();
		return plan(goal, start, false);
	}

	/** 手动重算保留当前暂停状态。 */
	public function repath():Bool {
		alive();
		return plan(destination, null, paused);
	}

	private function plan(goal:NavNode3D, start:NavNode3D, keepPaused:Bool):Bool {
		if (!(maxAttachDistance >= 0 && Math.isFinite(maxAttachDistance) && maxAttachHeight >= 0 && Math.isFinite(maxAttachHeight))
			|| maxVisited < 1) throw "导航接入范围或搜索预算无效";
		var next:NavPath3D = null;
		var reason:String = "";
		if (goal == null || goal.graph != graph || !goal.enabled) {
			reason = "目标已移除或被封锁";
		} else {
			var position:Vector3D = controller.position;
			if (start == null)
				start = graph.nearest(position, maxAttachDistance, node -> attachable(position, node));
			else if (start.graph != graph || !start.enabled || !attachable(position, start))
				start = null;
			if (start == null) reason = "找不到可安全接入的起点";
			else {
				next = graph.findPath(start, goal, maxVisited);
				reason = switch (next.status) {
					case FOUND: "";
					case SEARCH_LIMIT: "搜索预算用尽";
					case UNREACHABLE: "目标不可达";
					case INVALID_START: "起点已失效";
					case INVALID_GOAL: "目标已失效";
				};
			}
		}
		// 所有查询完成后一起替换，异常不会留下新目标和旧路径的组合。
		destination = goal;
		paused = keepPaused;
		path = next;
		_revision = graph.revision;
		planCount++;
		waypointIndex = 0;
		resetProgress();
		failureReason = reason;
		if (reason != "") state = NO_PATH;
		else state = paused ? PAUSED : MOVING;
		return reason == "";
	}

	private inline function resetProgress():Void {
		_stalled = 0;
		_bestDistance = Math.POSITIVE_INFINITY;
	}

	public function stop():Void {
		destination = null;
		path = null;
		waypointIndex = 0;
		paused = false;
		failureReason = "";
		state = IDLE;
		resetProgress();
	}

	public function pause():Void {
		alive();
		if (destination == null || state == ARRIVED) return;
		paused = true;
		if (state == MOVING) state = PAUSED;
	}

	public function resume():Void {
		alive();
		paused = false;
		if (state == PAUSED) state = MOVING;
	}

	/** 合并两帧间的多次拓扑修改。断路时只在图再次变化后重试。 */
	private function refreshPath():Void {
		if (destination == null || state == ARRIVED || _revision == graph.revision) return;
		if (autoRepath) repath();
		else if (state != STALE) {
			state = STALE;
			failureReason = "路径已失效，请重新规划";
		}
	}

	/** 每帧只推进一次角色，暂停和无路径期间仍保留贴地及重力。 */
	public function update(dt:Float):CharacterMoveResult3D {
		alive();
		if (!(dt >= 0 && Math.isFinite(dt))) throw "导航时间步长必须非负有限";
		_velocity.setTo(0, 0, 0);
		if (dt > 0) refreshPath();
		if (dt == 0 || state != MOVING) return controller.update(dt, _velocity);
		if (!(speed > 0 && Math.isFinite(speed) && arrivalRadius > 0 && Math.isFinite(arrivalRadius)
			&& heightTolerance >= 0 && Math.isFinite(heightTolerance) && blockedTimeout > 0 && Math.isFinite(blockedTimeout)))
			throw "导航速度、到达容差或超时无效";
		var position:Vector3D = controller.position;
		advance(position);
		if (state == ARRIVED) return controller.update(dt, _velocity);
		var point:Vector3D = path._positions[waypointIndex];
		_velocity.setTo(point.x - position.x, 0, point.z - position.z);
		var distance:Float = _velocity.length;
		if (distance > 1e-10) _velocity.scaleBy(Math.min(speed / distance, 1 / dt));
		var result:CharacterMoveResult3D = controller.update(dt, _velocity);
		position.incrementBy(result.displacement);
		var dx:Float = point.x - position.x, dy:Float = point.y - position.y, dz:Float = point.z - position.z;
		var remaining:Float = Math.sqrt(dx * dx + dy * dy + dz * dz);
		if (_bestDistance - remaining > 1e-6) {
			_bestDistance = remaining;
			_stalled = 0;
		} else _stalled += dt;
		advance(position);
		if (state == MOVING && (result.stuck || _stalled >= blockedTimeout)) {
			state = BLOCKED;
			failureReason = "角色持续受阻，请检查碰撞体和通路";
		}
		return result;
	}

	private function advance(position:Vector3D):Void {
		var points:Array<Vector3D> = path._positions;
		while (waypointIndex < points.length) {
			var point:Vector3D = points[waypointIndex];
			var dx:Float = point.x - position.x, dz:Float = point.z - position.z;
			if (dx * dx + dz * dz > arrivalRadius * arrivalRadius || Math.abs(point.y - position.y) > heightTolerance) return;
			waypointIndex++;
			resetProgress();
		}
		state = ARRIVED;
	}

	public function dispose():Void {
		if (isDisposed) return;
		stop();
		isDisposed = true;
		graph = null;
		controller = null;
		canAttach = null;
	}
}
