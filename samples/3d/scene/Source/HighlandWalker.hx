package;

import hx.assets.ModelAsset;
import hx.collision3d.CharacterMoveResult3D;
import hx.collision3d.CollisionHit3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.TerrainCollider3D;
import hx.controls3d.ActionInput3D;
import hx.controls3d.CharacterController3D;
import hx.display3d.Camera3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.display3d.Terrain3D;
import hx.geom.Bounds3D;
import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;
import js.Browser;
import js.html.DOMElement;
import js.html.Event;
import js.html.KeyboardEvent;
import js.html.MouseEvent;
import js.html.PointerEvent;

/** 试走模式只借用编辑场景。角色和碰撞世界独立于关卡资源。 */
class HighlandWalker {
	public var preview(default, null):Node3D = new Node3D();

	private var _actor:Node3D = new Node3D();
	private var _route:HighlandRoute;
	private var _routeState:DOMElement;
	private var _scene:Scene3D;
	private var _world:CollisionWorld3D = new CollisionWorld3D();
	private var _ground:TerrainCollider3D;
	private var _controller:CharacterController3D;
	private var _robot:Model3D;
	private var _input:ActionInput3D = new ActionInput3D();
	private var _move:Vector3D = new Vector3D();
	private var _velocity:Vector3D = new Vector3D();
	private var _rightX:Float;
	private var _rightZ:Float;
	private var _walking:Bool = false;
	private var _actions:Array<String> = ["left", "forward", "back", "right", "jump", "spawn"];
	private var _state:DOMElement;
	private var _refresh:Float = 0;

	public function new(scene:Scene3D, camera:Camera3D, terrain:Terrain3D, asset:ModelAsset) {
		_scene = scene;
		_state = element("walkState");
		_routeState = element("routeState");
		_routeState.textContent = "点击地面设置目标";
		var matrix:Matrix3D = new Matrix3D();
		camera.copyWorldTo(matrix);
		var right:Vector3D = new Vector3D(matrix.rawData[0], 0, matrix.rawData[2]);
		if (right.normalize() == 0) right.setTo(1, 0, 0);
		_rightX = right.x;
		_rightZ = right.z;
		try {
			_ground = _world.add(new TerrainCollider3D(terrain));
			_robot = asset.instantiate();
			_robot.setScale(0.47, 0.47, 0.47);
			for (mesh in _robot.meshes) mesh.pickable = false;
			_robot.animation.play("Idle");
			_actor.addChild(_robot);
			// 路径与路障使用世界坐标，抵消导入场景根节点的平移。
			scene.root.copyWorldTo(matrix);
			preview.setPosition(-matrix.rawData[12], -matrix.rawData[13], -matrix.rawData[14]);
			scene.addChild(preview);
			preview.addChild(_actor);
			_controller = new CharacterController3D(_world, _actor, 0.24, 1.46);
			_controller.maxSlopeAngle = 42;
			_controller.groundSnapDistance = 0.16;
			spawn();
		} catch (error:Dynamic) {
			releaseActor();
			throw error;
		}
		Browser.window.addEventListener("keydown", key, true);
		Browser.window.addEventListener("keyup", key, true);
		Browser.window.addEventListener("blur", blur);
		Browser.document.addEventListener("click", releaseFocus);
		for (action in _actions) {
			var button:DOMElement = element(action);
			button.addEventListener("pointerdown", pad);
			button.addEventListener("pointerup", pad);
			button.addEventListener("pointercancel", pad);
			button.addEventListener("lostpointercapture", pad);
		}
		element("walkPanel").hidden = false;
		scene.onUpdate = update;
		scene.requestRender();
	}

	private inline function element(id:String):DOMElement return Browser.document.getElementById(id);

	/** 纯手动试走不创建导航图。 */
	private function route():HighlandRoute {
		if (_route == null) _route = new HighlandRoute(preview, _ground, _controller);
		_refresh = 0;
		return _route;
	}

	public function navigate(ray:Ray3D, tool:String):String return route().click(ray, tool);
	public function toggleGate():String return route().toggleGate();

	public function clearBarriers():Void {
		if (_route != null) _route.clear();
	}

	public function stopRoute():Void {
		if (_route != null) _route.stop();
		_refresh = 0;
	}

	private function spawn():Void {
		stopRoute();
		var bounds:Bounds3D = _ground.getWorldBounds();
		var origin:Vector3D = new Vector3D(bounds.x, bounds.y + bounds.halfY + 1, bounds.z + bounds.halfZ * 0.55);
		var hit:CollisionHit3D = _world.raycast(new Ray3D(origin, new Vector3D(0, -1, 0)));
		if (hit == null) throw "未找到地形出生点";
		_controller.teleport(hit.point);
		_controller.move(new Vector3D());
		_refresh = 0;
	}

	private function blur(_:Event):Void _input.clear();

	private function releaseFocus(event:MouseEvent):Void {
		var target:DOMElement = cast event.target;
		if (event.detail > 0 && target.tagName == "BUTTON") target.blur();
	}

	private function key(event:KeyboardEvent):Void {
		var down:Bool = event.type == "keydown";
		if (down && (event.ctrlKey || event.altKey || event.metaKey)) return;
		var target:DOMElement = cast event.target;
		if (down && target != null && (target.tagName == "INPUT" || (target.tagName == "BUTTON" && event.code == "Space"))) return;
		var action:String = switch (event.code) {
			case "KeyA", "ArrowLeft": "left";
			case "KeyD", "ArrowRight": "right";
			case "KeyW", "ArrowUp": "forward";
			case "KeyS", "ArrowDown": "back";
			case "KeyR": "spawn";
			case "Space": "jump";
			default: return;
		};
		event.preventDefault();
		if (down && event.repeat) return;
		_input.setAction(action, event.code, down ? 1 : 0);
	}

	private function pad(event:PointerEvent):Void {
		var button:DOMElement = cast event.currentTarget;
		var down:Bool = event.type == "pointerdown";
		if (down) {
			if (event.button != 0) return;
			event.preventDefault();
			button.setPointerCapture(event.pointerId);
		}
		_input.setAction(button.id, "pointer:" + event.pointerId, down ? 1 : 0);
	}

	private function update(dt:Float):Void {
		if (_input.pressed("spawn")) spawn();
		_input.movement("left", "right", "forward", "back", _move);
		var jump:Bool = _input.pressed("jump");
		if (jump) _controller.jump(4.8);
		_input.endFrame();
		_velocity.setTo((_move.x * _rightX - _move.z * _rightZ) * 3, 0, (_move.x * _rightZ + _move.z * _rightX) * 3);
		var elapsed:Float = Math.min(dt, 0.05);
		if (_route != null) {
			_route.sync();
			if ((_move.lengthSquared > 0 || jump) && _route.agent.destination != null) stopRoute();
		}
		// 自动跟随与手动控制共用同一胶囊，每帧只能由其中一方推进。
		var following:Bool = _route != null && _route.agent.destination != null;
		var result:CharacterMoveResult3D = following ? _route.update(elapsed) : _controller.update(elapsed, _velocity);
		var bounds:Bounds3D = _ground.getWorldBounds();
		var feet:Vector3D = _controller.position;
		if (feet.y < bounds.y - bounds.halfY - 2) {
			spawn();
			result = _controller.lastResult;
			feet = _controller.position;
		}
		if (_route != null) _route.display();
		var direction:Vector3D = following ? result.displacement : _velocity;
		if (direction.x != 0 || direction.z != 0) _robot.rotationY = Math.atan2(direction.x, direction.z) * 180 / Math.PI;
		var walking:Bool = result.grounded && (result.displacement.x * result.displacement.x + result.displacement.z * result.displacement.z > 1e-8);
		if (_walking != walking) {
			_walking = walking;
			_robot.animation.crossFade(walking ? "Walk" : "Idle", 0.15);
		}
		_robot.update(elapsed);
		_scene.requestRender();
		_refresh -= elapsed;
		if (_refresh <= 0) {
			var state:String = result.stuck ? "受阻" : result.slopeLimited ? "陡坡受限" : result.grounded ? "接地" : "腾空";
			var slope:String = result.grounded ? Math.round(Math.acos(Math.min(1, result.groundNormal.y)) * 180 / Math.PI) + "°" : "—";
			_state.textContent = state + " · 脚底高度 " + Math.round(feet.y * 100) / 100 + " · 坡度 " + slope + " / 42°";
			if (_route != null) _routeState.textContent = _route.summary();
			_refresh = 0.1;
		}
	}

	private function releaseActor():Void {
		if (_route != null) _route.dispose();
		if (_controller != null) _controller.dispose();
		if (_ground != null) _ground.dispose();
		_world.dispose();
		if (_robot != null) _robot.dispose();
		if (preview.parent != null) preview.parent.removeChild(preview);
		_scene.requestRender();
	}

	public function dispose():Void {
		_scene.onUpdate = null;
		Browser.window.removeEventListener("keydown", key, true);
		Browser.window.removeEventListener("keyup", key, true);
		Browser.window.removeEventListener("blur", blur);
		Browser.document.removeEventListener("click", releaseFocus);
		for (action in _actions) {
			var button:DOMElement = element(action);
			button.removeEventListener("pointerdown", pad);
			button.removeEventListener("pointerup", pad);
			button.removeEventListener("pointercancel", pad);
			button.removeEventListener("lostpointercapture", pad);
		}
		_input.dispose();
		element("walkPanel").hidden = true;
		releaseActor();
	}
}
