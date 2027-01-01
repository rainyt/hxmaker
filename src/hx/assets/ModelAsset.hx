package hx.assets;

import hx.animation3d.AnimationPose3D;
import hx.animation3d.AnimationClip3D;
import hx.formats.gltf.GltfData.GltfNodeData;
import hx.formats.gltf.GltfData.GltfSkinData;
import hx.geom.Matrix3D;
import hx.display3d.Model3D;
import hx.formats.gltf.GltfData;
import hx.formats.gltf.GltfData.GltfPrimitiveData;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.material3d.Texture3D;
import hx.render3d.SkinBatch3D.SkinBatchLayout3D;

/** 共享源资产。实例只持有自己的节点、材质参数、姿态和关节矩阵。 */
@:allow(hx.display3d.Model3D)
@:allow(hx.scene3d.SceneWriter3D)
@:allow(hx.render3d.RigidSkin3D)
class ModelAsset {
	private var _data:ModelLayout3D;
	private var _geometry:Array<Array<Geometry3D>>;
	private var _materials:Array<Material3D> = [];
	private var _rest:AnimationPose3D;
	private var _batchLayouts:Map<Int, Array<SkinBatchLayout3D>> = [];
	/** 刚性蒙皮共享数据：关节表、各节点 rest 全局矩阵和按节点缓存的烘焙几何。 */
	private var _rigidSkinData:GltfSkinData;
	private var _restGlobals:Array<Matrix3D>;
	private var _rigidGeometry:Array<haxe.ds.ObjectMap<Geometry3D, Geometry3D>>;
	public var warnings(get, never):Array<String>;

	private function get_warnings():Array<String> {
		return _data.warnings.copy();
	}

	public function new(data:GltfData, textures:Array<Texture3D>, surfaceMaps:Bool = true) {
		// 不持有解析器的索引、法线、压缩图片及原始顶点数组。
		_data = {
			nodes: data.nodes, parents: data.parents, scenes: data.scenes, scene: data.scene,
			skins: data.skins, animations: data.animations, warnings: data.warnings,
			materialIds: [for (mesh in data.meshes) [for (primitive in mesh) primitive.material]]
		};
		_rest = new AnimationPose3D([for (n in data.nodes) n.translation], [for (n in data.nodes) n.rotation], [for (n in data.nodes) n.scale]);
		_geometry = [for (mesh in data.meshes) [for (primitive in mesh) buildGeometry(primitive, surfaceMaps)]];
		for (source in data.materials) {
			var mat:Material3D = new Material3D(source.color, source.alphaMode == "BLEND" ? source.opacity : 1);
			mat.metallic = source.metallicFactor;
			mat.roughness = source.roughnessFactor;
			var e:Array<Float> = source.emissiveFactor;
			mat.emissive = (Std.int(Math.sqrt(e[0]) * 255) << 16) | (Std.int(Math.sqrt(e[1]) * 255) << 8) | Std.int(Math.sqrt(e[2]) * 255);
			mat.occlusionStrength = source.occlusionStrength;
			if (source.metallicRoughnessTexture >= 0) mat.metallicRoughnessTexture = textures[source.metallicRoughnessTexture];
			if (surfaceMaps && source.normalTexture >= 0 && source.normalTexture < textures.length && textures[source.normalTexture] != null) {
				// 法线图保持原始 RGBA8 线性数据，由着色器解码为切线空间向量；不经过基础色处理。
				mat.normalTexture = textures[source.normalTexture];
				mat.normalScale = source.normalScale;
			}
			if (source.occlusionTexture >= 0) mat.occlusionTexture = textures[source.occlusionTexture];
			if (source.emissiveTexture >= 0) mat.emissiveTexture = textures[source.emissiveTexture];
			if (source.baseColorTexture >= 0) {
				mat.texture = textures[source.baseColorTexture];
				if (mat.texture == null) throw "GLB 缺少已解码的基础色贴图";
			}
			mat.blendTextureAlpha = source.alphaMode == "BLEND";
			if (source.alphaMode == "MASK") {
				mat.alphaCutoff = source.alphaCutoff;
				mat.maskFactor = source.opacity;
				if (source.opacity < source.alphaCutoff) mat.alpha = 0;
			}
			_materials.push(mat);
		}
	}

	private static function buildGeometry(p:GltfPrimitiveData, surfaceMaps:Bool):Geometry3D {
		var vertices:Array<Float> = [];
		var uv:Array<Float> = [];
		var skin:Array<Float> = [];
		var normals:Array<Float> = p.normals.length == 0 ? null : [];
		var tangents:Array<Float> = !surfaceMaps || p.tangents == null || p.tangents.length == 0 ? null : [];
		var colors:Array<Float> = p.colors == null || p.colors.length == 0 ? null : [];
		var uvs1:Array<Float> = p.uvs1 == null || p.uvs1.length == 0 ? null : [];
		// 仅复用同一源索引，保留 UV 接缝、硬边和不同权重。无源法线时保留逐面法线。
		var indices:Array<Int> = normals == null ? null : [];
		var lookup:Array<Int> = indices == null ? null : [for (_ in 0...Std.int(p.positions.length / 3)) -1];
		for (index in p.indices) {
			if (lookup != null) {
				var mapped:Int = lookup[index];
				if (mapped >= 0) {
					indices.push(mapped);
					continue;
				}
				lookup[index] = Std.int(vertices.length / 4);
				indices.push(lookup[index]);
			}
			var i:Int = index * 3;
			vertices.push(p.positions[i]);
			vertices.push(p.positions[i + 1]);
			vertices.push(p.positions[i + 2]);
			if (normals != null) for (j in 0...3) normals.push(p.normals[i + j]);
			if (tangents != null) for (j in 0...4) tangents.push(p.tangents[index * 4 + j]);
			if (colors != null) for (j in 0...4) colors.push(p.colors[index * 4 + j]);
			if (uvs1 != null) {
				uvs1.push(p.uvs1[index * 2]);
				uvs1.push(p.uvs1[index * 2 + 1]);
			}
			// 保留无光照模式原有的明暗。
			var light:Float = 1;
			if (p.normals.length > 0)
				light = 0.64 + 0.36 * Math.max(0, -0.36 * p.normals[i] + 0.8 * p.normals[i + 1] + 0.48 * p.normals[i + 2]);
			vertices.push(light);
			uv.push(p.uvs[index * 2]);
			uv.push(p.uvs[index * 2 + 1]);
			if (p.joints.length > 0) {
				for (j in 0...4) skin.push(p.joints[index * 4 + j]);
				for (j in 0...4) skin.push(p.weights[index * 4 + j]);
			}
		}
		if (indices != null && indices.length * 4 == vertices.length) indices = null;
		return new Geometry3D(vertices, uv, skin, normals, indices, tangents, colors, uvs1);
	}

	public function instantiate(sceneIndex:Int = -1):Model3D {
		return new Model3D(this, sceneIndex);
	}
}

/** 实例化所需的只读节点布局。 */
typedef ModelLayout3D = {
	var nodes:Array<GltfNodeData>;
	var parents:Array<Int>;
	var scenes:Array<Array<Int>>;
	var scene:Int;
	var skins:Array<GltfSkinData>;
	var animations:Array<AnimationClip3D>;
	var warnings:Array<String>;
	var materialIds:Array<Array<Int>>;
}
