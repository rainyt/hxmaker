package hx.scene3d;

import hx.assets.ModelAsset;
import hx.display3d.Node3D;

/** 一棵可重复挂接的节点子树。实例内部共享同一材质的节点会继续共享。 */
class Prefab3D {
	private var _asset:SceneAsset3D;

	public function new(asset:SceneAsset3D) {
		if (asset == null || !asset.isPrefab) throw "需要 Prefab 文件";
		_asset = asset;
	}

	public static function capture(root:Node3D, ids:Map<String, Node3D> = null, models:Map<String, ModelAsset> = null):Prefab3D {
		if (root == null) throw "Prefab 根节点不能为空";
		return new Prefab3D(new SceneWriter3D(ids, models).capture(root, null, null));
	}

	public static function parse(json:String, models:Map<String, ModelAsset> = null):Prefab3D {
		return new Prefab3D(SceneAsset3D.parse(json, models));
	}

	public function toJson(pretty:Bool = false):String return _asset.toJson(pretty);

	public function instantiate(parent:Node3D = null, world:hx.collision3d.CollisionWorld3D = null):SceneInstance3D {
		var instance:SceneInstance3D = _asset.instantiate();
		try {
			if (parent != null) parent.addChild(instance.root);
			if (world != null) instance.bindInteractions(world);
		} catch (error:Dynamic) {
			instance.dispose();
			throw error;
		}
		return instance;
	}
}
