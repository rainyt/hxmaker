package hx.scene3d;

import haxe.ds.ObjectMap;
import hx.assets.ModelAsset;
import hx.display3d.*;
import hx.geom.Matrix3D;
import hx.geom.Rectangle;
import hx.geometry3d.Geometry3D;
import hx.geometry3d.GeometryLod3D;
import hx.light.Environment3D;
import hx.material3d.CubeTexture3D;
import hx.material3d.Material3D;
import hx.material3d.RenderTexture3D;
import hx.material3d.Texture3D;
import hx.scene3d.SceneFields3D as Fields;

/** 先收集层级和稳定标识，再填充可能前向引用的相机、子树和姿态来源。 */
@:noCompletion
class SceneWriter3D {
	private var _ids:ObjectMap<Node3D, String> = new ObjectMap();
	private var _reserved:Map<String, Node3D>;
	private var _next:Int = 0;
	private var _nodes:Array<Node3D> = [];
	private var _records:Array<Dynamic> = [];
	private var _bindings:Array<Dynamic> = [];
	private var _materials:Array<Dynamic> = [];
	private var _lods:Array<Dynamic> = [];
	private var _lodIds:ObjectMap<GeometryLod3D, Int> = new ObjectMap();
	private var _included:ObjectMap<Node3D, Bool> = new ObjectMap();
	private var _geometryIds:ObjectMap<Geometry3D, Int> = new ObjectMap();
	private var _materialIds:ObjectMap<Material3D, Int> = new ObjectMap();
	private var _textureIds:ObjectMap<Texture3D, Int> = new ObjectMap();
	private var _asset:SceneAsset3D;

	public function new(ids:Map<String, Node3D>, models:Map<String, ModelAsset>) {
		_reserved = ids == null ? [] : ids;
		for (id => node in _reserved) {
			if (node == null || id == "" || _ids.exists(node)) throw "场景节点标识为空或同一节点重复绑定";
			_ids.set(node, id);
		}
		_asset = new SceneAsset3D({
			format: "hxmaker.scene", version: SceneAsset3D.VERSION, nodes: _records, materials: _materials, lods: _lods, bindings: _bindings
		}, models);
	}

	public function capture(root:Node3D, scene:Scene3D, camera:Camera3D):SceneAsset3D {
		if (scene != null) for (view in scene.views) if (view.root != null) nodeId(view.root);
		collect(root, null);
		if (scene != null) {
			includeCamera(camera, root);
			for (view in scene.views) includeCamera(view.camera, root);
		}
		for (index in 0..._nodes.length) writeNode(_nodes[index], _records[index]);
		var data:Dynamic = _asset._data;
		data.kind = scene == null ? "prefab" : "scene";
		if (scene != null) {
			data.camera = reference(camera);
			data.autoRender = scene.autoRender;
			data.useIndices = scene.useIndices;
			data.batchMode = cast(scene.batchMode, Int);
			if (scene.environment != null) data.environment = environment(scene.environment);
			if (scene.postProcess != null) data.post = Fields.write(scene.postProcess, Fields.POST);
			if (scene.wind != null) {
				var wind:Dynamic = Fields.write(scene.wind, Fields.WIND);
				wind.x = scene.wind.x;
				wind.z = scene.wind.z;
				data.wind = wind;
			}
			var views:Array<Dynamic> = [];
			for (view in scene.views) {
				var record:Dynamic = Fields.write(view, Fields.VIEW);
				record.camera = reference(view.camera);
				record.root = reference(view.root);
				record.target = textureId(view.target);
				var rect:Rectangle = view.viewport;
				if (rect != null) record.viewport = [rect.x, rect.y, rect.width, rect.height];
				views.push(record);
			}
			data.views = views;
		}
		return _asset;
	}

	/** 主相机与副相机允许独立于显示树，加载后仍保留独立的世界变换。 */
	private function includeCamera(camera:Camera3D, root:Node3D):Void {
		if (camera == null || _included.exists(camera) || camera.parent != null) return;
		var index:Int = _records.length;
		collect(camera, reference(root));
		_records[index].detached = true;
	}

	private function reference(node:Node3D):String {
		if (node == null) return null;
		if (!_included.exists(node)) throw "场景引用指向导出范围外的节点：" + node.name;
		return _ids.get(node);
	}

	private function nodeId(node:Node3D):String {
		var id:String = _ids.get(node);
		if (id == null) {
			do {
				id = "n" + _next++;
			} while (_reserved.exists(id));
			_ids.set(node, id);
		}
		return id;
	}

	/** 模型挂点、模型网格和地形块由资产生成。仅在被引用或有挂件时保存定位信息。 */
	private function bindGenerated(node:Node3D, owner:String, kind:String, index:Int):String {
		var id:String = nodeId(node);
		if (!_included.exists(node)) {
			_included.set(node, true);
			_bindings.push({id: id, owner: owner, kind: kind, index: index});
			writeInteractions(node, id);
		}
		return id;
	}

	private function writeInteractions(node:Node3D, id:String):Void {
		if (node._interactions == null) return;
		var records:Array<Dynamic> = _asset._data.interactions;
		if (records == null) {
			records = [];
			_asset._data.interactions = records;
		}
		for (item in node._interactions) records.push(item.write(id));
	}

	private function collect(node:Node3D, parent:String):Void {
		var id:String = nodeId(node);
		_included.set(node, true);
		writeInteractions(node, id);
		var record:Dynamic = {id: id, parent: parent, name: node.name};
		_nodes.push(node);
		_records.push(record);
		if (node is Model3D) {
			var model:Model3D = cast node;
			if (model.isDisposed) throw "模型已经释放";
			var internal:ObjectMap<Node3D, Bool> = new ObjectMap();
			for (index in model._order) internal.set(model._nodes[index], true);
			for (mesh in model.meshes) internal.set(mesh, true);
			for (i in 0...model.numChildren) {
				var child:Node3D = model.getChildAt(i);
				if (!internal.exists(child)) collect(child, id);
			}
			for (index in model._order) {
				var socketNode:Node3D = model._nodes[index];
				if (_ids.exists(socketNode) || socketNode._interactions != null) bindGenerated(socketNode, id, "socket", index);
				for (i in 0...socketNode.numChildren) {
					var child:Node3D = socketNode.getChildAt(i);
					if (!internal.exists(child)) collect(child, bindGenerated(socketNode, id, "socket", index));
				}
			}
			for (index in 0...model.meshes.length) {
				var part:Mesh3D = model.meshes[index];
				if (!_ids.exists(part) && part.numChildren == 0 && part._interactions == null) continue;
				var partId:String = bindGenerated(part, id, "part", index);
				for (i in 0...part.numChildren) collect(part.getChildAt(i), partId);
			}
			return;
		}
		for (i in 0...node.numChildren) {
			var child:Node3D = node.getChildAt(i);
			if (node is Terrain3D && child is MeshChunk3D) {
				var chunk:MeshChunk3D = cast child;
				var terrain:Terrain3D = cast node;
				if (chunk.column >= 0 && chunk.row >= 0 && chunk.column < terrain.chunkColumns && chunk.row < terrain.chunkRows
					&& terrain.chunkAt(chunk.column, chunk.row) == child) {
					if (_ids.exists(chunk) || chunk.numChildren > 0 || chunk._interactions != null) {
						var chunkId:String = bindGenerated(chunk, id, "chunk", chunk.row * terrain.chunkColumns + chunk.column);
						for (j in 0...chunk.numChildren) collect(chunk.getChildAt(j), chunkId);
					}
					continue;
				}
			}
			collect(child, id);
		}
	}

	private function writeNode(node:Node3D, data:Dynamic):Void {
		data.position = [node.x, node.y, node.z];
		data.rotation = [node.rotationX, node.rotationY, node.rotationZ];
		data.scale = [node.scaleX, node.scaleY, node.scaleZ];
		data.visible = node.visible;
		data.spatialIndex = node.spatialIndexEnabled;
		if (node._base != null) data.matrix = node._base.rawData.copy();
		if (node is Terrain3D) {
			var terrain:Terrain3D = cast node;
			data.type = "terrain";
			data.columns = terrain.columns;
			data.rows = terrain.rows;
			data.cellSize = terrain.cellSize;
			data.chunkSize = terrain.chunkSize;
			data.heights = terrain.heights();
			data.material = materialId(terrain.material);
		} else if (node is Model3D) {
			var model:Model3D = cast node;
			var key:String = null;
			if (_asset._models != null) {
				for (name => source in _asset._models) if (source._data == model._data) {
					key = name;
					break;
				}
			}
			if (key == null) throw "模型缺少资源表绑定：" + node.name;
			data.type = "model";
			data.asset = key;
			data.sceneIndex = model._sceneIndex;
			data.gpuSkinning = model.gpuSkinning;
			data.poseSource = reference(model.poseSource);
		} else if (node is Camera3D) {
			data.type = "camera";
			data.camera = Fields.write(node, Fields.CAMERA);
		} else if (node is Mesh3D) {
			writeMesh(cast node, data);
		} else data.type = "node";
	}

	private function writeMesh(mesh:Mesh3D, data:Dynamic):Void {
		if (mesh.skinBinding != null || mesh is WaterSurface3D)
			throw "请导出源模型或普通网格：" + mesh.name;
		data.type = "mesh";
		data.material = materialId(mesh.material);
		data.mesh = Fields.write(mesh, Fields.MESH);
		if (mesh.lod != null) {
			var lod:GeometryLod3D = mesh.lod;
			if (!_lodIds.exists(lod)) {
				_lodIds.set(lod, _lods.length);
				_lods.push({levels: [for (level in lod._levels) geometryId(level)], limits: lod._limits.copy(), margin: lod._margin});
			}
			data.lod = _lodIds.get(lod);
		}
		if (mesh is BillboardBatch3D) {
			var bill:BillboardBatch3D = cast mesh;
			data.type = "billboards";
			data.upright = bill.upright;
			data.windResponse = bill.windResponse;
		} else if (mesh is DecalBatch3D) {
			data.type = "decals";
			data.offset = cast(mesh, DecalBatch3D).offset;
		} else {
			data.geometry = geometryId(mesh.geometry);
			if (mesh is MeshChunk3D) {
				var chunk:MeshChunk3D = cast mesh;
				data.type = "chunk";
				data.column = chunk.column;
				data.row = chunk.row;
			} else if (mesh is StaticBatch3D) {
				var batch:StaticBatch3D = cast mesh;
				data.type = "batch";
				data.ends = batch._ends.copy();
				data.parts = batch._ids.copy();
			} else if (mesh is InstancedMesh3D) data.type = "instances";
		}
		if (mesh.instances != null) {
			var matrix:Matrix3D = new Matrix3D();
			var items:Array<Dynamic> = [];
			var instances:InstancedMesh3D = cast mesh;
			for (i in 0...instances.count) {
				instances.getTransformAt(i, matrix);
				var offset:Int = i * 16 + 12;
				var rgb:Int = 0;
				for (channel in 0...3) rgb = (rgb << 8) | Math.round(mesh.instances.values[offset + channel] * 255);
				items.push({matrix: matrix.rawData.copy(), color: rgb});
			}
			data.capacity = instances.capacity;
			data.instances = items;
		}
	}

	private function geometryId(geometry:Geometry3D):Int {
		if (_geometryIds.exists(geometry)) return _geometryIds.get(geometry);
		if (geometry.influences != null) throw "蒙皮几何应使用模型资产引用";
		var id:Int = _asset._geometry.length;
		_geometryIds.set(geometry, id);
		_asset._geometry.push(geometry);
		return id;
	}

	private function materialId(material:Material3D):Int {
		if (_materialIds.exists(material)) return _materialIds.get(material);
		if (material.shader != null || material.reflectionProbe != null) throw "自定义着色器和反射探针需要由项目在加载后绑定";
		var data:Dynamic = Fields.write(material, Fields.MATERIAL);
		for (key in Fields.MAPS) {
			var texture:Texture3D = Reflect.field(material, key);
			if (texture != null) Reflect.setField(data, key, textureId(texture));
		}
		var id:Int = _materials.length;
		_materialIds.set(material, id);
		_materials.push(data);
		return id;
	}

	private function textureId(texture:Texture3D):Int {
		if (_textureIds.exists(texture)) return _textureIds.get(texture);
		var id:Int = _asset._textures.length;
		_textureIds.set(texture, id);
		if (texture is RenderTexture3D) {
			if (cast(texture, RenderTexture3D).disposed) throw "渲染纹理已释放";
			_asset._textures.push(new RenderTexture3D(texture.width, texture.height));
		} else _asset._textures.push(texture);
		return id;
	}

	private function cubeData(cube:CubeTexture3D):Dynamic {
		return {faces: [for (i in 0...6) textureId(cube.getFace(i))], mipmaps: cube.mipmaps};
	}

	private function environment(env:Environment3D):Dynamic {
		var data:Dynamic = Fields.write(env, Fields.ENVIRONMENT);
		data.sun = Fields.write(env.sun, Fields.SUN);
		data.lights = [for (light in env.lights) Fields.write(light, Fields.LIGHT)];
		if (env.skyTexture != null) data.skyTexture = textureId(env.skyTexture);
		if (env.skyCube != null) data.skyCube = cubeData(env.skyCube);
		if (env.sky != null) {
			var sky:Dynamic = Fields.write(env.sky, Fields.SKY);
			if (env.sky.secondTexture != null) sky.secondTexture = textureId(env.sky.secondTexture);
			if (env.sky.secondCube != null) sky.secondCube = cubeData(env.sky.secondCube);
			if (env.sky.volume != null) sky.volume = Fields.write(env.sky.volume, Fields.VOLUME);
			data.sky = sky;
		}
		return data;
	}
}
