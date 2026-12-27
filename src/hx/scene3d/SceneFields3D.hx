package hx.scene3d;

import hx.geom.Vector3D;
import hx.geom.Matrix3D;

/** 场景文件只读写列出的数据字段，资源与节点引用由单独的索引表解析。 */
@:noCompletion
class SceneFields3D {
	public static final MATERIAL:Array<String> = ("color alpha vertexLighting blendTextureAlpha alphaCutoff maskFactor lit metallic roughness "
		+ "emissive emissiveIntensity receiveShadow occlusionStrength normalScale useVertexColor toon toonBands toonThreshold toonSoftness "
		+ "toonShadowColor toonLightColor toonSpecular toonSpecularThreshold rim rimColor rimStrength rimPower outline outlineColor outlineWidth "
		+ "lightmapStrength lightmapUV lightmapScaleU lightmapScaleV lightmapOffsetU lightmapOffsetV").split(" ");
	public static final MAPS:Array<String> = ["texture", "metallicRoughnessTexture", "occlusionTexture", "emissiveTexture", "normalTexture", "lightmapTexture"];
	public static final CAMERA:Array<String> = ["near", "far", "fieldOfView", "orthographicHeight"];
	public static final MESH:Array<String> = ["frustumCulling", "pickable", "castShadow"];
	public static final ENVIRONMENT:Array<String> = ("ambientColor groundColor ambientIntensity exposure toneMapping skyEnabled skyRotationY "
		+ "skyExposure skyTint skyColor horizonColor fogStart fogEnd fogColor bloomStrength bloomThreshold").split(" ");
	public static final SUN:Array<String> = "color intensity direction shadows shadowCenter shadowExtent shadowResolution shadowBias shadowStrength softShadows".split(" ");
	public static final LIGHT:Array<String> = "color intensity position direction range innerAngle outerAngle".split(" ");
	public static final SKY:Array<String> = ("procedural groundColor blend clouds cloudScale cloudCoverage cloudSoftness cloudOffsetX cloudOffsetY "
		+ "sunVisible sunFollowMainLight sunDirection sunColor sunRadius sunGlow stars starIntensity starDensity starPhase starTwinkle "
		+ "atmosphere atmosphereIntensity atmosphereHaze atmosphereForward moonVisible moonFollowMainLight moonDirection moonColor moonRadius moonGlow").split(" ");
	public static final VOLUME:Array<String> = "quality baseHeight thickness worldScale coverage density offsetX offsetY cloudShadow cloudShadowStrength".split(" ");
	public static final POST:Array<String> = "scale fxaa exposure contrast saturation focusDistance focusRange blurRadius clearColor".split(" ");
	public static final WIND:Array<String> = ["strength", "frequency", "speed", "phase"];
	public static final VIEW:Array<String> = ["enabled", "sky", "interval", "clearColor"];

	public static function number(value:Dynamic):Float {
		if (!(value is Float) || !Math.isFinite(value)) throw "场景数值必须有限";
		return value;
	}

	public static function integer(value:Dynamic):Int {
		if (!(value is Int)) throw "场景索引或尺寸必须是整数";
		return value;
	}

	public static function text(value:Dynamic):String {
		if (!(value is String) || value == "") throw "场景标识必须为非空字符串";
		return value;
	}

	public static function list(value:Dynamic):Array<Dynamic> {
		if (!(value is Array)) throw "场景数据缺少数组";
		return cast value;
	}

	public static function floats(value:Dynamic, length:Int = -1):Array<Float> {
		var items:Array<Dynamic> = list(value);
		if (length >= 0 && items.length != length) throw "场景数组长度错误";
		for (item in items) number(item);
		return cast items;
	}

	public static function vector(value:Dynamic):Vector3D {
		var a:Array<Float> = floats(value, 3);
		return new Vector3D(a[0], a[1], a[2]);
	}

	public static function matrix(value:Dynamic):Matrix3D {
		var a:Array<Float> = floats(value, 16);
		if (a[3] != 0 || a[7] != 0 || a[11] != 0 || a[15] != 1) throw "场景节点需要仿射矩阵";
		return new Matrix3D(a);
	}

	public static function at<T>(items:Array<T>, index:Dynamic):T {
		var i:Int = integer(index);
		if (i < 0 || i >= items.length) throw "场景资源索引越界";
		return items[i];
	}

	public static function write(source:Dynamic, names:Array<String>):Dynamic {
		var data:Dynamic = {};
		for (key in names) {
			var value:Dynamic = Reflect.getProperty(source, key);
			if (value == null) continue;
			if (value is Vector3D) {
				var v:Vector3D = cast value;
				value = [v.x, v.y, v.z];
			}
			Reflect.setField(data, key, value);
		}
		return data;
	}

	public static function read(data:Dynamic, target:Dynamic, names:Array<String>):Void {
		for (key in names) {
			var value:Dynamic = Reflect.field(data, key);
			if (value == null) continue;
			var original:Dynamic = Reflect.getProperty(target, key);
			if (original is Vector3D || key == "direction") value = vector(value);
			else if (original is Bool) {
				if (!(value is Bool)) throw "场景开关必须为布尔值：" + key;
			} else if (original is String) {
				if (value != "off" && value != "low" && value != "high") throw "场景云层档位无效";
			} else number(value);
			Reflect.setProperty(target, key, value);
		}
	}
}
