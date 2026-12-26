package;

import hx.assets.AssetObject;
import hx.assets.Assets;
import hx.assets.ModelAsset;
import hx.display3d.Mesh3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.events.FutureErrorEvent;
import hx.geometry3d.Geometry3D;
import hx.effect3d.ParticleSystem3D;
import hx.effect3d.Trail3D;
import hx.geom.Matrix3D;
import hx.material3d.Material3D;
import hx.material3d.Texture3D;

/** 三个实例共用一份模型，分别维护姿态、挂件和播放状态。 */
class RobotGallery extends Node3D {
	private var _assets:Assets = new Assets();
	private var _models:Array<Model3D> = [];
	private var _props:Array<Mesh3D> = [];
	private var _trails:Array<Trail3D> = [];
	private var _particles:ParticleSystem3D;
	private var _matrix:Matrix3D = new Matrix3D();
	private var _time:Float = 0;
	private var _walk:Bool = true;
	private var _turn:Bool = false;
	private var _gpu:Bool = true;
	private var _showProps:Bool = true;
	private var _disposed:Bool = false;
	private var _notify:String->Void;
	private var _normalTexture:Texture3D;
	private var _normalScale:Float = 1;
	private var _toonOn:Bool = false;
	private var _rimOn:Bool = false;
	private var _outlineOn:Bool = false;

	public function new(notify:String->Void) {
		super();
		_notify = notify;
		_assets.loadModel("assets/robot.glb", true);
		_assets.onComplete(ready);
		_assets.onError(function(error:FutureErrorEvent):Void {
			_assets.stop();
			if (!_disposed) _notify("模型加载失败：" + error.error);
		});
		_assets.start();
	}

	private function ready(result:AssetObject<Assets>):Void {
		if (_disposed) {
			_assets.clean();
			return;
		}
		var asset:ModelAsset = result.data.getModel("robot");
		var prop:Geometry3D = Geometry3D.box(0.13, 0.74, 0.13);
		var platform:Geometry3D = Geometry3D.sphere(1, 36, 8);
		for (i in 0...3) {
			var model:Model3D = asset.instantiate();
			var scale:Float = i == 1 ? 1.02 : 0.83;
			model.setScale(scale, scale, scale);
			model.setPosition((i - 1) * 2.32, -1.55, i == 1 ? 0 : -0.25);
			model.rotationY = (1 - i) * 24;
			model.animation.play((i == 1) == _walk ? "Walk" : "Idle");
			model.animation.speed = 0.8 + i * 0.2;
			model.animation.seek(i * 0.19);
			model.gpuSkinning = _gpu;
			for (mesh in model.meshes) {
				mesh.material.metallic = i == 0 ? 0.1 : i == 1 ? 0.48 : 0.8;
				mesh.material.roughness = i == 0 ? 0.78 : i == 1 ? 0.42 : 0.23;
				if (mesh.name == "FaceScreen") mesh.material.metallic = 0;
				if (_normalTexture != null && mesh.geometry.uvs != null) {
					mesh.material.normalTexture = _normalTexture;
					mesh.material.normalScale = _normalScale;
				}
				styleMaterial(mesh);
			}
			addChild(model);
			_models.push(model);
			var hand:Node3D = model.findNode("Wrist.R");
			var baton:Mesh3D = new Mesh3D(prop, i == 1 ? 0xffb453 : 0x4bffcf);
			baton.setPosition(0, 0.13, 0.22);
			baton.rotationX = 18;
			baton.visible = _showProps;
			baton.name = "右手挂件";
			baton.castShadow = false;
			baton.material.emissive = baton.color;
			baton.material.emissiveIntensity = 2.5;
			hand.addChild(baton);
			_props.push(baton);
			var pad:Mesh3D = new Mesh3D(platform, i == 1 ? 0x38767f : 0x294563);
			pad.setScale(1.06 * scale, 0.06, 0.58 * scale);
			pad.setPosition(model.x, model.y - 0.055, model.z);
			pad.pickable = pad.castShadow = false;
			addChild(pad);
		}
		_notify("从左至右为哑光、半金属和亮面金属。切换主光方向可对比材质和投影。");
	}


	/** 显式启用示例法线贴图：已加载与稍后加载的蒙皮材质都使用同一张纹理。 */
	public function setNormalMap(texture:Texture3D, scale:Float = 1):Void {
		_normalTexture = texture;
		_normalScale = scale;
		for (model in _models) {
			for (mesh in model.meshes) {
				if (mesh.geometry.uvs == null) continue;
				mesh.material.normalTexture = texture;
				mesh.material.normalScale = scale;
			}
		}
		_notify("法线贴图已应用到蒙皮角色，可与几何法线对照。");
	}


	/** 显式启用蒙皮对象上的 Toon / 边缘光 / 描边，用于直绘示例对照；默认关闭不影响 PBR。 */
	public function applyStyle(toonOn:Bool, rimOn:Bool, outlineOn:Bool):Void {
		_toonOn = toonOn;
		_rimOn = rimOn;
		_outlineOn = outlineOn;
		for (model in _models) for (mesh in model.meshes) styleMaterial(mesh);
		if (toonOn || rimOn || outlineOn) _notify("已开启蒙皮模型的扩展材质，可切换动作和蒙皮方式。");
	}

	private function styleMaterial(mesh:Mesh3D):Void {
		if (!(_toonOn || _rimOn || _outlineOn)) return;
		var material:Material3D = mesh.material;
		if (_toonOn) {
			material.toon = true;
			material.toonBands = 3;
			material.toonThreshold = 0.4;
			material.toonSoftness = 0.07;
			material.toonShadowColor = 0x3d3f78;
			material.toonLightColor = 0xffdfb8;
			material.toonSpecular = 0.08;
			material.toonSpecularThreshold = 0.965;
		}
		if (_rimOn) {
			material.rim = true;
			material.rimColor = 0x66e5f2;
			material.rimStrength = 0.14;
			material.rimPower = 3.4;
		}
		if (_outlineOn) {
			material.outline = true;
			material.outlineColor = 0x10131f;
			material.outlineWidth = 2.2;
		}
	}

	public function animate(dt:Float, particles:ParticleSystem3D):Void {
		for (model in _models) {
			model.update(dt);
			if (_turn) model.rotationY = (model.rotationY + dt * 38) % 360;
		}
		if (particles != _particles) {
			_particles = particles;
			_trails.resize(0);
		}
		if (particles == null) return;
		particles.update(dt);
		_time += dt;
		var emit:Bool = _time >= 0.04;
		if (emit) _time %= 0.04;
		for (i in 0..._props.length) {
			var prop:Mesh3D = _props[i];
			if (_trails.length <= i) _trails.push(new Trail3D(particles, prop.color, 0.11, 0.38));
			if (!prop.visible) {
				_trails[i].reset();
				continue;
			}
			prop.copyWorldTo(_matrix);
			var m:Array<Float> = _matrix.rawData;
			var x:Float = m[12] + 0.37 * m[4], y:Float = m[13] + 0.37 * m[5], z:Float = m[14] + 0.37 * m[6];
			_trails[i].sample(x, y, z);
			if (emit) particles.emit(x, y, z, Math.random() - 0.5, 0.6 + Math.random(), 0.3, prop.color, 0.115, 0.48);
		}
	}

	public function changeClip():String {
		_walk = !_walk;
		for (i in 0..._models.length)
			_models[i].animation.crossFade((i == 1) == _walk ? "Walk" : "Idle", 0.45);
		return _walk ? "中间行走，两侧待机。过渡时间 0.45 秒。" : "中间待机，两侧行走。过渡时间 0.45 秒。";
	}

	public function toggleSkin():String {
		_gpu = !_gpu;
		for (model in _models) model.gpuSkinning = _gpu;
		return _gpu ? "优先使用 GPU 蒙皮，实际提交方式可在统计中查看。" : "已切换至 CPU 蒙皮。";
	}

	public function toggleTurn():String {
		_turn = !_turn;
		return _turn ? "正在旋转角色。" : "已停止旋转。";
	}

	public function toggleProps():String {
		_showProps = !_showProps;
		for (item in _props) item.visible = _showProps;
		return _showProps ? "挂件已绑定在右手腕。" : "已隐藏挂件。";
	}

	public function dispose():Void {
		_disposed = true;
		_notify = null;
		for (model in _models) model.dispose();
		_models.resize(0);
		_props.resize(0);
		removeChildren();
		_assets.clean();
	}
}
