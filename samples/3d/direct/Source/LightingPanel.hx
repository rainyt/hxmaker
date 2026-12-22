package;

import hx.display.Box;
import hx.display.Label;
import hx.display.Quad;
import hx.display.TextFormat;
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
	private var _cube2:hx.material3d.CubeTexture3D;
	private var _skyMode:Int = 1;
	private var _mix:Int = 0;
	private var _clouds:String = "off";
	private var _sunPreset:String = "off";
	private var _moonPreset:String = "off";
	private var _sunAuto:Bool = true;
	private var _moonAuto:Bool = true;
	private var _mixAuto:Bool = true;
	private var _rotateSky:Bool = false;
	private var _particles:ParticleSystem3D;
	private var _effects:Bool = false;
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

	public function new(scene:Scene3D) {
		super();
		_scene = scene;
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
		var rawSky:String = SafeWeb.query("sky");
		if (rawSky == "off") _skyMode = 0;
		else if (rawSky == "gradient") _skyMode = 1;
		else if (rawSky == "cube") _skyMode = 2;
		else if (rawSky == "procedural") _skyMode = 3;
		else if (rawSky == "blend") _skyMode = 4;
		var rawMix:String = SafeWeb.query("mix");
		var mixValue:Null<Int> = rawMix == null ? null : Std.parseInt(rawMix);
		if (mixValue != null) {
			_mix = mixValue < 0 ? 0 : mixValue > 100 ? 100 : mixValue;
			_mixAuto = false;
		} else if (_skyMode == 4) _mix = 50;
		var rawClouds:String = SafeWeb.query("clouds");
		if (rawClouds == "off" || rawClouds == "low" || rawClouds == "high") _clouds = rawClouds;
		var rawSun:String = SafeWeb.query("sun");
		if (rawSun == "off" || rawSun == "follow" || rawSun == "noon" || rawSun == "dusk") _sunPreset = rawSun;
		else if (rawSun == null && (_skyMode == 3 || _skyMode == 4)) _sunPreset = "dusk";
		_sunAuto = rawSun == null;
		var rawMoon:String = SafeWeb.query("moon");
		if (rawMoon == "off" || rawMoon == "night" || rawMoon == "follow") _moonPreset = rawMoon;
		else if (rawMoon == null && (_skyMode == 3 || _skyMode == 4)) _moonPreset = "night";
		_moonAuto = rawMoon == null;
		_rotateSky = SafeWeb.query("spin") == "on";
		var rawYaw:String = SafeWeb.query("yaw");
		var yaw:Float = rawYaw == null ? 0 : Std.parseFloat(rawYaw);
		if (Math.isFinite(yaw)) _env.skyRotationY = yaw;
		_on = SafeWeb.query("lighting") != "off";
		var shadow:String = SafeWeb.query("shadow");
		_shadow = shadow == "off" ? 0 : shadow == "hard" ? 1 : 2;
		_effects = SafeWeb.query("particles") == "on";
		if (SafeWeb.query("bloom") == "on") _env.bloomStrength = 0.9;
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
			case 4:
				_skyMode = (_skyMode + 1) % 5;
				if (_skyMode == 3 || _skyMode == 4) {
					if (_sunAuto && _sunPreset == "off") _sunPreset = "dusk";
					if (_moonAuto && _moonPreset == "off") _moonPreset = "night";
					if (_skyMode == 4 && _mixAuto && _mix == 0) _mix = 50;
				} else {
					// 自动补上的日月在切回原渐变/六面/关闭时取消；URL 显式预设保持不变。
					if (_sunAuto) _sunPreset = "off";
					if (_moonAuto) _moonPreset = "off";
				}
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
		if (!visible || !_on || _env == null) return;
		if (_rotateSky && _skyMode >= 2) _env.skyRotationY = (_env.skyRotationY + dt * 12) % 360;
		SampleSky.animateSky(_env, dt);
	}

	public function show(active:Bool):Void {
		if ((_skyMode == 2 || _skyMode == 4) && _cube == null) _cube = SampleSky.create();
		if (_skyMode == 4 && _mix > 0 && _cube2 == null) _cube2 = SampleSky.createSecond();
		_env.skyColor = 0x071324;
		_env.horizonColor = 0x192950;
		_env.skyEnabled = _skyMode != 0;
		SampleSky.applySky(_env, SampleSky.keys[_skyMode], _mix, _clouds, _sunPreset, _moonPreset, _env.skyRotationY, _cube, _cube2);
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
		caption(4, SampleSky.labels[_skyMode], _env.skyEnabled);
		caption(5, "距离雾效", _env.fogEnd > 0);
		caption(6, "高光泛光", _env.bloomStrength > 0);
		caption(7, "粒子拖尾", _effects);
		if (_effects && _particles == null) _particles = new ParticleSystem3D(180);
		_scene.particles = active && _on && _effects ? _particles : null;
		if (_scene.particles == null && _particles != null) _particles.clear();
		_floor.visible = active && _on;
		_scene.environment = _floor.visible ? _env : null;
		_scene.requestRender();
	}
}
