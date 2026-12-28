package hx.scene3d;

import haxe.Json;
import haxe.crypto.Base64;
import hx.assets.ModelAsset;
import hx.display3d.Camera3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.RenderTexture3D;
import hx.material3d.Texture3D;
import hx.scene3d.SceneFields3D as Fields;

/** 可反复实例化的场景资产。几何及普通纹理共享，节点和可变材质按实例创建。 */
@:allow(hx.scene3d)
class SceneAsset3D {
	public static inline var VERSION:Int = 1;
	public var isPrefab(get, never):Bool;
	public var geometryCount(get, never):Int;
	public var textureCount(get, never):Int;
	public var materialCount(get, never):Int;

	private var _data:Dynamic;
	private var _geometry:Array<Geometry3D> = [];
	private var _textures:Array<Texture3D> = [];
	private var _models:Map<String, ModelAsset>;

	private function new(data:Dynamic, models:Map<String, ModelAsset>) {
		_data = data;
		_models = models;
	}

	private inline function get_isPrefab():Bool return _data.kind == "prefab";
	private inline function get_geometryCount():Int return _geometry.length;
	private inline function get_textureCount():Int return _textures.length;
	private inline function get_materialCount():Int return _data.materials.length;

	/** ids 为调用者指定的稳定标识，未指定的节点按遍历顺序分配标识。 */
	public static function capture(scene:Scene3D, camera:Camera3D = null, ids:Map<String, Node3D> = null,
			models:Map<String, ModelAsset> = null):SceneAsset3D {
		if (scene == null || scene.isDisposed) throw "需要有效的三维场景";
		return new SceneWriter3D(ids, models).capture(scene.root, scene, camera);
	}

	/** 外部模型只从调用方已加载的资源表中解析。 */
	public static function parse(json:String, models:Map<String, ModelAsset> = null):SceneAsset3D {
		var data:Dynamic = Json.parse(json);
		if (data == null || data.format != "hxmaker.scene" || data.version != VERSION || (data.kind != "scene" && data.kind != "prefab"))
			throw "场景格式或版本不受支持";
		if (Fields.list(data.nodes).length == 0) throw "场景缺少根节点";
		Fields.list(data.materials);
		var asset:SceneAsset3D = new SceneAsset3D(data, models);
		for (entry in Fields.list(data.geometries)) {
			var indices:Array<Int> = null;
			if (entry.indices != null) {
				var ids:Array<Dynamic> = Fields.list(entry.indices);
				for (id in ids) Fields.integer(id);
				indices = cast ids;
			}
			asset._geometry.push(new Geometry3D(Fields.floats(entry.vertices), stream(entry.uvs), null, stream(entry.normals),
				indices, stream(entry.tangents), stream(entry.colors), stream(entry.uvs1)));
		}
		for (entry in Fields.list(data.textures)) {
			var width:Int = Fields.integer(entry.width), height:Int = Fields.integer(entry.height);
			if (width < 1 || height < 1) throw "场景纹理尺寸无效";
			if (entry.render == true) {
				asset._textures.push(new RenderTexture3D(width, height));
			} else {
				var pixels:String = Fields.text(entry.rgba);
				if (pixels.length != Math.ceil(width * 4.0 * height / 3) * 4) throw "场景纹理字节数错误";
				asset._textures.push(new Texture3D(width, height, Base64.decode(pixels),
					entry.wrapU == null ? 33071 : Fields.integer(entry.wrapU), entry.wrapV == null ? 33071 : Fields.integer(entry.wrapV),
					entry.linear != false, entry.minFilter == null ? 9729 : Fields.integer(entry.minFilter)));
			}
		}
		// 解码后只持有运行时资源，释放大数组及像素字符串。
		Reflect.deleteField(data, "geometries");
		Reflect.deleteField(data, "textures");
		return asset;
	}

	private static function stream(value:Dynamic):Array<Float> return value == null ? null : Fields.floats(value);

	public function instantiate(world:hx.collision3d.CollisionWorld3D = null):SceneInstance3D {
		var instance:SceneInstance3D = new SceneReader3D(this).build();
		if (world != null) {
			try instance.bindInteractions(world) catch (error:Dynamic) {
				instance.dispose();
				throw error;
			}
		}
		return instance;
	}

	/** 仅在真正导出时展开资源表，内存中的 Prefab 可直接复用原始几何。 */
	public function toJson(pretty:Bool = false):String {
		var data:Dynamic = Reflect.copy(_data);
		var geometries:Array<Dynamic> = [];
		for (geometry in _geometry) {
			// 统一省略不存在的顶点流，避免首次导出与重读后导出的字段不同。
			var record:Dynamic = {vertices: geometry.getVertexData(), normals: geometry.normals()};
			if (geometry.indexed) record.indices = [for (i in 0...geometry.elementCount) geometry.indexAt(i)];
			if (geometry.uvs != null) record.uvs = geometry.uvs;
			if (geometry.uvs1 != null) record.uvs1 = geometry.uvs1;
			if (geometry.tangents != null) record.tangents = geometry.tangents;
			if (geometry.colors != null) record.colors = geometry.colors;
			geometries.push(record);
		}
		var textures:Array<Dynamic> = [];
		for (texture in _textures) {
			if (texture is RenderTexture3D) textures.push({render: true, width: texture.width, height: texture.height});
			else textures.push({
				width: texture.width, height: texture.height, rgba: Base64.encode(texture.pixels),
				wrapU: texture.wrapU, wrapV: texture.wrapV, linear: texture.linear, minFilter: texture.minFilter
			});
		}
		data.geometries = geometries;
		data.textures = textures;
		return Json.stringify(data, null, pretty ? "  " : null);
	}
}
