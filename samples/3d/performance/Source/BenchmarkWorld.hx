package;

import hx.assets.ModelAsset;
import hx.animation3d.AnimationLod3D;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;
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
import hx.light.EnvironmentIBL3D;
import hx.light.ReflectionProbe3D;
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
	private var _lake:LakeGallery;
	private var _views:ViewGallery;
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
	private var _ibl:EnvironmentIBL3D;
	private var _iblProbe:ReflectionProbe3D;
	private var _iblSpheres:Array<Mesh3D> = [];
	private var _iblBaseRoughness:Array<Float> = [];
	private var _iblNormalTargets:Array<Material3D> = [];
	private var _toonMaterials:Array<Material3D> = [];
	private var _toonRimMaterials:Array<Material3D> = [];
	private var _toonOutlineMaterials:Array<Material3D> = [];
	private var _toonVertexMaterials:Array<Material3D> = [];
	private var _toonLightmapMaterials:Array<Material3D> = [];
	private var _toonCustomMaterials:Array<Material3D> = [];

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
		if (_lake != null) {
			var hit:PickResult3D = scene.pick(_camera, x, y, _stage.stageWidth, _stage.stageHeight);
			if (hit != null && (hit.mesh is hx.display3d.WaterSurface3D)) _lake.pulse(hit.point.x, hit.point.z);
			return;
		}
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
		if (_lake != null) {
			_lake.dispose();
			_lake = null;
		}
		if (_views != null) {
			_views.dispose();
			_views = null;
		}
		scene.root.spatialIndexEnabled = false;
		_poseLod = null;
		releaseActors();
		while (scene.reflectionProbes.length > 0) scene.removeReflectionProbe(scene.reflectionProbes[0]);
		_ibl = null;
		_iblSpheres.resize(0);
		_iblBaseRoughness.resize(0);
		_iblNormalTargets.resize(0);
		_toonMaterials.resize(0);
		_toonRimMaterials.resize(0);
		_toonOutlineMaterials.resize(0);
		_toonVertexMaterials.resize(0);
		_toonLightmapMaterials.resize(0);
		_toonCustomMaterials.resize(0);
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
		var iblScene:Bool = value.kind == "ibl";
		var lake:Bool = value.effects != null;
		var galleryScene:Bool = value.kind == "toon" || value.kind == "views";
		var showcase:Bool = iblScene && value.count == 6;
		// 湖岸镜头在塔尖和倒影下方都保留空隙。
		_camera.fieldOfView = lake ? 40.5 : galleryScene ? 36 : iblScene ? 38 : value.perspective && value.kind != "sky" && !cloudScene ? 46 : 60;
		_camera.orthographicHeight = galleryScene || iblScene ? 0 : value.perspective ? 0 : height;
		_camera.far = 2000;
		var tilt:Float = actors ? 0.85 : 1.3;
		var aim:Float = lake ? 0.76 : galleryScene ? 1.53 : iblScene ? (showcase ? 0.85 : 1.75) : actors ? 1.45 : cloudScene ? 2.5 : 0;
		if (lake) _camera.setPosition(0, 4.05, 13.6);
		else if (galleryScene) _camera.setPosition(0, 2.9, 7.35);
		else if (iblScene) _camera.setPosition(0, showcase ? 6.28 : 2.15, showcase ? 6.38 : 7.3);
		else if (value.kind == "sky") _camera.setPosition(0, 0, 5);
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
			if (iblScene) {
				env.sun.direction.setTo(0.56, -1.40, -0.46);
				env.sun.softShadows = true;
				env.sun.shadowStrength = 0.48;
				env.sun.shadows = value.shadow > 0;
				env.sun.shadowResolution = value.shadow;
				env.sun.shadowExtent = 8.6;
				env.sun.shadowBias = 0.0018;
				env.sun.intensity = 1.85;
				env.sun.color = 0xfff1df;
				env.ambientIntensity = 0.55;
				env.ambientColor = 0xa9bed9;
				env.groundColor = 0x493c32;
				env.exposure = 1.0;
				env.skyEnabled = true;
				env.skyCube = SampleIBL.studioCube();
				env.skyTexture = null;
				env.sky = null;
				env.skyRotationY = 0;
				env.bloomStrength = value.bloom ? 0.28 : 0;
				env.bloomThreshold = 0.90;
				env.fogStart = 0;
				env.fogEnd = 0;
			}
			if (galleryScene) {
				env.sun.direction.setTo(0.7, -1.15, -0.8);
				env.sun.softShadows = true;
				env.sun.color = 0xfff5e9;
				env.sun.intensity = 2.20;
				env.sun.shadows = value.shadow > 0;
				env.sun.shadowResolution = value.shadow;
				env.sun.shadowStrength = 0.82;
				env.sun.shadowExtent = 7.5;
				env.sun.shadowBias = 0.0025;
				env.ambientIntensity = 0.48;
				env.ambientColor = 0x88a2c8;
				env.groundColor = 0x333048;
				env.exposure = 1.0;
				env.skyEnabled = true;
				env.skyColor = 0x08162d;
				env.horizonColor = 0x233b58;
				env.skyCube = null;
				env.skyTexture = null;
				env.sky = null;
				env.skyRotationY = 0;
				env.bloomStrength = value.bloom ? 0.28 : 0;
				env.bloomThreshold = 0.9;
				env.fogStart = 0;
				env.fogEnd = 0;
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
			if (!lake && !iblScene && !galleryScene) applyEnvironmentSky(env, value);
			_env = env;
			scene.environment = env;
		}
		if (lake) {
			_lake = new LakeGallery(scene, _camera, value.effects);
		} else if (iblScene) {
			buildIblScene(scene, value);
		} else if (galleryScene) {
			buildToonScene(scene, value);
			if (value.views != null) _views = new ViewGallery(scene, _actors[0], value.views);
		} else if (value.kind == "sky") {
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
			orbit.home(0, aim, 0, lake ? 3 : galleryScene ? 2 : iblScene ? 1 : cloudScene ? -25 : floor ? 1 : -88);
		}
		if (iblScene) applyIblState(value);
		else if (galleryScene) applyToonState(value);
		scene.requestRender();
	}

	public function updateEffects(value:CaseConfig):Void {
		config = value;
		_lake.apply(value.effects);
	}

	public function updateViews(value:CaseConfig):Void {
		config = value;
		_views.apply(value.views);
	}

	private function iblSize(value:CaseConfig):Int {
		return value.quality == "low" ? 64 : value.quality == "medium" || value.quality == "auto" ? 128 : 192;
	}

	private function iblSamples(value:CaseConfig):Int {
		return value.quality == "low" ? 8 : value.quality == "medium" || value.quality == "auto" ? 16 : 24;
	}

	/** 6.2 实验场景：UV 球粗糙度梯度、法线凹凸球、镜像面板与蒙皮角色，共用同一组摄影棚环境。 */
	private function buildIblScene(scene:Scene3D, value:CaseConfig):Void {
		var width:Float = value.count == 6 ? SampleIBL.FLOOR_SIZE : 60;
		var floor:Mesh3D = new Mesh3D(Geometry3D.plane(width, width), value.count == 6 ? 0xffffff : 0x586979);
		if (value.count == 6) floor.material.texture = SampleIBL.studioFloor();
		floor.rotationX = -90;
		floor.y = 0;
		floor.castShadow = false;
		floor.material.roughness = 0.94;
		floor.material.metallic = 0;
		scene.addChild(floor);
		if (value.count == 6) {
			var geometry:Geometry3D = SampleIBL.uvSphere(0.94, 64, 40);
			var colors:Array<Int> = [0xf3f5ff, 0xf2a36a, 0xc4d5ef, 0x87d1ee, 0xffbb62, 0x0c938c];
			var metals:Array<Float> = [1, 1, 1, 1, 0.87, 0.08];
			var roughs:Array<Float> = [0.08, 0.31, 0.61, 0.11, 0.32, 0.20];
			for (i in 0...6) {
				var sphere:Mesh3D = new Mesh3D(geometry, colors[i]);
				sphere.setPosition((i % 3 - 1) * SampleIBL.SPACING, 0.94, i < 3 ? SampleIBL.BACK_Z : SampleIBL.FRONT_Z);
				sphere.material.metallic = metals[i];
				sphere.material.roughness = roughs[i];
				if (i == 4) _iblNormalTargets.push(sphere.material);
				_iblSpheres.push(sphere);
				_iblBaseRoughness.push(roughs[i]);
				scene.addChild(sphere);
			}
			return;
		}
		// 两侧共用几何和材质，右侧镜像，便于核对手性。
		var plane:Geometry3D = Geometry3D.plane(2.05, 2.65);
		for (sign in [-1, 1]) {
			var panel:Mesh3D = new Mesh3D(plane, 0xdda46e);
			panel.setPosition(2.52 * sign, 1.325, -0.32);
			panel.rotationY = -sign * 18;
			panel.scaleX = -sign;
			panel.material.metallic = 0.73;
			panel.material.roughness = 0.35;
			_iblNormalTargets.push(panel.material);
			_iblSpheres.push(panel);
			_iblBaseRoughness.push(0.35);
			scene.addChild(panel);
		}
		var robot:Model3D = _asset.instantiate();
		robot.setScale(1.0, 1.0, 1.0);
		robot.setPosition(0, 0, 0.25);
		robot.rotationY = 14;
		robot.animation.play("Idle");
		robot.animation.seek(0.2);
		robot.gpuSkinning = value.skin == "gpu";
		for (mesh in robot.meshes) {
			if (mesh.geometry.uvs != null && _iblNormalTargets.indexOf(mesh.material) < 0) _iblNormalTargets.push(mesh.material);
			mesh.castShadow = true;
		}
		scene.addChild(robot);
		_actors.push(robot);
	}

	/** 显式应用 6.2 开关与强度：按需烘焙/共享预滤资源，材质与探针复用现有对象。 */
	private function applyIblState(value:CaseConfig):Void {
		var env:Environment3D = scene.environment;
		if (env != null) {
			env.iblEnabled = value.ibl;
			env.iblDiffuseIntensity = Cases.iblDiffuse(value) / 100;
			env.iblSpecularIntensity = Cases.iblSpecular(value) / 100;
			env.iblRotationY = 0;
			if (value.ibl && value.quality != "low") {
				if (_ibl == null) _ibl = SampleIBL.studioIbl(iblSize(value), iblSamples(value));
				env.ibl = _ibl;
			} else env.ibl = null;
		}
		var normal:Texture3D = value.normal ? SampleIBL.normalTexture() : null;
		var scale:Float = Cases.normalScale(value) / 100;
		for (index in 0..._iblNormalTargets.length) {
			var material:Material3D = _iblNormalTargets[index];
			material.normalTexture = normal;
			material.normalScale = index >= 2 ? scale * 0.20 : scale;
		}
		var offset:Float = Cases.roughnessOffset(value) / 100;
		for (i in 0..._iblSpheres.length) {
			var rough:Float = _iblBaseRoughness[i] + offset;
			_iblSpheres[i].material.roughness = rough < 0.04 ? 0.04 : rough > 1 ? 1 : rough;
		}
		if (env != null && value.probe && value.quality != "low") {
			if (_iblProbe == null) {
				_iblProbe = new ReflectionProbe3D(SampleIBL.probeCube(), 128, 16);
				_iblProbe.halfExtents.setTo(1.75, 1.70, 1.95);
				_iblProbe.edgeBlend = 0.16;
			}
			_iblProbe.diffuseIntensity = Cases.iblDiffuse(value) / 100;
			_iblProbe.specularIntensity = Cases.iblSpecular(value) / 100;
			if (scene.reflectionProbes.indexOf(_iblProbe) < 0) {
				if (value.count == 3) _iblProbe.center.setTo(-2.52, 1.325, -0.32);
				else _iblProbe.center.setTo(-SampleIBL.SPACING, 0.94, SampleIBL.FRONT_Z);
				scene.addReflectionProbe(_iblProbe);
			}
			if (_iblProbe.environment == null) _iblProbe.bake();
			_iblProbe.enabled = true;
		} else if (_iblProbe != null) {
			_iblProbe.enabled = false;
			scene.removeReflectionProbe(_iblProbe);
		}
	}

	/** 6.2 面板实时调参：不重建场景、不重置镜头；采样开始前拒绝变更由上层控制。 */
	public function updateIbl(value:CaseConfig):Bool {
		if (config == null || config.kind != "ibl" || value.kind != "ibl" || scene.environment == null) return false;
		config = value;
		applyIblState(value);
		scene.requestRender();
		return true;
	}

	/** 6.3 原创展示：暖橙/青蓝 Toon 主角、低圆柱展台、圆形自定义着色背板、两侧材质球与第二 UV Lightmap。 */
	private function buildToonScene(scene:Scene3D, value:CaseConfig):Void {
		var floor:Mesh3D = new Mesh3D(SampleToon.floorGeometry(28, 16), 0x8395b4);
		floor.rotationX = -90;
		floor.y = 0;
		floor.castShadow = false;
		floor.pickable = false;
		floor.material.metallic = 0;
		floor.material.roughness = 0.62;
		_toonMaterials.push(floor.material);
		_toonVertexMaterials.push(floor.material);
		_toonLightmapMaterials.push(floor.material);
		scene.addChild(floor);

		var platform:Mesh3D = new Mesh3D(SampleToon.platformGeometry(1.52, 0.22), 0xb9cfda);
		platform.castShadow = false;
		platform.pickable = false;
		platform.material.metallic = 0;
		platform.material.roughness = 0.4;
		_toonMaterials.push(platform.material);
		_toonVertexMaterials.push(platform.material);
		_toonLightmapMaterials.push(platform.material);
		scene.addChild(platform);

		var disc:Mesh3D = new Mesh3D(SampleToon.discGeometry(2.16, 128), 0x448498);
		disc.setPosition(0, 1.38, -1.93);
		disc.rotationX = -10;
		disc.material.receiveShadow = false;
		disc.castShadow = false;
		disc.pickable = false;
		disc.material.metallic = 0;
		disc.material.roughness = 0.46;
		_toonMaterials.push(disc.material);
		_toonVertexMaterials.push(disc.material);
		_toonCustomMaterials.push(disc.material);
		scene.addChild(disc);

		var sphereSpecs:Array<{x:Float, z:Float, r:Float, color:Int}> = [
			{x:SampleToon.CONTACT_LEFT_X, z:SampleToon.CONTACT_LEFT_Z, r:0.60, color:0xff9a60},
			{x:SampleToon.CONTACT_RIGHT_X, z:SampleToon.CONTACT_RIGHT_Z, r:0.60, color:0x65edff}
		];
		for (spec in sphereSpecs) {
			var sphere:Mesh3D = new Mesh3D(SampleToon.coloredSphere(spec.r, spec.x, spec.z), spec.color);
			sphere.setPosition(spec.x, spec.r, spec.z);
			sphere.castShadow = true;
			sphere.pickable = false;
			sphere.material.metallic = 0;
			sphere.material.roughness = 0.32;
			_toonMaterials.push(sphere.material);
			_toonRimMaterials.push(sphere.material);
			_toonOutlineMaterials.push(sphere.material);
			_toonVertexMaterials.push(sphere.material);
			_toonLightmapMaterials.push(sphere.material);
			scene.addChild(sphere);
		}

		var robot:Model3D = _asset.instantiate();
		robot.setScale(0.86, 0.86, 0.86);
		robot.setPosition(0, 0.22, 0);
		robot.rotationY = -18;
		robot.animation.play("Idle");
		robot.animation.seek(0.2);
		robot.gpuSkinning = value.skin == "gpu";
		for (mesh in robot.meshes) {
			mesh.material.metallic = 0;
			mesh.material.roughness = 0.55;
			mesh.castShadow = true;
			if (_toonMaterials.indexOf(mesh.material) < 0) _toonMaterials.push(mesh.material);
			if (_toonRimMaterials.indexOf(mesh.material) < 0) _toonRimMaterials.push(mesh.material);
			if (_toonOutlineMaterials.indexOf(mesh.material) < 0) _toonOutlineMaterials.push(mesh.material);
		}
		scene.addChild(robot);
		_actors.push(robot);
	}

	private function applyToonState(value:CaseConfig):Void {
		var bands:Int = Cases.toonBands(value);
		var threshold:Float = Cases.toonThreshold(value) / 100;
		var softness:Float = Cases.toonSoftness(value) / 100;
		var rimStrength:Float = Cases.rimStrength(value) / 100;
		var outlineWidth:Float = Cases.outlineWidth(value) / 10;
		var lightmapStrength:Float = Cases.lightmapStrength(value) / 100;
		for (material in _toonMaterials) {
			material.toon = value.toon;
			material.toonBands = bands;
			material.toonThreshold = threshold;
			material.toonSoftness = Math.max(0.002, softness);
			material.toonShadowColor = material == _toonLightmapMaterials[0] ? 0x161c38 : 0x41528a;
			material.toonLightColor = material == _toonLightmapMaterials[0] ? 0x55648d : 0xffebd9;
			material.toonSpecular = material.texture == null ? 0.42 : 0.065;
			material.toonSpecularThreshold = 0.955;
		}
		for (material in _toonRimMaterials) {
			material.rim = value.rim;
			material.rimColor = 0x66e5f2;
			material.rimStrength = rimStrength * (material.texture == null ? 0.40 : 0.18);
			material.rimPower = 3.6;
		}
		for (material in _toonOutlineMaterials) {
			material.outline = value.outline && outlineWidth > 0;
			material.outlineColor = 0x10131f;
			material.outlineWidth = outlineWidth;
		}
		for (material in _toonVertexMaterials) material.useVertexColor = value.vertexColor;
		var lightmap:Texture3D = value.lightmap ? SampleToon.lightmapTexture() : null;
		for (material in _toonLightmapMaterials) {
			material.lightmapTexture = lightmap;
			material.lightmapStrength = lightmapStrength;
			material.lightmapUV = 1;
			material.lightmapScaleU = 1;
			material.lightmapScaleV = 1;
			material.lightmapOffsetU = 0;
			material.lightmapOffsetV = 0;
		}
		for (material in _toonCustomMaterials) {
			if (value.custom) SampleToon.applyCustom(material, Cases.customShift(value) / 100);
			else material.shader = null;
		}
	}

	/** 6.3 面板高频调参：只更新材质参数与显隐，不重建场景或重置镜头。 */
	public function updateToon(value:CaseConfig):Bool {
		if (config == null || config.kind != "toon" || value.kind != "toon" || scene.environment == null) return false;
		config = value;
		applyToonState(value);
		scene.requestRender();
		return true;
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
		if (_lake != null) {
			_lake.update(config.animation ? dt : 0);
			return;
		}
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
		_ibl = null;
		_iblProbe = null;
		scene.dispose();
	}
}
