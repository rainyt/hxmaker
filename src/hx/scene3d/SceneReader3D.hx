package hx.scene3d;

import hx.display3d.*;
import hx.effect3d.Wind3D;
import hx.geom.Rectangle;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.geometry3d.GeometryLod3D;
import hx.light.*;
import hx.material3d.CubeTexture3D;
import hx.material3d.Material3D;
import hx.material3d.RenderTexture3D;
import hx.material3d.Texture3D;
import hx.render3d.CameraView3D;
import hx.render3d.PostProcess3D;
import hx.scene3d.SceneFields3D as Fields;

/** 在独立对象树上构建。全部资源与引用解析完成后，调用方再决定挂接时机。 */
@:noCompletion
class SceneReader3D {
	private var _asset:SceneAsset3D;
	private var _result:SceneInstance3D;
	private var _materials:Array<Material3D> = [];
	private var _textures:Array<Texture3D> = [];
	private var _lods:Array<GeometryLod3D> = [];

	public function new(asset:SceneAsset3D) {
		_asset = asset;
		_result = new SceneInstance3D(asset);
	}

	public function build():SceneInstance3D {
		var data:Dynamic = _asset._data;
		try {
			for (source in _asset._textures) {
				if (source is RenderTexture3D) {
					var target:RenderTexture3D = new RenderTexture3D(source.width, source.height);
					_result._targets.push(target);
					_textures.push(target);
				} else _textures.push(source);
			}
			for (record in Fields.list(data.materials)) {
				var material:Material3D = new Material3D();
				Fields.read(record, material, Fields.MATERIAL);
				for (key in Fields.MAPS) {
					var index:Dynamic = Reflect.field(record, key);
					if (index != null) Reflect.setField(material, key, Fields.at(_textures, index));
				}
				_materials.push(material);
			}
			if (data.lods != null) for (record in Fields.list(data.lods)) {
				var levels:Array<Dynamic> = Fields.list(record.levels);
				var limits:Array<Float> = Fields.floats(record.limits, levels.length - 1);
				if (levels.length == 0) throw "LOD 缺少基础几何";
				var lod:GeometryLod3D = new GeometryLod3D(Fields.at(_asset._geometry, levels[0]), Fields.number(record.margin));
				for (i in 0...limits.length) lod.add(limits[i], Fields.at(_asset._geometry, levels[i + 1]));
				_lods.push(lod);
			}
			var records:Array<Dynamic> = data.nodes;
			for (record in records) {
				var id:String = Fields.text(record.id);
				if (_result._nodes.exists(id)) throw "重复的场景节点标识：" + id;
				var node:Node3D;
				if (record.parent == null && _result.scene != null) {
					if (record.type != "node") throw "场景根节点必须是普通容器";
					node = _result.scene.root;
				} else node = create(record);
				if (record.parent == null) {
					if (_result.root != null) throw "场景只能有一个根节点";
					_result.root = node;
				}
				transform(node, record);
				_result._nodes.set(id, node);
			}
			if (_result.root == null) throw "场景没有根节点";
			if (data.bindings != null) for (binding in Fields.list(data.bindings)) bindGenerated(binding);
			for (record in records) {
				var node:Node3D = resolve(record.id);
				if (record.detached == true) {
					if (!(node is Camera3D) || _result.scene == null || resolve(record.parent) != _result.root)
						throw "独立相机必须引用场景根节点";
				} else if (record.parent != null) {
					resolve(record.parent).addChild(node);
				}
				if (record.poseSource != null) {
					var source:Node3D = resolve(record.poseSource);
					if (!(node is Model3D) || !(source is Model3D)) throw "共享姿态需要两个模型节点";
					cast(node, Model3D).poseSource = cast source;
				}
			}
			if (_result.scene != null) configureScene(data);
			if (data.interactions != null) {
				_result._interactions = [];
				for (record in Fields.list(data.interactions)) {
					if (record == null) throw "场景交互记录不能为空";
					_result._interactions.push(SceneInteraction3D.read(resolve(record.node), record));
				}
			}
			return _result;
		} catch (error:Dynamic) {
			_result.dispose();
			throw error;
		}
	}

	private function bindGenerated(binding:Dynamic):Void {
		var owner:Node3D = resolve(binding.owner);
		var id:String = Fields.text(binding.id);
		if (_result._nodes.exists(id)) throw "重复的场景节点标识：" + id;
		var index:Int = Fields.integer(binding.index);
		var node:Node3D = switch (binding.kind) {
			case "socket" if (owner is Model3D): Fields.at(cast(owner, Model3D)._nodes, index);
			case "part" if (owner is Model3D): Fields.at(cast(owner, Model3D).meshes, index);
			case "chunk" if (owner is Terrain3D):
				var terrain:Terrain3D = cast owner;
				terrain.chunkAt(index % terrain.chunkColumns, Std.int(index / terrain.chunkColumns));
			default: throw "派生节点引用与资源类型不匹配";
		};
		if (node == null) throw "派生节点不存在：" + id;
		_result._nodes.set(id, node);
	}

	private function resolve(id:Dynamic):Node3D {
		var node:Node3D = _result.getNode(Fields.text(id));
		if (node == null) throw "找不到引用的节点：" + id;
		return node;
	}

	private function camera(id:Dynamic):Camera3D {
		var node:Node3D = resolve(id);
		if (!(node is Camera3D)) throw "相机引用类型无效：" + id;
		return cast node;
	}

	private function transform(node:Node3D, data:Dynamic):Void {
		if (data.name != null) {
			if (!(data.name is String)) throw "节点名称必须是字符串";
			node.name = data.name;
		}
		if (data.matrix != null) node.setBase(Fields.matrix(data.matrix));
		if (data.position != null) {
			var p:Vector3D = Fields.vector(data.position);
			node.setPosition(p.x, p.y, p.z);
		}
		if (data.scale != null) {
			var s:Vector3D = Fields.vector(data.scale);
			node.setScale(s.x, s.y, s.z);
		}
		if (data.rotation != null) {
			var r:Vector3D = Fields.vector(data.rotation);
			node.rotationX = r.x;
			node.rotationY = r.y;
			node.rotationZ = r.z;
		}
		node.visible = data.visible != false;
		if (data.spatialIndex != null) node.spatialIndexEnabled = data.spatialIndex == true;
	}

	private function create(data:Dynamic):Node3D {
		switch (data.type) {
			case "node": return new Node3D();
			case "camera":
				var camera:Camera3D = new Camera3D();
				if (data.camera != null) Fields.read(data.camera, camera, Fields.CAMERA);
				if (camera.near <= 0 || camera.near >= camera.far || camera.orthographicHeight < 0
					|| (camera.orthographicHeight == 0 && !(camera.fieldOfView > 0 && camera.fieldOfView < 180))) throw "相机投影范围无效";
				return camera;
			case "terrain":
				return new Terrain3D(Fields.integer(data.columns), Fields.integer(data.rows), Fields.number(data.cellSize),
					Fields.integer(data.chunkSize), Fields.floats(data.heights), Fields.at(_materials, data.material));
			case "model":
				var key:String = Fields.text(data.asset);
				if (_asset._models == null || _asset._models.get(key) == null) throw "尚未加载模型：" + key;
				var model:Model3D = _asset._models.get(key).instantiate(data.sceneIndex == null ? -1 : Fields.integer(data.sceneIndex));
				_result._instances.push(model);
				model.gpuSkinning = data.gpuSkinning != false;
				return model;
			case "mesh", "chunk", "instances", "billboards", "decals", "batch":
				var mesh:Mesh3D = createMesh(data);
				if (data.lod != null) mesh.lod = Fields.at(_lods, data.lod);
				if (data.mesh != null) Fields.read(data.mesh, mesh, Fields.MESH);
				return mesh;
			default: throw "不支持的场景节点类型：" + data.type;
		}
	}

	private function createMesh(data:Dynamic):Mesh3D {
		var material:Material3D = Fields.at(_materials, data.material);
		var geometry:Geometry3D = data.geometry == null ? null : Fields.at(_asset._geometry, data.geometry);
		if (data.type == "mesh") return new Mesh3D(geometry, 0xffffff, material);
		if (data.type == "chunk") return new MeshChunk3D(Fields.integer(data.column), Fields.integer(data.row), geometry, material);
		if (data.type == "batch") {
			var ends:Array<Int> = [for (end in Fields.list(data.ends)) Fields.integer(end)];
			var ids:Array<Int> = [for (id in Fields.list(data.parts)) Fields.integer(id)];
			if (geometry == null || ids.length == 0 || ids.length != ends.length || ends[ends.length - 1] * 3.0 != geometry.elementCount)
				throw "静态合批的部件范围无效";
			var previous:Int = 0;
			for (i in 0...ends.length) {
				if (ends[i] <= previous || ids[i] < 0) throw "静态合批的部件顺序无效";
				previous = ends[i];
			}
			return new StaticBatch3D(geometry, new Mesh3D(geometry, 0xffffff, material), ends, ids);
		}
		var items:Array<Dynamic> = Fields.list(data.instances);
		var capacity:Int = Fields.integer(data.capacity);
		if (capacity < 1 || capacity < items.length) throw "实例组容量无效";
		var batch:InstancedMesh3D;
		switch (data.type) {
			case "billboards":
				var bill:BillboardBatch3D = new BillboardBatch3D(material, capacity, data.upright != false);
				bill.windResponse = Fields.number(data.windResponse);
				batch = bill;
			case "decals":
				var decals:DecalBatch3D = new DecalBatch3D(material, capacity);
				decals.offset = Fields.number(data.offset);
				batch = decals;
			default:
				if (geometry == null) throw "实例组缺少几何";
				batch = new InstancedMesh3D(geometry, material, capacity);
		}
		for (item in items) batch.addInstance(Fields.matrix(item.matrix), Fields.integer(item.color));
		return batch;
	}

	private function configureScene(data:Dynamic):Void {
		var scene:Scene3D = _result.scene;
		if (data.camera != null) _result.camera = camera(data.camera);
		scene.autoRender = data.autoRender != false;
		scene.useIndices = data.useIndices != false;
		if (data.batchMode != null) {
			var mode:Int = Fields.integer(data.batchMode);
			if (mode < 0 || mode > 2) throw "场景合批模式无效";
			scene.batchMode = cast mode;
		}
		if (data.environment != null) scene.environment = environment(data.environment);
		if (data.post != null) {
			scene.postProcess = new PostProcess3D();
			Fields.read(data.post, scene.postProcess, Fields.POST);
		}
		if (data.wind != null) {
			scene.wind = new Wind3D(Fields.number(data.wind.x), Fields.number(data.wind.z));
			Fields.read(data.wind, scene.wind, Fields.WIND);
		}
		if (data.views != null) for (record in Fields.list(data.views)) {
			var target:Texture3D = Fields.at(_textures, record.target);
			if (!(target is RenderTexture3D)) throw "副视图必须使用渲染纹理";
			var view:CameraView3D = new CameraView3D(camera(record.camera), cast target);
			if (record.root != null) view.root = resolve(record.root);
			if (record.viewport != null) {
				var rect:Array<Float> = Fields.floats(record.viewport, 4);
				view.viewport = new Rectangle(rect[0], rect[1], rect[2], rect[3]);
			}
			Fields.read(record, view, Fields.VIEW);
			scene.addView(view);
		}
	}

	private function cube(data:Dynamic):CubeTexture3D {
		var faces:Array<Dynamic> = Fields.list(data.faces);
		if (faces.length != 6) throw "天空盒需要六个面";
		var textures:Array<Texture3D> = [for (face in faces) Fields.at(_textures, face)];
		return new CubeTexture3D(textures[0], textures[1], textures[2], textures[3], textures[4], textures[5], data.mipmaps == true);
	}

	private function environment(data:Dynamic):Environment3D {
		var env:Environment3D = new Environment3D();
		Fields.read(data, env, Fields.ENVIRONMENT);
		if (data.sun != null) Fields.read(data.sun, env.sun, Fields.SUN);
		if (data.lights != null) for (entry in Fields.list(data.lights)) {
			var light:PointLight3D = new PointLight3D();
			Fields.read(entry, light, Fields.LIGHT);
			env.addLight(light);
		}
		if (data.skyTexture != null) env.skyTexture = Fields.at(_textures, data.skyTexture);
		if (data.skyCube != null) env.skyCube = cube(data.skyCube);
		if (data.sky != null) {
			var sky:Sky3D = new Sky3D();
			Fields.read(data.sky, sky, Fields.SKY);
			if (data.sky.secondTexture != null) sky.secondTexture = Fields.at(_textures, data.sky.secondTexture);
			if (data.sky.secondCube != null) sky.secondCube = cube(data.sky.secondCube);
			if (data.sky.volume != null) {
				sky.volume = new VolumeClouds3D();
				Fields.read(data.sky.volume, sky.volume, Fields.VOLUME);
			}
			env.sky = sky;
		}
		return env;
	}
}
