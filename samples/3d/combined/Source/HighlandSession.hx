package;

import hx.assets.ModelAsset;
import hx.collision3d.CharacterMoveResult3D;
import hx.collision3d.CollisionWorld3D;
import hx.collision3d.TerrainCollider3D;
import hx.controls3d.CharacterController3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.display3d.Terrain3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;
import hx.scene3d.SceneAsset3D;
import hx.scene3d.SceneInstance3D;
import hx.scene3d.SceneInteraction3D;

/** 关卡数据与临时角色、路线分别持有。三组负载使用同一个关卡和镜头。 */
class HighlandSession {
	public var live(default, null):SceneInstance3D;
	public var actor(default, null):Node3D = new Node3D();
	public var route(default, null):HighlandRoute;
	public var controller(default, null):CharacterController3D;
	public var terrain(default, null):Terrain3D;
	public var inside(default, null):Bool = false;
	public var rebuilt(default, null):Int = 0;
	public var picks(default, null):Int = 0;
	public var moves(default, null):Int = 0;
	public var jumps(default, null):Int = 0;
	private var _world:CollisionWorld3D;
	private var _model:Model3D;
	private var _temporary:Node3D = new Node3D();
	private var _marker:SceneInteraction3D;
	private var _trigger:SceneInteraction3D;
	private var _center:Vector3D = new Vector3D();
	private var _velocity:Vector3D = new Vector3D();
	private var _walking:Bool = false;

	public function new(source:SceneAsset3D, robot:ModelAsset, mode:String) {
		_world = new CollisionWorld3D();
		live = source.instantiate(mode == "land" ? null : _world);
		live.scene.autoRender = true;
		terrain = cast live.getNode("terrain");
		if (mode == "land") return;
		try {
			_marker = live.getInteraction("lodge", "山屋入口");
			_trigger = live.getInteraction("lodge", "山屋门前");
			var ground:TerrainCollider3D = cast live.getInteraction("terrain", "地面").collider;
			live.scene.addChild(_temporary);
			_temporary.addChild(actor);
			_model = robot.instantiate();
			_model.setScale(0.49, 0.49, 0.49);
			_model.animation.play("Idle");
			actor.addChild(_model);
			controller = new CharacterController3D(_world, actor, 0.24, 1.46);
			controller.maxSlopeAngle = 42;
			controller.groundSnapDistance = 0.16;
			if (mode == "full") route = new HighlandRoute(_temporary, ground, controller);
			spawn();
		} catch (error:Dynamic) {
			dispose();
			throw error;
		}
	}

	public function spawn():Void {
		if (controller == null) return;
		if (route != null) {
			route.stop();
			route.clear();
		}
		controller.teleport(new Vector3D(0, terrain.heightAt(8, 9.3), 3.3));
		controller.move(new Vector3D());
		inside = false;
	}

	public function toLodge():String return route.moveTo(_marker.worldPoint());

	public function pick(ray:Ray3D, tool:String):String {
		picks++;
		if (tool == "navigate" || tool == "barrier") return route.click(ray, tool);
		var hit:hx.collision3d.CollisionHit3D = _world.raycast(ray);
		if (hit == null || !(hit.collider is TerrainCollider3D)) return "请在空地上调整高度";
		return sculpt(hit.point.x, hit.point.z, tool == "raise" ? 0.42 : -0.42);
	}

	public function sculpt(x:Float, z:Float, delta:Float):String {
		var cx:Int = Math.round((x - terrain.x) / terrain.cellSize);
		var cz:Int = Math.round((z - terrain.z) / terrain.cellSize);
		for (r in (cz - 4)...(cz + 5)) for (c in (cx - 4)...(cx + 5)) {
			if (r <= 0 || c <= 0 || r >= terrain.rows || c >= terrain.columns) continue;
			var weight:Float = 1 - ((r - cz) * (r - cz) + (c - cx) * (c - cx)) / 25;
			if (weight > 0) terrain.setHeight(c, r, Math.max(0, terrain.getHeight(c, r) + weight * weight * delta));
		}
		var count:Int = terrain.flush();
		if (count == 0) return "地形高度未改变";
		rebuilt += count;
		var grove:Node3D = live.getNode("grove");
		for (i in 0...grove.numChildren) snap(grove.getChildAt(i));
		snap(live.getNode("lodge"));
		return "已更新 " + count + " 个地形区块";
	}

	private inline function snap(node:Node3D):Void node.y = terrain.heightAt(node.x, node.z);

	public function update(dt:Float, move:Vector3D, jump:Bool):Void {
		if (controller == null) return;
		if (route != null) {
			route.sync();
			if ((move.lengthSquared > 0 || jump) && route.agent.destination != null) route.stop();
		}
		if (jump && controller.jump(4.8)) jumps++;
		var yaw:Float = live.camera.rotationY * Math.PI / 180;
		var s:Float = Math.sin(yaw), c:Float = Math.cos(yaw);
		_velocity.setTo((move.x * c + move.z * s) * 3, 0, (move.z * c - move.x * s) * 3);
		var follow:Bool = route != null && route.agent.destination != null;
		var result:CharacterMoveResult3D = follow ? route.update(dt) : controller.update(dt, _velocity);
		if (actor.y < -2) spawn();
		if (route != null) route.display();
		var d:Vector3D = result.displacement;
		var moved:Bool = d.x * d.x + d.z * d.z > 1e-8;
		if (moved) {
			moves++;
			_model.rotationY = Math.atan2(d.x, d.z) * 180 / Math.PI;
		}
		var walking:Bool = moved && result.grounded;
		if (_walking != walking) {
			_walking = walking;
			_model.animation.crossFade(walking ? "Walk" : "Idle", 0.15);
		}
		_model.update(dt);
		_center.setTo(actor.x, actor.y + controller.height * 0.5, actor.z);
		inside = _trigger.enabled && _trigger.collider.sampleCapsule(_center, controller.radius, controller.height).separation <= 0;
	}

	public function snapshot():SceneAsset3D {
		if (_temporary.parent == null) return SceneAsset3D.parse(live.capture().toJson());
		live.root.removeChild(_temporary);
		var json:String;
		try json = live.capture().toJson() catch (error:Dynamic) {
			live.root.addChild(_temporary);
			throw error;
		}
		live.root.addChild(_temporary);
		return SceneAsset3D.parse(json);
	}

	public function dispose():Void {
		if (route != null) route.dispose();
		if (controller != null) controller.dispose();
		if (_model != null) _model.dispose();
		live.dispose();
		_world.dispose();
	}
}
