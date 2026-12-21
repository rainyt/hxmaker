package;

import hx.assets.ModelAsset;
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
import hx.light.PointLight3D;
import hx.material3d.Material3D;
import hx.render3d.RenderProfile3D;

/** 只在切换负载时构建场景。固定模型、布局和初始动作相位，不使用随机数。 */
class BenchmarkWorld {
	public var scene(default, null):Scene3D = new Scene3D();
	public var config(default, null):CaseConfig;
	public var animationMs(default, null):Float = 0;
	public var cycles(default, null):Int = 0;
	public var recycling:Bool = false;
	public var emptyPhase(default, null):Bool = false;
	private var _camera:Camera3D = new Camera3D();
	private var _asset:ModelAsset;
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
		scene.onUpdate = update;
		Hxmaker.setScene3D(scene, _camera);
	}

	private function releaseActors():Void {
		for (actor in _actors) actor.dispose();
		_actors.resize(0);
	}

	private function clear():Void {
		releaseActors();
		scene.root.removeChildren();
		if (_overlay != null) {
			_stage.removeChild(_overlay);
			_overlay.dispose();
			_overlay = null;
			_cursor = null;
		}
		scene.particles = null;
		scene.environment = null;
	}

	public function configure(value:CaseConfig):Void {
		clear();
		config = value;
		_elapsed = 0;
		_particleIndex = _cycleFrame = cycles = 0;
		recycling = emptyPhase = false;
		scene.stats.profile.gpuEnabled = value.gpuTimer;
		scene.batchMode = switch (value.batch) {
			case "off": OFF;
			case "material": MATERIAL;
			default: MULTI_TEXTURE;
		};
		var actors:Bool = value.kind == "actors" || value.kind == "mixed" || value.kind == "cycle";
		var culling:Bool = value.kind == "culling";
		var cols:Int = Std.int(Math.min(value.count, Math.ceil(Math.sqrt(value.count * (actors ? 2.25 : 1.78)))));
		var rows:Int = Std.int(Math.ceil(value.count / cols));
		var span:Float = actors ? Math.max(cols * 2.68, 6.4) : culling ? 13 : Math.max(6, cols * 1.24);
		var height:Float = actors ? Math.max(span / 1.7778, 4.1 + (rows - 1) * 3.27) : span / 1.7778 + 1.4;
		_camera.orthographicHeight = height;
		_camera.far = 2000;
		var tilt:Float = actors ? 0.85 : 1.3;
		var aim:Float = actors ? 1.45 : 0;
		_camera.setPosition(0, aim + tilt * height, height * 1.5);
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
			env.skyEnabled = true;
			env.skyColor = 0x132236;
			env.horizonColor = 0x334963;
			env.bloomStrength = value.bloom ? 0.75 : 0;
			var fill:PointLight3D = new PointLight3D(0x68e2ff, 15, 10);
			fill.position.setTo(-3, 4, 2);
			env.addLight(fill);
			scene.environment = env;
		}
		if (actors) {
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
			var spheres:Bool = value.kind == "spheres";
			var geometry:Geometry3D = spheres ? Geometry3D.sphere(0.52, 24, 16) : Geometry3D.box();
			var materials:Array<Material3D> = [];
			for (i in 0...36) {
				var mat:Material3D = new Material3D(_colors[i % 6]);
				mat.metallic = (i % 6) / 5;
				mat.roughness = 0.12 + Std.int(i / 6) * 0.155;
				materials.push(mat);
			}
			for (i in 0...value.count) {
				var col:Int = i % cols, row:Int = Std.int(i / cols);
				var mesh:Mesh3D = new Mesh3D(geometry, 0xffffff, materials[(row % 6) * 6 + col % 6]);
				var y:Float = 0.32 * Math.sin(col * 0.5 + row * 0.24);
				mesh.setPosition((col - (cols - 1) * 0.5) * 1.18, y, (row - (rows - 1) * 0.5) * 1.35);
				if (!spheres) mesh.scaleY = 1 + y;
				scene.addChild(mesh);
			}
		}
		scene.requestRender();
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
			model.animation.seek(model.animation.duration * ((i * 37) % 97) / 97);
			_actors.push(model);
			scene.addChild(model);
		}
	}

	private function addOverlay():Void {
		_overlay = new Box();
		_overlay.maskRect = new Rectangle(0, 0, 960, 540);
		_stage.addChild(_overlay);
		for (i in 0...128) {
			var q:Quad = new Quad(5, 8 + i % 6 * 2, _colors[i % 6]);
			q.x = 32 + i * 7;
			q.y = 496;
			_overlay.addChild(q);
		}
		_cursor = new Quad(5, 28, 0xfaffff);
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
			for (actor in _actors) actor.update(dt);
			animationMs += RenderProfile3D.now() - start;
		}
		if (_cursor != null) _cursor.x = 32 + (_elapsed * 175) % 892;
		if (config.kind == "culling") _camera.x = Math.sin(_elapsed * 0.46) * 5;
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
		Hxmaker.setScene3D(null);
		clear();
		scene.dispose();
	}
}
