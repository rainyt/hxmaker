package hx.display3d;

import hx.animation3d.AnimationClip3D;
import hx.animation3d.AnimationPlayer3D;
import hx.animation3d.AnimationPose3D;
import hx.animation3d.Skin3D;
import hx.animation3d.SkinBinding3D;
import hx.assets.ModelAsset;
import hx.assets.ModelAsset.ModelLayout3D;
import hx.formats.gltf.GltfData.GltfNodeData;
import hx.geom.Matrix3D;
import hx.material3d.Material3D;
import hx.render3d.SkinBatch3D;
import hx.render3d.SkinBatch3D.SkinBatchLayout3D;

/** 一个模型实例独立驱动姿态、挂点和蒙皮，几何与纹理由资产共享。 */
@:allow(hx.scene3d)
class Model3D extends Node3D {
	public var animation(default, null):AnimationPlayer3D;
	public var meshes(default, null):Array<Mesh3D> = [];
	public var isDisposed(default, null):Bool = false;
	public var gpuSkinning(default, set):Bool = true;
	/** 可选的同步姿态来源。先更新来源，片段、时间或场景不一致时自动独立采样。 */
	public var poseSource(default, set):Model3D;
	public var poseVersion(default, null):Int = 0;
	public var reusedPose(default, null):Bool = false;
	private var _sampledClip:AnimationClip3D;
	private var _sampledTime:Float = 0;
	private var _sceneIndex:Int;
	private var _data:ModelLayout3D;
	private var _nodes:Array<Node3D> = [];
	private var _order:Array<Int> = [];
	private var _animated:Array<Bool> = [];
	private var _joints:Array<Bool> = [];
	private var _initialized:Bool = false;
	private var _skins:Map<Int, Skin3D> = [];
	private var _activeSkins:Array<Skin3D> = [];
	private var _local:Array<Matrix3D> = [];
	private var _global:Array<Matrix3D> = [];
	private var _rest:AnimationPose3D;
	private var _pose:AnimationPose3D;
	private var _source:AnimationPose3D;
	private var _target:AnimationPose3D;

	public function new(asset:ModelAsset, sceneIndex:Int = -1) {
		super();
		if (asset == null) throw "模型资产不能为空";
		_data = asset._data;
		if (sceneIndex == -1) sceneIndex = _data.scene;
		if (sceneIndex < 0 || sceneIndex >= _data.scenes.length) throw "模型场景越界";
		_sceneIndex = sceneIndex;
		_rest = asset._rest;
		_pose = _rest.clone();
		for (index in _data.scenes[sceneIndex]) buildTree(index, this);
		var materials:Array<Material3D> = [for (source in asset._materials) source.clone()];
		for (index in _order) {
			var source:GltfNodeData = _data.nodes[index];
			if (source.mesh < 0) continue;
			var skin:Skin3D = null;
			if (source.skin >= 0) {
				skin = _skins.get(source.skin);
				if (skin == null) {
					for (joint in _data.skins[source.skin].joints) {
						if (_nodes[joint] == null) throw "蒙皮关节不在当前场景中";
						var cursor:Int = joint;
						while (cursor >= 0 && !_joints[cursor]) {
							_joints[cursor] = true;
							_global[cursor] = new Matrix3D();
							cursor = _data.parents[cursor];
						}
					}
					skin = new Skin3D(_data.skins[source.skin]);
					_skins.set(source.skin, skin);
					_activeSkins.push(skin);
				}
			}
			for (i in 0..._data.materialIds[source.mesh].length) {
				var id:Int = _data.materialIds[source.mesh][i];
				var mesh:Mesh3D = new Mesh3D(asset._geometry[source.mesh][i], 0xffffff, id < 0 ? null : materials[id]);
				mesh.name = source.name;
				meshes.push(mesh);
				if (skin == null) _nodes[index].addChild(mesh);
				else {
					// 蒙皮调色板已包含关节全局变换，避免再次乘以网格节点变换。
					mesh.skinBinding = new SkinBinding3D(skin, mesh.geometry);
					addChild(mesh);
				}
			}
		}
		if (_activeSkins.length > 0) {
			var plans:Array<SkinBatchLayout3D> = asset._batchLayouts.get(sceneIndex);
			if (plans == null) {
				plans = SkinBatchLayout3D.build(meshes);
				asset._batchLayouts.set(sceneIndex, plans);
			}
			for (plan in plans) {
				var batch:SkinBatch3D = new SkinBatch3D(plan, meshes);
				for (i in 0...batch.parts.length) {
					batch.parts[i].skinBatch = batch;
					batch.parts[i].batchIndex = i;
				}
			}
		}
		for (clip in _data.animations)
			for (track in clip.tracks) _animated[track.node] = true;
		animation = new AnimationPlayer3D(_data.animations, sample, {capture: capture, apply: blend});
		applyPose();
	}

	private function buildTree(index:Int, parentNode:Node3D):Void {
		var source:GltfNodeData = _data.nodes[index];
		var node:Node3D = new Node3D();
		node.name = source.name;
		parentNode.addChild(node);
		_order.push(index);
		_nodes[index] = node;
		_local[index] = new Matrix3D(source.matrix);
		_joints[index] = _animated[index] = false;
		for (child in source.children) buildTree(child, node);
	}

	private function set_gpuSkinning(value:Bool):Bool {
		for (skin in _activeSkins) skin.gpuEnabled = value;
		return gpuSkinning = value;
	}

	/** 由业务更新调用，单位为秒。暂停时不计算姿态。 */
	public inline function update(dt:Float):Void {
		if (!isDisposed) animation.update(dt);
	}

	/** 返回当前场景中首个同名节点。挂件可直接作为该节点的子对象。 */
	public function findNode(name:String):Node3D {
		for (i in _order) if (_nodes[i].name == name) return _nodes[i];
		return null;
	}

	private function set_poseSource(value:Model3D):Model3D {
		if (value != null && (isDisposed || value.isDisposed || value._data != _data || value._sceneIndex != _sceneIndex))
			throw "姿态共享需要同一资产、同一场景的有效实例";
		var cursor:Model3D = value;
		while (cursor != null) {
			if (cursor == this) throw "姿态共享不能形成循环";
			cursor = cursor.poseSource;
		}
		return poseSource = value;
	}

	private function sample(clip:AnimationClip3D, time:Float):Void {
		_sampledClip = clip;
		_sampledTime = time;
		if (poseSource != null && poseSource.isDisposed) poseSource = null;
		if (poseSource != null && clip != null && poseSource._sampledClip == clip && poseSource._sampledTime == time
			&& !poseSource.animation.transitioning && !animation.transitioning) {
			// 单独保留姿态快照，以便下一帧来源切换动作、暂停或释放。
			_pose.copyFrom(poseSource._pose);
			for (i in _order) if (_animated[i]) {
				_local[i].copyRawDataFrom(poseSource._local[i].rawData);
				_nodes[i].setBase(_local[i]);
			}
			for (i in 0..._activeSkins.length) _activeSkins[i].copyPose(poseSource._activeSkins[i]);
			reusedPose = true;
			poseVersion++;
			return;
		}
		_pose.sample(_rest, clip, time);
		applyPose();
	}

	private function capture():Void {
		if (_source == null) _source = _pose.clone();
		else _source.copyFrom(_pose);
	}

	private function blend(from:AnimationClip3D, fromTime:Float, to:AnimationClip3D, toTime:Float, weight:Float):Void {
		_sampledClip = null;
		if (_source == null) _source = _rest.clone();
		if (_target == null) _target = _rest.clone();
		if (from != null) _source.sample(_rest, from, fromTime);
		_target.sample(_rest, to, toTime);
		_pose.blend(_source, _target, weight);
		applyPose();
	}

	private function applyPose():Void {
		reusedPose = false;
		poseVersion++;
		for (i in _order) {
			var local:Matrix3D = _local[i];
			if (!_initialized || _animated[i]) {
				if (_data.nodes[i].matrix == null)
					compose(local.rawData, _pose.translations[i], _pose.rotations[i], _pose.scales[i]);
				_nodes[i].setBase(local);
			}
			if (_joints[i]) {
				_global[i].copyRawDataFrom(local.rawData);
				var parentIndex:Int = _data.parents[i];
				if (parentIndex >= 0) _global[i].append(_global[parentIndex]);
			}
		}
		_initialized = true;
		for (skin in _activeSkins) skin.update(_global);
	}

	/** glTF 四元数采用 xyzw 顺序，直接写入列主序局部矩阵。 */
	private static function compose(m:Array<Float>, t:Array<Float>, q:Array<Float>, s:Array<Float>):Void {
		var x:Float = q[0], y:Float = q[1], z:Float = q[2], w:Float = q[3];
		m[0] = (1 - 2 * (y * y + z * z)) * s[0];
		m[1] = 2 * (x * y + w * z) * s[0];
		m[2] = 2 * (x * z - w * y) * s[0];
		m[4] = 2 * (x * y - w * z) * s[1];
		m[5] = (1 - 2 * (x * x + z * z)) * s[1];
		m[6] = 2 * (y * z + w * x) * s[1];
		m[8] = 2 * (x * z + w * y) * s[2];
		m[9] = 2 * (y * z - w * x) * s[2];
		m[10] = (1 - 2 * (x * x + y * y)) * s[2];
		m[12] = t[0];
		m[13] = t[1];
		m[14] = t[2];
	}

	public function dispose():Void {
		if (isDisposed) return;
		isDisposed = true;
		if (parent != null) parent.removeChild(this);
		animation.dispose();
		poseSource = null;
		_sampledClip = null;
		removeChildren();
		_nodes.resize(0);
		_order.resize(0);
		_animated.resize(0);
		_joints.resize(0);
		_local.resize(0);
		_global.resize(0);
		_activeSkins.resize(0);
		_skins.clear();
		for (mesh in meshes) mesh.skinBatch = null;
		meshes.resize(0);
		_data = null;
		_rest = _pose = _source = _target = null;
	}
}
