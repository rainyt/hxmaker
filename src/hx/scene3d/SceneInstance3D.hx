package hx.scene3d;

import hx.assets.ModelAsset;
import hx.display3d.Camera3D;
import hx.display3d.Model3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.material3d.RenderTexture3D;

/** 场景或 Prefab 的独立实例。Prefab 的 root 可直接挂接，scene 为空。 */
@:allow(hx.scene3d.SceneReader3D)
class SceneInstance3D {
	public var scene(default, null):Scene3D;
	public var root(default, null):Node3D;
	public var camera(default, null):Camera3D;
	public var isDisposed(default, null):Bool = false;
	private var _nodes:Map<String, Node3D> = [];
	private var _models:Map<String, ModelAsset>;
	private var _instances:Array<Model3D> = [];
	private var _targets:Array<RenderTexture3D> = [];

	private function new(asset:SceneAsset3D) {
		if (!asset.isPrefab) scene = new Scene3D();
		_models = asset._models;
	}

	public inline function getNode(id:String):Node3D return _nodes.get(id);

	/** 为实例化后加入的节点分配稳定标识，重复绑定同一对标识和节点是幂等的。 */
	public function bindNode(id:String, node:Node3D):Void {
		if (isDisposed || id == null || id == "" || node == null) throw "实例或节点标识无效";
		if (_nodes.get(id) == node) return;
		if (_nodes.exists(id)) throw "重复的场景节点标识：" + id;
		var ancestor:Node3D = node;
		while (ancestor != null && ancestor != root) ancestor = ancestor.parent;
		if (ancestor == null) throw "节点未挂接到当前实例";
		for (current in _nodes) if (current == node) throw "同一节点不能重复绑定";
		_nodes.set(id, node);
	}

	/** 再次保存时沿用仍在树中的节点标识，新加入的节点自动分配标识。 */
	public function capture():SceneAsset3D {
		if (isDisposed || (scene != null && scene.isDisposed)) throw "场景实例已经释放";
		return new SceneWriter3D(_nodes, _models).capture(root, scene, camera);
	}

	public function dispose():Void {
		if (isDisposed) return;
		isDisposed = true;
		if (scene != null) scene.dispose();
		else if (root != null && root.parent != null) root.parent.removeChild(root);
		for (model in _instances) model.dispose();
		for (target in _targets) target.dispose();
		_nodes.clear();
		_instances.resize(0);
		_targets.resize(0);
		_models = null;
		root = null;
		camera = null;
		scene = null;
	}
}
