package hx.scene3d;

import hx.assets.ModelAsset;
import hx.collision3d.CollisionWorld3D;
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
	private var _interactions:Array<SceneInteraction3D>;
	private var _world:CollisionWorld3D;

	/** 本实例从资产还原的配置。未配置时为空列表。 */
	public var interactions(get, never):haxe.ds.ReadOnlyArray<SceneInteraction3D>;
	private function get_interactions():haxe.ds.ReadOnlyArray<SceneInteraction3D> {
		if (_interactions == null) _interactions = [];
		return _interactions;
	}

	private function new(asset:SceneAsset3D) {
		if (!asset.isPrefab) scene = new Scene3D();
		_models = asset._models;
	}

	public inline function getNode(id:String):Node3D return _nodes.get(id);

	public function getInteraction(nodeId:String, key:String):SceneInteraction3D {
		var node:Node3D = getNode(nodeId);
		if (node != null && node._interactions != null)
			for (item in node._interactions) if (item.key == key) return item;
		return null;
	}

	/** 配置按实例独立注册。重复绑定同一世界不重复创建，失败不留下部分代理。 */
	public function bindInteractions(world:CollisionWorld3D):Void {
		if (isDisposed || (scene != null && scene.isDisposed) || world == null || world.isDisposed)
			throw "场景交互需要有效实例和碰撞世界";
		if (_interactions == null || _interactions.length == 0) return;
		if (_world == world) return;
		if (_world != null) throw "请先解绑原碰撞世界";
		_world = world;
		try {
			for (item in _interactions) item.bind(world);
		} catch (error:Dynamic) {
			unbindInteractions();
			throw error;
		}
	}

	public function unbindInteractions():Void {
		if (_world == null) return;
		for (item in _interactions) item.unbind();
		_world = null;
	}

	/** 从已合并的关卡永久删除一棵子树上的交互配置。独立预制体直接调用自身 dispose。 */
	public function removeInteractions(root:Node3D):Int {
		if (isDisposed || root == null) throw "场景实例或子树无效";
		if (_interactions == null) return 0;
		var kept:Int = 0;
		for (item in _interactions) {
			var current:Node3D = item.node;
			while (current != null && current != root) current = current.parent;
			if (current == null) {
				_interactions[kept++] = item;
				continue;
			}
			item.unbind();
			item.node._interactions.remove(item);
			if (item.node._interactions.length == 0) item.node._interactions = null;
		}
		var removed:Int = _interactions.length - kept;
		_interactions.resize(kept);
		return removed;
	}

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
		unbindInteractions();
		if (_interactions != null) _interactions.resize(0);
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
