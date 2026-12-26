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
import hx.light.ReflectionProbe3D;
import hx.material3d.Texture3D;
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
	private var _stars:Bool = false;
	private var _atmosphere:Bool = false;
	private var _starDensity:Int = 55;
	private var _sunHeight:Int = SampleSky.NO_SUN_HEIGHT;
	private var _volume:String = "off";
	private var _cloudShadow:Bool = false;
	private var _volumeCoverage:Int = 55;
	private var _sunAuto:Bool = true;
	private var _moonAuto:Bool = true;
	private var _starsAuto:Bool = true;
	private var _atmosphereAuto:Bool = true;
	private var _sunHeightAuto:Bool = true;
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
	private var _iblEnabled:Bool = false;
	private var _normalEnabled:Bool = false;
	private var _probeEnabled:Bool = false;
	private var _useStudioSky:Bool = false;
	private var _probe:ReflectionProbe3D;
	private var _featureMeshes:Array<Mesh3D> = [];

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
		else if (rawSky == "night") _skyMode = 5;
		else if (rawSky == "sunset") _skyMode = 6;
		else if (rawSky == "day") _skyMode = 7;
		_iblEnabled = SafeWeb.query("ibl") == "on";
		_normalEnabled = SafeWeb.query("normal") == "on";
		_probeEnabled = SafeWeb.query("probe") == "on";
		if (_iblEnabled) {
			_env.ibl = SampleIBL.studioIbl(128, 16);
			_env.iblEnabled = true;
			var rawDiffuse:String = SafeWeb.query("diffuse");
			var diffuseValue:Float = rawDiffuse == null ? 100 : Std.parseFloat(rawDiffuse);
			if (Math.isFinite(diffuseValue)) _env.iblDiffuseIntensity = Math.max(0, Math.min(200, diffuseValue)) / 100;
			var rawSpecular:String = SafeWeb.query("specular");
			var specularValue:Float = rawSpecular == null ? 100 : Std.parseFloat(rawSpecular);
			if (Math.isFinite(specularValue)) _env.iblSpecularIntensity = Math.max(0, Math.min(200, specularValue)) / 100;
			_env.ambientIntensity = 0.4;
			if (rawSky == null) {
				_skyMode = 2;
				_useStudioSky = true;
			}
		}
		if (_probeEnabled) {
			_probe = new ReflectionProbe3D(SampleIBL.probeCube(), 128, 16);
			_probe.center.setTo(-2.25, -0.55, 0.35);
			_probe.halfExtents.setTo(2.5, 1.75, 1.7);
			_probe.edgeBlend = 0.16;
			_probe.bake();
			scene.addReflectionProbe(_probe);
		}
		var toonQuery:Bool = SafeWeb.query("toon") == "on";
		var lightmapQuery:Bool = SafeWeb.query("lightmap") == "on";
		var vertexColorQuery:Bool = SafeWeb.query("vertexColor") == "on";
		var customQuery:Bool = SafeWeb.query("custom") == "on";
		if (lightmapQuery || vertexColorQuery || customQuery) {
			var stage:Mesh3D = new Mesh3D(SampleToon.floorGeometry(10.0, 8.0), 0xffffff);
			stage.rotationX = -90;
			stage.y = -1.60;
			stage.castShadow = false;
			stage.pickable = false;
			stage.material.metallic = 0;
			stage.material.roughness = 0.6;
			stage.material.toon = toonQuery;
			stage.material.useVertexColor = vertexColorQuery;
			if (lightmapQuery) {
				stage.material.lightmapTexture = SampleToon.lightmapTexture();
				stage.material.lightmapUV = 1;
				stage.material.lightmapStrength = 0.95;
			}
			if (customQuery) SampleToon.applyCustom(stage.material, 0.2);
			_featureMeshes.push(stage);
			scene.addChild(stage);
		}
		if (_iblEnabled || _normalEnabled || _probeEnabled) {
			var geometry:Geometry3D = SampleIBL.uvSphere(0.62, 40, 22);
			for (i in 0...2) {
				var sphere:Mesh3D = new Mesh3D(geometry, i == 0 ? 0xe7eaef : 0xd4dbe3);
				sphere.setPosition(i == 0 ? -3.55 : 3.55, -0.98, 0.55);
				sphere.material.metallic = i == 0 ? 1 : 0.0;
				sphere.material.roughness = i == 0 ? 0.22 : 0.34;
				if (_normalEnabled) {
					sphere.material.normalTexture = SampleIBL.normalTexture();
					sphere.material.normalScale = 1.25;
				}
				sphere.castShadow = true;
				_featureMeshes.push(sphere);
				scene.addChild(sphere);
			}
		}
		var skyMode:String = SampleSky.keys[_skyMode];
		var rawMix:String = SafeWeb.query("mix");
		var mixValue:Null<Int> = rawMix == null ? null : Std.parseInt(rawMix);
		if (mixValue != null) {
			_mix = mixValue < 0 ? 0 : mixValue > 100 ? 100 : mixValue;
			_mixAuto = false;
		} else if (_skyMode == 4) _mix = 50;
		var rawClouds:String = SafeWeb.query("clouds");
		if (rawClouds == "off" || rawClouds == "low" || rawClouds == "high") _clouds = rawClouds;
		var rawSun:String = SafeWeb.query("sun");
		if (rawSun == "off" || rawSun == "follow" || rawSun == "noon" || rawSun == "dusk") {
			_sunPreset = rawSun;
			_sunAuto = false;
		} else if (rawSun == null) {
			_sunPreset = SampleSky.modeSunPreset(skyMode);
			_sunAuto = true;
		} else _sunAuto = false;
		var rawMoon:String = SafeWeb.query("moon");
		if (rawMoon == "off" || rawMoon == "night" || rawMoon == "follow") {
			_moonPreset = rawMoon;
			_moonAuto = false;
		} else if (rawMoon == null) {
			_moonPreset = SampleSky.modeMoonPreset(skyMode);
			_moonAuto = true;
		} else _moonAuto = false;
		var rawStars:String = SafeWeb.query("stars");
		if (rawStars == "on" || rawStars == "off") {
			_stars = rawStars == "on";
			_starsAuto = false;
		} else {
			_stars = SampleSky.modeStars(skyMode);
			_starsAuto = true;
		}
		var rawAtmosphere:String = SafeWeb.query("atmosphere");
		if (rawAtmosphere == "on" || rawAtmosphere == "off") {
			_atmosphere = rawAtmosphere == "on";
			_atmosphereAuto = false;
		} else {
			_atmosphere = SampleSky.modeAtmosphere(skyMode);
			_atmosphereAuto = true;
		}
		var rawDensity:String = SafeWeb.query("starDensity");
		var densityValue:Null<Int> = rawDensity == null || rawDensity == "" ? null : Std.parseInt(rawDensity);
		if (densityValue != null) _starDensity = densityValue < 0 ? 0 : densityValue > 100 ? 100 : densityValue;
		var rawHeight:String = SafeWeb.query("sunHeight");
		var heightValue:Null<Int> = rawHeight == null || rawHeight == "" ? null : Std.parseInt(rawHeight);
		if (heightValue != null) {
			_sunHeight = heightValue == SampleSky.NO_SUN_HEIGHT ? heightValue : heightValue < -90 ? -90 : heightValue > 90 ? 90 : heightValue;
			_sunHeightAuto = false;
		} else {
			_sunHeight = SampleSky.modeSunHeight(skyMode);
			_sunHeightAuto = true;
		}
		// URL 显式指定可见日轮且未给高度时，保留日轮预设方向而不是叠加模式默认高度。
		if (!_sunAuto && _sunPreset != "off" && _sunHeightAuto) _sunHeight = SampleSky.NO_SUN_HEIGHT;
		var rawVolume:String = SafeWeb.query("volume");
		if (rawVolume == "off" || rawVolume == "low" || rawVolume == "high") _volume = rawVolume;
		var rawCloudShadow:String = SafeWeb.query("cloudShadow");
		if (rawCloudShadow == "on") _cloudShadow = true;
		else if (rawCloudShadow == "off") _cloudShadow = false;
		var rawCoverage:String = SafeWeb.query("volumeCoverage");
		var coverageValue:Null<Int> = rawCoverage == null || rawCoverage == "" ? null : Std.parseInt(rawCoverage);
		if (coverageValue != null) _volumeCoverage = coverageValue < 0 ? 0 : coverageValue > 100 ? 100 : coverageValue;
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
				_skyMode = (_skyMode + 1) % SampleSky.keys.length;
				_useStudioSky = false;
				var mode:String = SampleSky.keys[_skyMode];
				// 未显式覆盖的日月、星空、大气与太阳高度随天空预设切换；URL 显式值保持不变。
				if (_sunAuto) _sunPreset = SampleSky.modeSunPreset(mode);
				if (_moonAuto) _moonPreset = SampleSky.modeMoonPreset(mode);
				if (_starsAuto) _stars = SampleSky.modeStars(mode);
				if (_atmosphereAuto) _atmosphere = SampleSky.modeAtmosphere(mode);
				if (_sunHeightAuto) _sunHeight = SampleSky.modeSunHeight(mode);
				if (_skyMode == 4 && _mixAuto && _mix == 0) _mix = 50;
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
		if (!_useStudioSky && (_skyMode == 2 || _skyMode == 4) && _cube == null) _cube = SampleSky.create();
		if (_skyMode == 4 && _mix > 0 && _cube2 == null) _cube2 = SampleSky.createSecond();
		_env.skyColor = 0x071324;
		_env.horizonColor = 0x192950;
		_env.skyEnabled = _skyMode != 0;
		// 先恢复示例主光方向；P3 体积云启用时 SampleSky 会按预设太阳方向对齐主光。
		_env.sun.direction.setTo(_sunSide * 0.82, -1.1, -0.62);
		var skyMode:String = SampleSky.keys[_skyMode];
		var procedural:Bool = SampleSky.isProcedural(skyMode);
		var useVolume:Bool = procedural && _volume != "off";
		SampleSky.applySky(_env, skyMode, _mix, _clouds, _sunPreset, _moonPreset, _env.skyRotationY, _cube, _cube2,
			procedural && _stars, procedural && _atmosphere, procedural ? _starDensity : 55,
			procedural ? _sunHeight : SampleSky.NO_SUN_HEIGHT,
			useVolume ? _volume : "off", useVolume && _cloudShadow, _volumeCoverage);
		if (_useStudioSky) {
			_env.skyEnabled = true;
			_env.sky = null;
			_env.skyTexture = null;
			_env.skyCube = SampleIBL.studioCube();
			_env.skyRotationY = 0;
		}
		visible = active;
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
		for (mesh in _featureMeshes) mesh.visible = active && _on;
		if (_probe != null) _probe.enabled = active && _on && _probeEnabled;
		_scene.environment = _floor.visible ? _env : null;
		_scene.requestRender();
	}
}
