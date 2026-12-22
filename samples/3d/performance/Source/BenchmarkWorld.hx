package;

import hx.assets.ModelAsset;
import hx.animation3d.AnimationLod3D;
import hx.material3d.CubeTexture3D;
import hx.core.Hxmaker;
import hx.display.Box;
import hx.display.Label;
import hx.display.Quad;
import hx.display.Stage;
import hx.display.TextFormat;
import hx.display3d.Camera3D;
import hx.display3d.Mesh3D;
import hx.display3d.Model3D;
import hx.display3d.Scene3D;
import hx.effect3d.ParticleSystem3D;
import hx.geom.Rectangle;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.light.Environment3D;
import hx.light.Sky3D;
import hx.light.PointLight3D;
import hx.material3d.Material3D;
import hx.render3d.RenderProfile3D;
import hx.render3d.SceneQuality3D;
import hx.render3d.PickResult3D;

/** 只在切换负载时构建场景。固定模型、布局和初始动作相位，不使用随机数。 */
class BenchmarkWorld {
	public var scene(default, null):Scene3D = new Scene3D();
	public var config(default, null):CaseConfig;
	public var animationMs(default, null):Float = 0;
	public var cycles(default, null):Int = 0;
	public var route(default, null):RegionRoute;
	public var recycling:Bool = false;
	public var emptyPhase(default, null):Bool = false;
	private var _cube:CubeTexture3D;
	private var _secondCube:CubeTexture3D;
	private var _env:Environment3D;
	private var _poseLod:AnimationLod3D;
	private var _camera:Camera3D = new Camera3D();
	public var orbit(default, null):OrbitPreview;
	private var _asset:ModelAsset;
	private var _repeated:RepeatedGeometry;
	private var _actors:Array<Model3D> = [];
	private var _stage:Stage;
	private var _overlay:Box;
	private var _cursor:Quad;
	private var _elapsed:Float = 0;
	private var _particleIndex:Int = 0;
	private var _cycleFrame:Int = 0;
	private var _colors:Array<Int> = [0x58c8b0, 0x3779be, 0xfda65c, 0x8da6db, 0x40a6c1, 0xe9d9a6];

	public function new(stage:Stage, asset:ModelAsset) {
		_stage = stage;
		_asset = asset;
		orbit = new OrbitPreview(stage, scene, _camera);
		orbit.onClick = pick;
		scene.onUpdate = update;
		Hxmaker.setScene3D(scene, _camera);
	}

	/** 仅在手动点击时查询，避免影响连续帧采样。 */
	private function pick(x:Float, y:Float):Void {
		if (config == null || !Cases.repeated(config.kind)) return;
		var start:Float = RenderProfile3D.now();
		var hit:PickResult3D = scene.pick(_camera, x, y, _stage.stageWidth, _stage.stageHeight);
		var elapsed:Float = RenderProfile3D.now() - start;
		var result:String = "无命中";
		if (hit != null) {
			result = '三角形 ${hit.triangle} · LOD ${hit.mesh.lodLevel}';
			if (hit.instanceIndex >= 0) result += ' · 实例 ${hit.instanceIndex}';
			if (hit.partIndex >= 0) result += ' · 部件 ${hit.partIndex}';
		}
		Panel.text("status", result + " · 拾取 " + Panel.fmt(elapsed, 3) + " ms");
	}

	private function releaseActors():Void {
		for (actor in _actors) actor.dispose();
		_actors.resize(0);
	}

	private function clear():Void {
		scene.root.spatialIndexEnabled = false;
		_poseLod = null;
		releaseActors();
		scene.root.removeChildren();
		if (_overlay != null) {
			_stage.removeChild(_overlay);
			_overlay.dispose();
			_overlay = null;
			_cursor = null;
		}
		route = null;
		scene.gpuCache = null;
		_repeated = null;
		scene.particles = null;
		scene.environment = null;
		_env = null;
		scene.quality = null;
	}

	public function rebind():Void {
		Hxmaker.setScene3D(null);
		Hxmaker.setScene3D(scene, _camera);
	}

	public function configure(value:CaseConfig):Void {
		// 跨区对照在预热前重建设备缓存，防止上一组的闲置对象进入下一组。
		if (route != null || value.kind == "zones") rebind();
		clear();
		config = value;
		_elapsed = 0;
		_particleIndex = _cycleFrame = cycles = 0;
		recycling = emptyPhase = false;
		scene.useIndices = value.indexed;
		scene.quality = switch (value.quality) {
			case "low": SceneQuality3D.low();
			case "medium": SceneQuality3D.medium();
			case "high": SceneQuality3D.high();
			case "auto": SceneQuality3D.auto();
			default: null;
		};
		scene.root.spatialIndexEnabled = value.spatial;
		scene.stats.profile.gpuEnabled = value.gpuTimer;
		scene.batchMode = switch (value.batch) {
			case "off": OFF;
			case "material": MATERIAL;
			default: MULTI_TEXTURE;
		};
		var actors:Bool = Cases.actor(value.kind);
		var culling:Bool = value.kind == "culling";
		var cols:Int = value.kind == "sky" ? 3 : Std.int(Math.min(value.count, Math.ceil(Math.sqrt(value.count * (actors ? 2.25 : 1.78)))));
		var rows:Int = Std.int(Math.ceil(value.count / cols));
		var span:Float = actors ? Math.max(cols * 2.68, 6.4) : culling ? 13 : Math.max(6, cols * 1.24);
		var height:Float = actors ? Math.max(span / 1.7778, 4.1 + (rows - 1) * 3.27) : span / 1.7778 + 1.4;
		if (value.pose == "lod") _poseLod = new AnimationLod3D(height * 1.55, height * 1.95);
		var cloudScene:Bool = value.kind == "clouds";
		_camera.fieldOfView = value.perspective && value.kind != "sky" && !cloudScene ? 46 : 60;
		_camera.orthographicHeight = value.perspective ? 0 : height;
		_camera.far = 2000;
		var tilt:Float = actors ? 0.85 : 1.3;
		var aim:Float = actors ? 1.45 : cloudScene ? 2.5 : 0;
		if (value.kind == "sky") _camera.setPosition(0, 0, 5);
		else if (cloudScene) _camera.setPosition(0, 1.5, 9);
		else if (value.perspective) _camera.setPosition(0, aim + (actors ? 0.21 : 0.36) * height, height * 1.65);
		else _camera.setPosition(0, aim + tilt * height, height * 1.5);
		_camera.lookAt(new Vector3D(0, aim, 0));
		scene.addChild(_camera);
		if (value.lighting && value.kind != "particles" && value.kind != "empty") {
			var env:Environment3D = new Environment3D();
			env.sun.direction.setTo(0.64, -1.4, -0.76);
			env.sun.shadowResolution = value.shadow;
			env.sun.shadows = value.shadow > 0;
			env.sun.shadowExtent = height * 2.45;
			env.sun.shadowBias = 0.0015;
			env.sun.intensity = 3.8;
			env.ambientIntensity = 0.62;
			env.skyColor = 0x132236;
			env.horizonColor = 0x334963;
			env.bloomStrength = value.bloom ? 0.75 : 0;
			if (cloudScene) {
				env.ambientIntensity = 0.46;
				env.sun.color = 0xfff2dd;
				env.sun.intensity = 4.4;
			}
			var count:Int = Cases.lights(value);
			if (count >= 1) {
				var fill:PointLight3D = new PointLight3D(0x68e2ff, 15, 10);
				fill.position.setTo(-3, 4, 2);
				env.addLight(fill);
			}
			if (count >= 2) {
				var rim:PointLight3D = new PointLight3D(0xffa46b, 12, 8);
				rim.position.setTo(4.2, 3.2, -1.5);
				env.addLight(rim);
			}
			applyEnvironmentSky(env, value);
			_env = env;
			scene.environment = env;
		}
		if (value.kind == "sky") {
			// 留出地平线，使用同一组前景比较三种背景的开销。
			var geometry:Geometry3D = Geometry3D.sphere(0.72, 36, 24);
			for (i in 0...value.count) {
				var sphere:Mesh3D = new Mesh3D(geometry, _colors[i]);
				sphere.setPosition((i - (value.count - 1) * 0.5) * 1.8, -1.2, 0);
				sphere.material.metallic = i * 0.38;
				sphere.material.roughness = 0.2 + i * 0.22;
				scene.addChild(sphere);
			}
		} else if (cloudScene) {
			var ground:Mesh3D = new Mesh3D(Geometry3D.plane(120, 120), 0xd2dae2);
			ground.rotationX = -90;
			ground.y = -1;
			ground.castShadow = false;
			ground.material.roughness = 0.9;
			ground.material.metallic = 0;
			scene.addChild(ground);
			var sphereGeometry:Geometry3D = Geometry3D.sphere(0.85, 28, 20);
			for (i in 0...value.count) {
				var sphere:Mesh3D = new Mesh3D(sphereGeometry, _colors[i % 6]);
				sphere.setPosition((i - (value.count - 1) * 0.5) * 2.6, -0.12 + (i % 2) * 0.24, 1.2 - (i % 2) * 1.8);
				sphere.material.roughness = 0.28 + i * 0.12;
				sphere.material.metallic = i * 0.2;
				scene.addChild(sphere);
			}
		} else if (value.kind == "zones") {
			route = new RegionRoute(scene, _camera, value, orbit);
			addOverlay();
		} else if (actors) {
			if (value.kind != "cycle") {
				var floor:Mesh3D = new Mesh3D(Geometry3D.plane(height * 4, height * 6), 0x293a4c);
				floor.rotationX = -90;
				floor.y = -0.025;
				floor.castShadow = false;
				floor.material.roughness = 0.86;
				scene.addChild(floor);
			}
			createActors();
			if (value.kind == "mixed") addOverlay();
		} else if (value.kind == "particles") {
			_camera.setPosition(0, 0, 9);
			_camera.rotationX = 0;
			_camera.rotationY = 0;
			_camera.orthographicHeight = 7;
			scene.particles = new ParticleSystem3D(value.count);
			fillParticles(true);
		} else if (value.kind != "empty") {
			_repeated = new RepeatedGeometry(scene, value, cols, rows);
		}
		if (route == null) {
			var floor:Bool = (actors && value.kind != "cycle") || value.kind == "crops";
			orbit.home(0, aim, 0, cloudScene ? -25 : floor ? 1 : -88);
		}
		scene.requestRender();
	}

	private function applyEnvironmentSky(env:Environment3D, value:CaseConfig):Void {
		var skyMode:String = Cases.sky(value);
		env.skyEnabled = skyMode != "off";
		env.skyRotationY = value.yaw;
		env.skyColor = 0x132236;
		env.horizonColor = 0x334963;
		env.skyCube = null;
		env.skyTexture = null;
		env.sun.direction.setTo(0.64, -1.4, -0.76);
		// 保留 env.sky 供 SampleSky 读取并延续云偏移，随后由 SampleSky 自行替换。
		var primary:CubeTexture3D = null;
		var secondary:CubeTexture3D = null;
		if (skyMode == "cube" || skyMode == "blend") {
			if (_cube == null) _cube = SampleSky.create();
			primary = _cube;
			if (skyMode == "blend" && Cases.mix(value) > 0) {
				if (_secondCube == null) _secondCube = SampleSky.createSecond();
				secondary = _secondCube;
			}
		}
		SampleSky.applySky(env, skyMode, Cases.mix(value), Cases.clouds(value), Cases.sunPreset(value), Cases.moonPreset(value),
			value.yaw, primary, secondary, Cases.stars(value), Cases.atmosphere(value), Cases.starDensity(value), Cases.sunHeight(value),
			Cases.volume(value), Cases.cloudShadow(value), Cases.volumeCoverage(value), value.kind == "clouds");
	}

	/** 只更新天空参数，不重建场景和前景，也不重置镜头；适用于存在环境的非天空场景。 */
	public function updateSky(value:CaseConfig):Bool {
		if (scene.environment == null || config == null || config.kind != value.kind) return false;
		_env = scene.environment;
		applyEnvironmentSky(_env, value);
		config = value;
		scene.requestRender();
		return true;
	}

	/** 混合滑块高频路径：只改现有 Sky3D.blend，必要时懒加载第二张天空图。 */
	public function updateSkyBlend(mixPercent:Int):Bool {
		if (scene.environment == null || config == null || Cases.sky(config) != "blend") return false;
		var env:Environment3D = scene.environment;
		var sky:Sky3D = env.sky;
		if (sky == null || sky.procedural) return false;
		var mix:Int = mixPercent < 0 ? 0 : mixPercent > 100 ? 100 : mixPercent;
		if (_cube == null) _cube = SampleSky.create();
		env.skyCube = _cube;
		if (mix > 0) {
			if (_secondCube == null) _secondCube = SampleSky.createSecond();
			if (sky.secondCube == null) sky.secondCube = _secondCube;
		}
		sky.blend = mix / 100;
		config.mix = mix;
		scene.requestRender();
		return true;
	}

	/** 体积覆盖滑块高频路径：只改已有 VolumeClouds3D.coverage，不重建场景、镜头或风相位。 */
	public function updateSkyVolumeCoverage(percent:Int):Bool {
		if (scene.environment == null || config == null) return false;
		var sky:Sky3D = scene.environment.sky;
		if (sky == null || sky.volume == null) return false;
		var coverage:Int = percent < 0 ? 0 : percent > 100 ? 100 : percent;
		sky.volume.coverage = coverage / 100;
		config.volumeCoverage = coverage;
		scene.requestRender();
		return true;
	}

	/** 星密度滑块高频路径：只更新现有 Sky3D.starDensity，避免重建场景或创建 Sky3D。 */
	public function updateSkyStarDensity(densityPercent:Int):Bool {
		if (scene.environment == null || config == null) return false;
		var env:Environment3D = scene.environment;
		var sky:Sky3D = env.sky;
		if (sky == null) return false;
		var density:Int = densityPercent < 0 ? 0 : densityPercent > 100 ? 100 : densityPercent;
		sky.starDensity = density / 100;
		config.starDensity = density;
		scene.requestRender();
		return true;
	}

	private function createActors():Void {
		var cols:Int = Std.int(Math.min(config.count, Math.ceil(Math.sqrt(config.count * 2.25))));
		var rows:Int = Math.ceil(config.count / cols);
		for (i in 0...config.count) {
			var model:Model3D = _asset.instantiate();
			var row:Int = Std.int(i / cols);
			var rowSize:Int = Std.int(Math.min(cols, config.count - row * cols));
			model.setPosition((i % cols - (rowSize - 1) / 2) * 2.54, 0, (row - (rows - 1) / 2) * 6.6);
			model.rotationY = 13;
			model.gpuSkinning = config.skin == "gpu";
			model.animation.play(i % 3 == 0 ? "Idle" : "Walk");
			if (config.pose == "shared" && i >= 2) model.poseSource = _actors[i % 3 == 0 ? 0 : 1];
			if (config.pose != "sync" && config.pose != "shared")
				model.animation.seek(model.animation.duration * ((i * 37) % 97) / 97);
			_actors.push(model);
			scene.addChild(model);
		}
	}

	private function addOverlay():Void {
		_overlay = new Box();
		_overlay.maskRect = new Rectangle(0, 0, 960, 540);
		_stage.addChild(_overlay);
		if (route != null) {
			var panel:Quad = new Quad(960, 96, 0x071421);
			panel.y = 444;
			panel.alpha = 0.87;
			_overlay.addChild(panel);
		}
		for (i in 0...128) {
			var q:Quad = new Quad(5, 8 + i % 6 * 2, _colors[i % 6]);
			q.x = 32 + i * 7;
			q.y = 496;
			_overlay.addChild(q);
		}
		_cursor = new Quad(5, 28, 0xfaffff);
		_cursor.x = 32;
		_cursor.y = 490;
		_overlay.addChild(_cursor);
		var label:Label = new Label("二维界面  /  128 个色块与遮罩", new TextFormat(null, 16, 0xffffff));
		label.x = 32;
		label.y = 458;
		_overlay.addChild(label);
	}

	private function fillParticles(initial:Bool):Void {
		var p:ParticleSystem3D = scene.particles;
		while (p.count < config.count) {
			var i:Int = _particleIndex++;
			var t:Float = (i * 47 % 311) / 311;
			var a:Float = i * 2.39996;
			var r:Float = 0.45 + t * 3.5;
			p.emit(Math.cos(a) * r, Math.sin(a) * r * 0.65, t - 0.5, -Math.sin(a), Math.cos(a) * 0.65, 0,
				_colors[i % 6], 0.055 + t * 0.075, (initial ? 0.15 : 1.2) + t * 2);
		}
	}

	private function update(dt:Float):Void {
		if (config == null) return;
		_elapsed += dt;
		SampleSky.animateSky(scene.environment, dt);
		if (route != null) route.update();
		if (recycling) {
			_cycleFrame++;
			if (_cycleFrame == 4) {
				releaseActors();
				emptyPhase = true;
			} else if (_cycleFrame == 8) {
				cycles++;
				_cycleFrame = 0;
				createActors();
				emptyPhase = false;
			}
		}
		if (!config.animation) return;
		if (_actors.length > 0) {
			var start:Float = RenderProfile3D.now();
			var updates:Int = 0, reuses:Int = 0, skipped:Int = 0;
			if (_poseLod != null) _poseLod.beginFrame(_camera);
			for (actor in _actors) {
				var before:Int = actor.poseVersion;
				if (_poseLod != null) _poseLod.update(actor, dt);
				else actor.update(dt);
				if (before != actor.poseVersion) {
					if (actor.reusedPose) reuses++;
					else updates++;
				} else if (actor.animation.skippedPose) skipped++;
			}
			scene.stats.profile.addPoses(updates, reuses, skipped);
			animationMs += RenderProfile3D.now() - start;
		}
		if (_cursor != null) _cursor.x = 32 + (_elapsed * 175) % 892;
		if (config.kind == "crops") _repeated.changeOne();
		if (config.kind == "culling") orbit.followX(Math.sin(_elapsed * 0.46) * 5);
		if (scene.particles != null) {
			scene.particles.update(dt);
			fillParticles(false);
		}
	}

	/** 同一个显示帧之间可能有多次业务更新。 */
	public inline function takeAnimationMs():Float {
		var value:Float = animationMs;
		animationMs = 0;
		return value;
	}

	public function dispose():Void {
		orbit.dispose();
		Hxmaker.setScene3D(null);
		clear();
		_cube = _secondCube = null;
		scene.dispose();
	}
}
