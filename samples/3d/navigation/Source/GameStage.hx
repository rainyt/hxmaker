package;

import hx.collision3d.CharacterMoveResult3D;
import hx.controls3d.CharacterController3D;
import hx.core.Hxmaker;
import hx.display.Stage;
import hx.events.Event;
import hx.geom.Vector3D;
import hx.navigation3d.NavAgent3D;
import hx.navigation3d.NavAgentState3D;
import hx.navigation3d.NavNode3D;
import hx.navigation3d.NavPath3D;
import hx.navigation3d.NavPathStatus3D;
import js.Browser;
import js.html.ButtonElement;
import js.html.DOMElement;
import js.html.InputElement;
import js.html.MouseEvent;

/** HTML5 导航示例，场地和导航图仅在进入时构建。 */
class GameStage extends Stage {
	private var _course:NavigationCourse;
	private var _agent:NavAgent3D;
	private var _surface:DOMElement;
	private var _auto:InputElement;
	private var _diagonal:InputElement;
	private var _revision:Int = -1;
	private var _initialPlan:Int = 0;
	private var _started:Bool = false;
	private var _notice:String = "";

	override public function onStageInit():Void {
		super.onStageInit();
		var waypoints:Bool = SafeWeb.query("mode") == "waypoints";
		_course = new NavigationCourse(waypoints);
		_course.scene.autoRender = false;
		var controller:CharacterController3D = new CharacterController3D(_course.world, _course.actor, NavigationCourse.RADIUS, 0.78);
		_agent = new NavAgent3D(_course.map, controller);
		_agent.maxAttachDistance = waypoints ? 2.2 : 1.1;
		_agent.arrivalRadius = 0.025;
		_agent.speed = 2.2;
		_surface = element("surface");
		_auto = cast element("auto");
		_diagonal = cast element("diagonal");
		element(waypoints ? "waypoints" : "grid").setAttribute("aria-current", "page");
		element("diagonal-option").hidden = waypoints;
		element("hint").textContent = waypoints ? "点击浅蓝路点指定终点，角色沿连线行走。" : "点击空地指定终点，角色沿可通行的格子行走。";
		for (i in 0...3) bindGate(i);
		button("all").onclick = function(_:MouseEvent):Void {
			var close:Bool = !allClosed();
			var changed:Bool = true;
			for (i in 0...3) if (!_course.setClosed(i, close)) changed = false;
			gatesChanged(changed);
		};
		_auto.onchange = function(_:js.html.Event):Void {
			_agent.autoRepath = _auto.checked;
			if (_agent.autoRepath && _agent.state == STALE) recalculate();
		};
		_diagonal.onchange = function(_:js.html.Event):Void {
			if (_course.grid != null) _course.grid.diagonal = _diagonal.checked;
			_notice = "";
		};
		button("travel").onclick = function(_:MouseEvent):Void toggleTravel();
		button("reset").onclick = function(_:MouseEvent):Void reset();
		button("repath").onclick = function(_:MouseEvent):Void recalculate();
		button("stop").onclick = function(_:MouseEvent):Void {
			_agent.stop();
			_notice = "";
			_initialPlan = _agent.planCount;
			refresh();
		};
		_surface.addEventListener("click", selectDestination);
		Browser.window.addEventListener("resize", resizeSurface);
		Browser.window.addEventListener("blur", pauseOnBlur);
		resizeSurface(null);
		reset();
		_course.scene.onUpdate = updateWorld;
		Hxmaker.setScene3D(_course.scene, _course.camera);
		addEventListener(Event.REMOVED_FROM_STAGE, release);
	}

	private inline function element(id:String):DOMElement return Browser.document.getElementById(id);
	private inline function button(id:String):ButtonElement return cast element(id);

	private function resizeSurface(event:js.html.Event):Void {
		element("stage").style.transform = "scale(" + (_surface.getBoundingClientRect().width / 960) + ")";
		_course.scene.requestRender();
	}

	private function bindGate(index:Int):Void {
		button("gate" + index).onclick = function(_:MouseEvent):Void {
			gatesChanged(_course.setClosed(index, !_course.closed(index)));
		};
	}

	private function allClosed():Bool return _course.closed(0) && _course.closed(1) && _course.closed(2);

	private function gatesChanged(changed:Bool):Void {
		_notice = changed ? "" : "角色正在门口，请通过后再关闭这扇门。";
		refreshGates();
		if (!changed) showStatus();
	}

	private function refreshGates():Void {
		for (i in 0...3) {
			var gate:ButtonElement = button("gate" + i);
			gate.setAttribute("aria-pressed", _course.closed(i) ? "true" : "false");
			element("gate-state" + i).textContent = _course.closed(i) ? "已关闭" : "已开启";
		}
		button("all").textContent = allClosed() ? "全部开启" : "全部关闭";
	}

	private function reset():Void {
		_agent.stop();
		_agent.controller.teleport(_course.start.position);
		_course.actor.rotationY = -90;
		for (i in 0...3) _course.setClosed(i, false);
		if (_course.grid != null) _course.grid.diagonal = true;
		_auto.checked = _agent.autoRepath = true;
		_diagonal.checked = true;
		_started = false;
		_notice = "";
		_agent.setDestination(_course.finish, _course.start);
		_agent.pause();
		_initialPlan = _agent.planCount;
		refreshGates();
		refresh();
	}

	private function pauseOnBlur(event:js.html.Event):Void {
		if (_agent.state != MOVING) return;
		_agent.pause();
		showStatus();
	}

	private function selectDestination(event:MouseEvent):Void {
		var rect:js.html.DOMRect = _surface.getBoundingClientRect();
		var x:Float = (event.clientX - rect.left) * stageWidth / rect.width;
		var y:Float = (event.clientY - rect.top) * stageHeight / rect.height;
		var node:NavNode3D = _course.pick(x, y, stageWidth, stageHeight);
		if (node == null || !node.enabled) {
			_notice = _course.grid == null ? "请点选浅蓝路点。" : "请点选场地内的可通行格。";
			showStatus();
			return;
		}
		travelTo(node);
	}

	private function travelTo(node:NavNode3D):Void {
		_notice = "";
		_started = true;
		_agent.setDestination(node);
		_initialPlan = _agent.planCount;
		refresh();
	}

	private function toggleTravel():Void {
		_notice = "";
		switch (_agent.state) {
			case PAUSED:
				_started = true;
				_agent.resume();
			case MOVING:
				_agent.pause();
			case IDLE, ARRIVED:
				travelTo(_course.actor.x > 0 ? _course.start : _course.finish);
				return;
			default: return;
		}
		showStatus();
	}

	private function recalculate():Void {
		if (_agent.destination == null) return;
		_notice = "";
		_agent.repath();
		refresh();
	}

	private function updateWorld(dt:Float):Void {
		var changed:Bool = _revision != _course.map.revision;
		if (!changed && _agent.state != MOVING) return;
		if (dt <= 0) return;
		var previous:NavAgentState3D = _agent.state;
		var index:Int = _agent.waypointIndex;
		var move:CharacterMoveResult3D = _agent.update(Math.min(dt, 0.05));
		var delta:Vector3D = move.displacement;
		if (delta.x * delta.x + delta.z * delta.z > 1e-10) {
			_course.actor.rotationY = Math.atan2(-delta.x, -delta.z) * 180 / Math.PI;
			_course.scene.requestRender();
		}
		if (changed) refresh();
		else {
			if (_agent.waypointIndex != index) {
				_course.progress(_agent.waypointIndex);
				_course.scene.requestRender();
			}
			if (previous != _agent.state) showStatus();
		}
	}

	private function refresh():Void {
		_revision = _course.map.revision;
		_course.showPath(_agent.path, _agent.destination);
		_course.progress(_agent.waypointIndex);
		_course.scene.requestRender();
		showStatus();
	}

	private function showStatus():Void {
		var travel:ButtonElement = button("travel");
		travel.disabled = false;
		var status:String = switch (_agent.state) {
			case IDLE: "已停止";
			case MOVING: "行进中";
			case PAUSED: _started ? "已暂停" : "等待出发";
			case ARRIVED: "已到达";
			case STALE: "路径失效";
			case NO_PATH: "无可用路径";
			case BLOCKED: "移动受阻";
		};
		travel.textContent = switch (_agent.state) {
			case MOVING: "暂停";
			case PAUSED: _started ? "继续" : "出发";
			case ARRIVED: "往对岸走";
			case IDLE: "出发";
			default:
				travel.disabled = true;
				"出发";
		};
		button("stop").disabled = _agent.destination == null;
		button("repath").disabled = _agent.destination == null || _agent.state == ARRIVED;
		var path:NavPath3D = _agent.path;
		var current:Bool = path != null && path.isCurrent;
		element("state").textContent = status;
		element("state").classList.toggle("warning", _agent.failureReason != "");
		element("cost").textContent = current && path.status == FOUND ? Std.string(Math.round(path.cost * 100) / 100) : "—";
		element("visited").textContent = current ? Std.string(path.visitedCount) : "—";
		element("plans").textContent = Std.string(_agent.planCount - _initialPlan);
		element("revision").textContent = Std.string(_course.map.revision);
		var message:String = _notice != "" ? _notice : _agent.failureReason;
		if (message == "" && _agent.state == PAUSED && !_started) message = "点“出发”前往黄旗。途中可关闭中门观察绕行。";
		if (message == "" && _agent.state == ARRIVED) message = "可点选下一个目标，或返回对岸。";
		element("message").textContent = message;
	}

	private function release(event:Event):Void {
		removeEventListener(Event.REMOVED_FROM_STAGE, release);
		_surface.removeEventListener("click", selectDestination);
		Browser.window.removeEventListener("resize", resizeSurface);
		Browser.window.removeEventListener("blur", pauseOnBlur);
		for (id in ["gate0", "gate1", "gate2", "all", "travel", "stop", "repath", "reset"]) button(id).onclick = null;
		_auto.onchange = _diagonal.onchange = null;
		var controller:CharacterController3D = _agent.controller;
		_agent.dispose();
		controller.dispose();
		_course.dispose();
	}
}
