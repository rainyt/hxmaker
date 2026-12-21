package;

import hx.display.Box;
import hx.display.Label;
import hx.display.Quad;
import hx.display.TextFormat;
import hx.display3d.Camera3D;
import hx.display3d.Mesh3D;
import hx.display3d.Scene3D;
import hx.events.MouseEvent;
import hx.effect3d.ParticleSystem3D;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.light.Environment3D;
import hx.light.PointLight3D;

/** 所有开关都作用于同一个三维场景，可直接比较各绘制阶段的开销。 */
class LightingPanel extends Box {
	private var _scene:Scene3D;
	private var _cube:hx.material3d.CubeTexture3D;
	private var _skyMode:Int = 1;
	private var _rotateSky:Bool = false;
	private var _particles:ParticleSystem3D;
	private var _effects:Bool = false;
	private var _camera:Camera3D;
	private var _env:Environment3D = new Environment3D();
	private var _key:PointLight3D = new PointLight3D(0x69baff, 14, 6);
	private var _rim:PointLight3D = new PointLight3D(0xff8052, 18, 6);
	private var _floor:Mesh3D;
	private var _lights:Bool = true;
	private var _on:Bool = true;
	private var _shadow:Int = 2;
	private var _sunSide:Int = 1;
	private var _labels:Array<Label> = [];
	private var _fills:Array<Quad> = [];

	public function new(scene:Scene3D, camera:Camera3D) {
		super();
		_scene = scene;
		_camera = camera;
		_floor = new Mesh3D(Geometry3D.plane(70, 70), 0x455468);
		_floor.rotationX = -90;
		_floor.y = -1.615;
		_floor.pickable = _floor.castShadow = false;
		_floor.material.roughness = 0.84;
		scene.addChild(_floor);
		_env.sun.shadowExtent = 10;
		_env.sun.shadowResolution = 512;
		_env.sun.intensity = 3.6;
		_env.sun.shadowStrength = 0.82;
		_env.sun.shadowBias = 0.0017;
		_env.skyEnabled = true;
		_env.skyColor = 0x071324;
		_env.horizonColor = 0x192950;
		_env.fogColor = 0x22304a;
		_env.fogStart = 9;
		_env.fogEnd = 23;
		_env.ambientIntensity = 0.56;
		_env.bloomThreshold = 0.74;
		_key.position.setTo(-3.5, 2.4, 1.6);
		_rim.position.setTo(3.8, 2.5, -0.8);
		_rim.direction = new Vector3D(-0.6, -1, 0.45);
		_rim.innerAngle = 24;
		_rim.outerAngle = 45;
		#if (js && html5 && !wechat)
		var query:js.html.URLSearchParams = new js.html.URLSearchParams(js.Browser.window.location.search);
		if (query.get("sky") == "cube") _skyMode = 2;
		_rotateSky = query.get("spin") == "on";
		var yaw:Float = Std.parseFloat(query.get("yaw") ?? "0");
		if (Math.isFinite(yaw)) _env.skyRotationY = yaw;
		_on = query.get("lighting") != "off";
		_shadow = query.get("shadow") == "off" ? 0 : query.get("shadow") == "hard" ? 1 : 2;
		_effects = query.get("particles") == "on";
		if (query.get("bloom") == "on") _env.bloomStrength = 0.9;
		#end
		for (index in 0...8) {
			var item:Box = new Box();
			item.x = index * 77;
			item.width = 73;
			item.height = 30;
			item.mouseChildren = false;
			item.mouseClickEnabled = true;
			var fill:Quad = new Quad(73, 30, 0x1e344c);
			var caption:Label = new Label("", new TextFormat(null, 14, 0xffffff));
			caption.x = 8;
			caption.y = 4;
			_labels.push(caption);
			_fills.push(fill);
			item.background = fill;
			item.addChild(caption);
			item.addEventListener(MouseEvent.CLICK, (_:MouseEvent) -> toggle(index));
			addChild(item);
		}
	}

	private function toggle(index:Int):Void {
		switch (index) {
			case 0: _on = !_on;
			case 1: _shadow = (_shadow + 1) % 3;
			case 2: _sunSide = -_sunSide;
			case 3: _lights = !_lights;
			case 4: _skyMode = (_skyMode + 1) % 3;
			case 5: _env.fogEnd = _env.fogEnd > 0 ? 0 : 23;
			case 7: _effects = !_effects;
			case 6: _env.bloomStrength = _env.bloomStrength > 0 ? 0 : 0.9;
		}
		if (index != 0) _on = true;
		show(true);
	}

	private function caption(index:Int, title:String, enabled:Bool):Void {
		_labels[index].data = title;
		_fills[index].data = enabled && _on ? 0x146763 : 0x223850;
	}

	public function updateSky(dt:Float):Void {
		if (_rotateSky && _skyMode == 2 && _on) _env.skyRotationY = (_env.skyRotationY + dt * 12) % 360;
	}

	public function show(active:Bool):Void {
		if (_skyMode == 2 && _cube == null) _cube = SampleSky.create();
		_env.skyEnabled = _skyMode != 0;
		_env.skyCube = _skyMode == 2 ? _cube : null;
		visible = active;
		_env.sun.direction.setTo(_sunSide * 0.82, -1.1, -0.62);
		_env.sun.shadows = _shadow != 0;
		_env.sun.softShadows = _shadow == 2;
		_env.lights.resize(0);
		if (_lights) {
			_env.addLight(_key);
			_env.addLight(_rim);
		}
		caption(0, "实时光照", true);
		caption(1, ["关闭阴影", "硬阴影", "柔和阴影"][_shadow], _shadow > 0);
		caption(2, _sunSide > 0 ? "左侧主光" : "右侧主光", true);
		caption(3, "局部光源", _lights);
		caption(4, ["关闭天空", "渐变天空", "六面天空"][_skyMode], _env.skyEnabled);
		caption(5, "距离雾效", _env.fogEnd > 0);
		caption(6, "高光泛光", _env.bloomStrength > 0);
		caption(7, "粒子拖尾", _effects);
		if (_effects && _particles == null) _particles = new ParticleSystem3D(180);
		_scene.particles = active && _on && _effects ? _particles : null;
		if (_scene.particles == null && _particles != null) _particles.clear();
		_floor.visible = active && _on;
		_scene.environment = _floor.visible ? _env : null;
		_camera.setPosition(0, _floor.visible ? 1.45 : 0, _floor.visible ? 7.5 : 6.5);
		_camera.lookAt(new Vector3D(0, 0.08 * (_floor.visible ? 1 : 0), 0));
		_scene.requestRender();
	}
}
