package hx.material3d;

import hx.light.ReflectionProbe3D;

/** 可在网格之间共享的基础材质。关闭顶点亮度时使用纯色。 */
class Material3D {
	/** 共享材质跨越完全透明边界时，刷新空间索引的可见计数。 */
	@:noCompletion public static var visibilityVersion(default, null):Int = 0;
	public var color:Int;
	public var alpha(default, set):Float = 1;
	public var vertexLighting:Bool;
	public var texture:Texture3D;
	public var blendTextureAlpha:Bool = false;
	public var alphaCutoff:Float = -1;
	public var maskFactor:Float = 1;
	/** 以下参数仅在场景设置了光照环境时生效。 */
	public var lit:Bool = true;
	public var metallic:Float = 0;
	public var roughness:Float = 0.65;
	public var emissive:Int = 0;
	public var emissiveIntensity:Float = 1;
	public var receiveShadow:Bool = true;
	public var metallicRoughnessTexture:Texture3D;
	public var occlusionTexture:Texture3D;
	public var emissiveTexture:Texture3D;
	public var occlusionStrength:Float = 1;
	/** 切线空间法线贴图与强度；默认 null 不增加法线采样或切线顶点数据。 */
	public var normalTexture:Texture3D;
	public var normalScale:Float = 1;
	/** 显式绑定局部反射探针；null 时按场景探针列表和位置选择。 */
	public var reflectionProbe:ReflectionProbe3D;
	public inline function hasSurfaceMaps():Bool {
		return metallicRoughnessTexture != null || occlusionTexture != null || emissiveTexture != null || (normalTexture != null && normalScale != 0);
	}

	public function new(color:Int = 0xffffff, alpha:Float = 1, vertexLighting:Bool = true) {
		this.color = color;
		this.alpha = alpha;
		this.vertexLighting = vertexLighting;
	}

	private function set_alpha(value:Float):Float {
		if (!(value >= 0 && value <= 1)) throw "三维材质透明度必须在 0 到 1 之间";
		if ((alpha == 0) != (value == 0)) visibilityVersion++;
		return alpha = value;
	}

	public inline function clone():Material3D {
		var copy:Material3D = new Material3D(color, alpha, vertexLighting);
		copy.texture = texture;
		copy.lit = lit;
		copy.metallic = metallic;
		copy.roughness = roughness;
		copy.emissive = emissive;
		copy.emissiveIntensity = emissiveIntensity;
		copy.receiveShadow = receiveShadow;
		copy.metallicRoughnessTexture = metallicRoughnessTexture;
		copy.occlusionTexture = occlusionTexture;
		copy.emissiveTexture = emissiveTexture;
		copy.occlusionStrength = occlusionStrength;
		copy.normalTexture = normalTexture;
		copy.normalScale = normalScale;
		copy.reflectionProbe = reflectionProbe;
		copy.blendTextureAlpha = blendTextureAlpha;
		copy.alphaCutoff = alphaCutoff;
		copy.maskFactor = maskFactor;
		return copy;
	}
}
