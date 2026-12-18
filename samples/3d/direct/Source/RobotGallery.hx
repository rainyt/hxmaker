package;

import hx.assets.AssetObject;
import hx.assets.Assets;
import hx.assets.ModelAsset;
import hx.display3d.Mesh3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.events.FutureErrorEvent;
import hx.geometry3d.Geometry3D;

/** 三个实例共用一份模型，分别维护姿态、挂件和播放状态。 */
class RobotGallery extends Node3D {
	private var _assets:Assets = new Assets();
	private var _models:Array<Model3D> = [];
	private var _props:Array<Mesh3D> = [];
	private var _walk:Bool = true;
	private var _turn:Bool = false;
	private var _gpu:Bool = true;
	private var _showProps:Bool = true;
	private var _disposed:Bool = false;
	private var _notify:String->Void;

	public function new(notify:String->Void) {
		super();
		_notify = notify;
		_assets.loadModel("assets/robot.glb");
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
			addChild(model);
			_models.push(model);
			var hand:Node3D = model.findNode("Wrist.R");
			var baton:Mesh3D = new Mesh3D(prop, i == 1 ? 0xffb453 : 0x4bffcf);
			baton.setPosition(0, 0.13, 0.22);
			baton.rotationX = 18;
			baton.visible = _showProps;
			baton.name = "右手挂件";
			hand.addChild(baton);
			_props.push(baton);
			var pad:Mesh3D = new Mesh3D(platform, i == 1 ? 0x38767f : 0x294563);
			pad.setScale(1.06 * scale, 0.06, 0.58 * scale);
			pad.setPosition(model.x, model.y - 0.055, model.z);
			pad.pickable = false;
			addChild(pad);
		}
		_notify("模型已加载    3 个独立实例    15 个关节    点击角色可查看命中的部件");
	}

	public function animate(dt:Float):Void {
		for (model in _models) {
			model.update(dt);
			if (_turn) model.rotationY = (model.rotationY + dt * 38) % 360;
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
