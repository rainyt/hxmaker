package;

import haxe.io.Bytes;
import hx.animation3d.AnimationClip3D;
import hx.animation3d.AnimationClip3D.AnimationTrack3D;
import hx.animation3d.AnimationMarker3D;
import hx.animation3d.AnimationPlayer3D;
import hx.animation3d.AnimationStateMachine3D;
import hx.collision3d.BoxCollider3D;
import hx.collision3d.CharacterMoveResult3D;
import hx.collision3d.Collider3D;
import hx.collision3d.CollisionHit3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.RampCollider3D;
import hx.controls3d.ActionInput3D;
import hx.controls3d.CharacterController3D;
import hx.controls3d.FollowCameraController3D;
import hx.core.Hxmaker;
import hx.display.Stage;
import hx.display3d.Camera3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.events.AnimationEvent3D;
import hx.events.Event;
import hx.geom.Ray3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.light.Environment3D;
import hx.material3d.Texture3D;

class GameStage extends Stage {
	private static inline var STEP_HEIGHT:Float = 0.21;

	public var input(default, null):ActionInput3D = new ActionInput3D();
	private var _world:CollisionWorld3D = new CollisionWorld3D();
	private var _scene:Scene3D = new Scene3D();
	private var _camera:Camera3D = new Camera3D();
	private var _follow:FollowCameraController3D;
	private var _obstacles:Array<Collider3D> = [];
	private var _lastEye:Vector3D = new Vector3D();
	private var _lastTarget:Vector3D = new Vector3D();
	private var _character:CharacterController3D;
	private var _actor:Node3D = new Node3D();
	private var _visual:Node3D = new Node3D();
	private var _leftLeg:Mesh3D;
	private var _rightLeg:Mesh3D;
	private var _beacon:Node3D = new Node3D();
	private var _rayPoint:Mesh3D;
	private var _machine:AnimationStateMachine3D;
	private var _player:AnimationPlayer3D;
	private var _move:Vector3D = new Vector3D();
	private var _velocity:Vector3D = new Vector3D();
	private var _moving:Bool = false;
	private var _clock:Float = 0;
	private var _hudTimer:Float = 0;
	private var _poseSnapshot:Float = 0;
	private var _probeMode:Bool = false;
	private var _markers:Int = 0;
	private var _log:Array<String> = [];
	#if (js && html5)
	private var _web:CharacterPage;
	#end

	override public function onStageInit():Void {
		super.onStageInit();
		input.bindStage(this);
		input.bindKey("left", 65);
		input.bindKey("left", 37);
		input.bindKey("right", 68);
		input.bindKey("right", 39);
		input.bindKey("forward", 87);
		input.bindKey("forward", 38);
		input.bindKey("back", 83);
		input.bindKey("back", 40);
		input.bindKey("jump", 32);
		input.bindKey("target", 67);
		input.bindKey("reset", 82);
		var environment:Environment3D = new Environment3D();
		environment.ambientIntensity = 0.58;
		environment.sun.direction.setTo(-0.45, -0.8, -0.4);
		environment.sun.shadows = true;
		environment.sun.shadowExtent = 34;
		environment.sun.shadowResolution = 1024;
		environment.sun.shadowStrength = 0.42;
		environment.sun.softShadows = true;
		_scene.environment = environment;
		buildCourse();
		buildActor();
		_scene.addChild(_camera);
		_camera.fieldOfView = 51;
		_camera.far = 70;
		_follow = new FollowCameraController3D(_camera, _actor);
		_follow.targetOffset.y = 0.95;
		_follow.minDistance = 2.5;
		_follow.maxDistance = 12;
		_follow.minPitch = 14;
		_character = new CharacterController3D(_world, _actor, 0.34, 1.62);
		_character.maxSlopeAngle = 43;
		_character.stepOffset = 0.28;
		// 低帧率下可能一步跨出整级台阶，向下探测要能覆盖这段落差。
		_character.groundSnapDistance = STEP_HEIGHT + _character.skinWidth;
		setupAnimation();
		reset();
		#if (js && html5)
		_web = new CharacterPage(this);
		#end
		_scene.onUpdate = updateWorld;
		Hxmaker.setScene3D(_scene, _camera);
		addEventListener(Event.REMOVED_FROM_STAGE, release);
	}

	private function buildCourse():Void {
		buildFloor();
		solid("直墙", 0.38, 1.55, 7.8, 2.1, 0.775, 0.0, 0xa16240);
		solid("横墙", 4.5, 1.55, 0.38, 4.15, 0.775, -3.7, 0xa16240);
		solid("低台阶", 2.6, STEP_HEIGHT, 1.05, 3.7, STEP_HEIGHT * 0.5, 5.5, 0xb08351);
		solid("第二级台阶", 2.6, STEP_HEIGHT * 2, 1.05, 3.7, STEP_HEIGHT, 6.54, 0xba9659);
		ramp("缓坡", -3.6, 0.6, 2.65, 1.5, 4.8, 0x228c7d);
		solid("缓坡平台", 2.65, 1.5, 2.3, -3.6, 0.75, 4.15, 0x287c75);
		ramp("陡坡", -7.25, 0.6, 2.4, 2.4, 1.85, 0xb46f51);
		_scene.addChild(_beacon);
		mesh(Geometry3D.box(0.20, 1.73, 0.20), 0x7c82c8, 0, 0.87, 0, _beacon);
		mesh(Geometry3D.sphere(0.31, 16, 10), 0xccb3ff, 0, 1.76, 0, _beacon);
		_rayPoint = mesh(Geometry3D.sphere(0.085, 12, 8), 0xffe28b, 0, 0, 0, _scene.root);
		_rayPoint.material.lit = false;
		_rayPoint.castShadow = false;
		_rayPoint.visible = false;
	}

	private function buildFloor():Void {
		var width:Float = 26, height:Float = 0.45, depth:Float = 25;
		var box:Geometry3D = Geometry3D.box(width, height, depth);
		var vertices:Array<Float> = box.getVertexData();
		var normals:Array<Float> = box.normals();
		var uvs:Array<Float> = [];
		for (i in 0...box.vertexCount) {
			var offset:Int = i * 4;
			// 只有朝上的面显示网格，侧面和底面取格子中心的底色。
			var top:Bool = normals[i * 3 + 1] > 0;
			uvs.push(top ? vertices[offset] : 0.5);
			uvs.push(top ? vertices[offset + 2] : 0.5);
		}
		var indices:Array<Int> = [for (i in 0...box.elementCount) box.indexAt(i)];
		var floor:Mesh3D = mesh(new Geometry3D(vertices, uvs, null, normals, indices), 0xffffff, 0, -height * 0.5, 0, _scene.root);
		var collider:BoxCollider3D = _world.add(new BoxCollider3D(width, height, depth, floor));
		collider.name = "场地";

		// 网格直接采样在地面上，多级纹理在远处逐渐平均细线。
		var size:Int = 64;
		var pixels:Bytes = Bytes.alloc(size * size * 4);
		for (y in 0...size) {
			for (x in 0...size) {
				var offset:Int = (y * size + x) * 4;
				var line:Bool = x < 2 || y < 2 || x >= size - 2 || y >= size - 2;
				pixels.set(offset, line ? 0x49 : 0x34);
				pixels.set(offset + 1, line ? 0x61 : 0x49);
				pixels.set(offset + 2, line ? 0x7b : 0x64);
				pixels.set(offset + 3, 0xff);
			}
		}
		var repeat:Int = 10497, trilinear:Int = 9987;
		floor.material.texture = new Texture3D(size, size, pixels, repeat, repeat, true, trilinear);
	}

	private function solid(name:String, w:Float, h:Float, d:Float, x:Float, y:Float, z:Float, color:Int):Void {
		var node:Mesh3D = mesh(Geometry3D.box(w, h, d), color, x, y, z, _scene.root);
		var collider:BoxCollider3D = _world.add(new BoxCollider3D(w, h, d, node));
		collider.name = name;
		_obstacles.push(collider);
	}

	private function ramp(name:String, x:Float, z:Float, width:Float, height:Float, depth:Float, color:Int):Void {
		var w:Float = width * 0.5, d:Float = depth * 0.5;
		var points:Array<Float> = [-w, 0, -d, w, 0, -d, -w, 0, d, w, 0, d, -w, height, d, w, height, d];
		var indices:Array<Int> = [0, 1, 3, 0, 3, 2, 0, 4, 5, 0, 5, 1, 2, 3, 5, 2, 5, 4, 0, 2, 4, 1, 5, 3];
		// 展开各面以保留硬边，顶点按 x、y、z、亮度四个分量写入。
		var vertices:Array<Float> = [];
		for (index in indices) {
			var start:Int = index * 3;
			vertices.push(points[start]);
			vertices.push(points[start + 1]);
			vertices.push(points[start + 2]);
			vertices.push(1);
		}
		var node:Mesh3D = mesh(new Geometry3D(vertices), color, x, 0, z, _scene.root);
		var collider:RampCollider3D = _world.add(new RampCollider3D(width, height, depth, node));
		collider.name = name;
		_obstacles.push(collider);
	}

	private function mesh(geometry:Geometry3D, color:Int, x:Float, y:Float, z:Float, parent:Node3D):Mesh3D {
		var node:Mesh3D = new Mesh3D(geometry, color);
		node.setPosition(x, y, z);
		parent.addChild(node);
		return node;
	}

	private function buildActor():Void {
		_scene.addChild(_actor);
		_actor.addChild(_visual);
		mesh(Geometry3D.box(0.53, 0.62, 0.32), 0x55cdb0, 0, 0.85, 0, _visual);
		mesh(Geometry3D.sphere(0.272, 18, 12), 0xffd7a5, 0, 1.36, 0, _visual);
		mesh(Geometry3D.box(0.29, 0.078, 0.05), 0x293f52, 0, 1.39, -0.242, _visual);
		var legs:Geometry3D = Geometry3D.box(0.17, 0.53, 0.20);
		_leftLeg = mesh(legs, 0x2a817a, -0.14, 0.28, 0, _visual);
		_rightLeg = mesh(legs, 0x2a817a, 0.14, 0.28, 0, _visual);
	}

	private function setupAnimation():Void {
		// 共用时钟轨道由示例生成，播放器的通用时间点机制同样适用于导入片段。
		var track:AnimationTrack3D =
			{node: 0, path: "translation", interpolation: "LINEAR", times: [0., 1.], values: [0., 0., 0., 0., 0., 0.]};
		_player = new AnimationPlayer3D([
			new AnimationClip3D("idle", [track]),
			new AnimationClip3D("walk", [track]),
			new AnimationClip3D("air", [track])
		], function(clip:AnimationClip3D, time:Float):Void {
			applyPose(pose(clip, time));
		}, {
			capture: function():Void { _poseSnapshot = _leftLeg.rotationX; },
			apply: function(source:AnimationClip3D, sourceTime:Float, target:AnimationClip3D, time:Float, weight:Float):Void {
				var first:Float = source == null ? _poseSnapshot : pose(source, sourceTime);
				applyPose(first + (pose(target, time) - first) * weight);
			}
		});
		_player.setMarkers("walk", [new AnimationMarker3D("起点", 0),
			new AnimationMarker3D("左脚", 0.25), new AnimationMarker3D("右脚", 0.75),
			new AnimationMarker3D("末尾", 1)]);
		_player.addEventListener(AnimationEvent3D.MARKER, function(event:AnimationEvent3D):Void {
			_markers++;
			logEvent(event.marker.name + " · " + format(event.time) + " 秒");
		});
		_player.addEventListener(AnimationEvent3D.LOOP, function(event:AnimationEvent3D):Void {
			logEvent("本次更新跨过 " + event.loopCount + " 轮");
		});
		_machine = new AnimationStateMachine3D(_player);
		_machine.addState("idle", "idle", true, 0.15);
		_machine.addState("walk", "walk", true, 0.15);
		_machine.addState("air", "air", false, 0.1);
		for (state in ["idle", "walk"]) _machine.addTransition(state, "air", () -> !_character.grounded);
		_machine.addTransition("idle", "walk", () -> _moving);
		_machine.addTransition("walk", "idle", () -> !_moving);
		_machine.addTransition("air", "walk", () -> _character.grounded && _moving);
		_machine.addTransition("air", "idle", () -> _character.grounded);
		_machine.setState("idle");
	}

	private function pose(clip:AnimationClip3D, time:Float):Float {
		return switch (clip == null ? "" : clip.name) {
			// 2 Hz 时每半秒采一次，避免恰好连续采到双腿重叠的姿态。
			case "walk": Math.cos(time * 2 * Math.PI) * 30;
			case "air": 18;
			default: 0;
		};
	}

	private function applyPose(angle:Float):Void {
		_leftLeg.rotationX = angle;
		_rightLeg.rotationX = -angle;
		_visual.y = Math.abs(angle) * 0.0018;
	}

	private function updateWorld(dt:Float):Void {
		if (input.pressed("reset")) reset();
		if (input.pressed("target")) toggleTarget();
		if (input.lookX != 0 || input.lookY != 0) _follow.rotate(-input.lookX * 0.32, input.lookY * 0.32);
		if (input.wheel != 0) _follow.zoomBy(Math.exp(Math.max(-0.5, Math.min(0.5, input.wheel))));
		if (input.pressed("jump")) _character.jump(5.8);
		input.movement("left", "right", "forward", "back", _move);
		var yaw:Float = _follow.yaw * Math.PI / 180;
		var s:Float = Math.sin(yaw), c:Float = Math.cos(yaw);
		_velocity.setTo((_move.x * c + _move.z * s) * 3.6, 0, (_move.z * c - _move.x * s) * 3.6);
		var elapsed:Float = Math.min(dt, 0.05);
		var result:CharacterMoveResult3D = _character.update(elapsed, _velocity);
		if (_actor.y < -2) {
			reset();
			result = _character.lastResult;
		}
		_moving = result.displacement.x * result.displacement.x + result.displacement.z * result.displacement.z > 1e-7;
		if (_move.lengthSquared > 0) _actor.rotationY = Math.atan2(-_velocity.x, -_velocity.z) * 180 / Math.PI;
		if (_probeMode && (_move.lengthSquared > 0 || input.pressed("jump"))) {
			_probeMode = false;
			_machine.setState(_moving ? "walk" : "idle", true);
		}
		if (!_probeMode) _machine.update(elapsed);
		_clock += elapsed;
		_beacon.setPosition(5.5 + Math.cos(_clock * 0.85) * 1.3, 0, 0.9 + Math.sin(_clock * 0.85) * 1.3);
		_follow.update(elapsed);
		updateOcclusion();
		input.endFrame();
		_hudTimer += elapsed;
		if (_hudTimer >= 0.1) {
			_hudTimer = 0;
			updateHud(result);
		}
	}

	/** 场地障碍固定，只在镜头或目标移动时检查遮挡。淡化显示，保留碰撞和拾取。 */
	private function updateOcclusion():Void {
		var target:Vector3D = _follow.target;
		if (_lastEye.x == _camera.x && _lastEye.y == _camera.y && _lastEye.z == _camera.z && _lastTarget.equals(target)) return;
		_lastEye.setTo(_camera.x, _camera.y, _camera.z);
		_lastTarget.copyFrom(target);
		var direction:Vector3D = target.subtract(_lastEye);
		direction.y -= 0.35;
		var ray:Ray3D = new Ray3D(_lastEye, direction, direction.length);
		for (obstacle in _obstacles) {
			var node:Mesh3D = cast obstacle.node;
			var hidden:Bool = ray.intersectsBounds(obstacle.getWorldBounds(), ray.maxDistance)
				&& obstacle.raycast(ray, ray.maxDistance) != null;
			node.material.alpha = hidden ? 0.16 : 1;
		}
	}

	public function reset():Void {
		_probeMode = false;
		_markers = 0;
		_log.resize(0);
		_character.teleport(new Vector3D(0, 0.004, -3.4));
		_character.update(0, _velocity);
		_actor.rotationY = 180;
		_rayPoint.visible = false;
		_follow.targetNode = _actor;
		_follow.yaw = 180;
		_follow.pitch = 39;
		_follow.distance = 9.2;
		_follow.snap();
		updateOcclusion();
		_machine.setState("idle", true);
		#if (js && html5)
		if (_web != null) {
			_web.text("ray", "—");
			_web.text("events", "移动角色或点击推进以查看事件。");
			updateHud(_character.lastResult);
		}
		#end
	}

	public function toggleTarget():Void {
		_follow.targetNode = _follow.targetNode == _actor ? _beacon : _actor;
	}

	public function setPoseRate(enabled:Bool):Void {
		_player.poseRate = enabled ? 2 : 0;
	}

	public function previewMarkers():Void {
		_log.resize(0);
		_markers = 0;
		_probeMode = true;
		_player.play("walk");
		_player.update(2.35);
		_player.pause();
	}

	public function pick(x:Float, y:Float):Void {
		var hit:CollisionHit3D = _world.raycast(_camera.screenRay(x, y, stageWidth, stageHeight));
		_rayPoint.visible = hit != null;
		if (hit != null)
			_rayPoint.setPosition(hit.point.x + hit.normal.x * 0.03, hit.point.y + hit.normal.y * 0.03, hit.point.z + hit.normal.z * 0.03);
		#if (js && html5)
		if (_web != null) _web.text("ray", hit == null ? "未命中" : hit.collider.name + " · " + format(hit.distance) + " 米");
		#end
	}

	private function logEvent(message:String):Void {
		_log.push(message);
		if (_log.length > 12) _log.shift();
		#if (js && html5)
		if (_web != null) _web.text("events", _log.join("\n"));
		#end
	}

	private function updateHud(result:CharacterMoveResult3D):Void {
		#if (js && html5)
		if (_web == null) return;
		var target:String = _follow.targetNode == _actor ? "角色" : "移动信标";
		var p:Vector3D = _character.position;
		_web.text("target", target);
		_web.text("position", format(p.x) + " / " + format(p.y) + " / " + format(p.z));
		_web.text("ground", result.grounded ? "接地 · 法线 Y " + format(result.groundNormal.y) : "离地");
		_web.text("contact", result.stuck ? "穿插未解除" : result.slopeLimited ? "陡坡限制" : result.stepped ? "跨过台阶"
			: result.hitCeiling ? "触顶" : result.blocked ? "接触阻挡" : "自由移动");
		_web.text("animation", (_probeMode ? "跨帧预览" : _machine.currentState) + " · " + format(_player.time) + " 秒");
		_web.text("markers", Std.string(_markers));
		#end
	}

	private static function format(value:Float):String return Std.string(Math.round(value * 100) / 100);

	private function release(event:Event):Void {
		removeEventListener(Event.REMOVED_FROM_STAGE, release);
		#if (js && html5)
		if (_web != null) _web.dispose();
		#end
		input.dispose();
		_follow.dispose();
		_character.dispose();
		_world.dispose();
		_player.dispose();
		_scene.dispose();
	}
}
