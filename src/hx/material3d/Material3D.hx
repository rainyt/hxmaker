package hx.material3d;

import hx.light.ReflectionProbe3D;
import hx.material3d.MaterialShader3D.MaterialParamKind3D;
import hx.material3d.MaterialShader3D.MaterialShaderParam3D;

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
	/** 6.3 通用材质扩展：自定义着色器、顶点色、Toon/边缘光、描边与 Lightmap。默认关闭，不改变旧 PBR 路径。 */
	public var shader(default, set):MaterialShader3D = null;
	/** 自定义 shader 的 8 个 vec4 参数槽，长度固定 32；前 4 个传给旧函数签名，其余通过 uShaderParams[4..7] 读取。clone 时复制隔离。 */
	public var shaderParams(default, null):Array<Float>;
	public var useVertexColor:Bool = false;
	public var toon:Bool = false;
	/** 色阶数量 2..4。 */
	public var toonBands:Int = 2;
	public var toonThreshold:Float = 0.35;
	public var toonSoftness:Float = 0.08;
	public var toonShadowColor:Int = 0x4a4670;
	public var toonLightColor:Int = 0xfff1d6;
	public var toonSpecular:Float = 0.5;
	public var toonSpecularThreshold:Float = 0.8;
	public var rim:Bool = false;
	public var rimColor:Int = 0xffffff;
	public var rimStrength:Float = 0.5;
	public var rimPower:Float = 2.5;
	/** 外轮廓描边，默认关闭；宽度单位近似裁剪空间像素。 */
	public var outline:Bool = false;
	public var outlineColor:Int = 0x161826;
	public var outlineWidth:Float = 1.5;
	/** RGBA8 Lightmap：RGB 为 sRGB 编码的烘焙辐照度，A 为覆盖权重；采样一次。 */
	public var lightmapTexture:Texture3D;
	public var lightmapStrength:Float = 1.0;
	public var lightmapUV:Int = 0;
	public var lightmapScaleU:Float = 1.0;
	public var lightmapScaleV:Float = 1.0;
	public var lightmapOffsetU:Float = 0.0;
	public var lightmapOffsetV:Float = 0.0;
	public inline function hasSurfaceMaps():Bool {
		return metallicRoughnessTexture != null || occlusionTexture != null || emissiveTexture != null || (normalTexture != null && normalScale != 0);
	}

	/** 受光材质是否启用了额外着色或顶点数据。 */
	public inline function hasExtendedFeatures():Bool {
		return lit && (shader != null || useVertexColor || toon || (rim && rimStrength > 0) || (outline && outlineWidth > 0) || (lightmapTexture != null && lightmapStrength > 0));
	}

	/** 合批时共享同一套风格参数，基础色和粗糙度仍由各个纹理槽独立提供。 */
	@:noCompletion public function matchesBatchStyle(other:Material3D):Bool {
		if (shader != null || lightmapTexture != null || other.shader != null || other.lightmapTexture != null) return false;
		if (this == other) return true;
		if (useVertexColor != other.useVertexColor || toon != other.toon || rim != other.rim || outline != other.outline) return false;
		if (toon && (toonBands != other.toonBands || toonThreshold != other.toonThreshold || toonSoftness != other.toonSoftness
			|| toonLightColor != other.toonLightColor || toonShadowColor != other.toonShadowColor
			|| toonSpecular != other.toonSpecular || toonSpecularThreshold != other.toonSpecularThreshold)) return false;
		if (rim && (rimColor != other.rimColor || rimStrength != other.rimStrength || rimPower != other.rimPower)) return false;
		return !outline || (outlineColor == other.outlineColor && outlineWidth == other.outlineWidth);
	}

	private function set_shader(value:MaterialShader3D):MaterialShader3D {
		if (shader == value) return value;
		shader = value;
		shaderParams = value == null ? null : value.defaults.copy();
		return value;
	}

	/** 写入标量参数槽的 .x。 */
	public function setShaderScalar(index:Int, value:Float):Void {
		requireShaderParam(index, SCALAR);
		if (!Math.isFinite(value)) throw "材质着色标量参数必须有限";
		shaderParams[index * 4] = value;
	}

	/** 写入向量参数槽的 .xyz。 */
	public function setShaderVector(index:Int, x:Float, y:Float, z:Float):Void {
		requireShaderParam(index, VECTOR);
		if (!Math.isFinite(x) || !Math.isFinite(y) || !Math.isFinite(z)) throw "材质着色向量参数必须有限";
		var base:Int = index * 4;
		shaderParams[base] = x;
		shaderParams[base + 1] = y;
		shaderParams[base + 2] = z;
	}

	/** 写入线性 RGB 颜色参数槽（十六进制按 sRGB 输入解码）。 */
	public function setShaderColor(index:Int, color:Int, intensity:Float = 1.0):Void {
		requireShaderParam(index, COLOR);
		if (!Math.isFinite(intensity)) throw "材质着色颜色强度必须有限";
		var base:Int = index * 4;
		shaderParams[base] = srgbToLinear(((color >> 16) & 255) / 255) * intensity;
		shaderParams[base + 1] = srgbToLinear(((color >> 8) & 255) / 255) * intensity;
		shaderParams[base + 2] = srgbToLinear((color & 255) / 255) * intensity;
		shaderParams[base + 3] = 1.0;
	}

	private function requireShaderParam(index:Int, kind:MaterialParamKind3D):MaterialShaderParam3D {
		if (shader == null || index < 0 || index >= shader.paramCount) throw "自定义材质参数索引越界";
		var param:MaterialShaderParam3D = shader.params[index];
		if (param.kind != kind) throw "自定义材质参数类型不匹配：" + param.name;
		return param;
	}

	private static inline function srgbToLinear(value:Float):Float {
		return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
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
		copy.shader = shader;
		if (shader != null) for (i in 0...shaderParams.length) copy.shaderParams[i] = shaderParams[i];
		copy.useVertexColor = useVertexColor;
		copy.toon = toon;
		copy.toonBands = toonBands;
		copy.toonThreshold = toonThreshold;
		copy.toonSoftness = toonSoftness;
		copy.toonShadowColor = toonShadowColor;
		copy.toonLightColor = toonLightColor;
		copy.toonSpecular = toonSpecular;
		copy.toonSpecularThreshold = toonSpecularThreshold;
		copy.rim = rim;
		copy.rimColor = rimColor;
		copy.rimStrength = rimStrength;
		copy.rimPower = rimPower;
		copy.outline = outline;
		copy.outlineColor = outlineColor;
		copy.outlineWidth = outlineWidth;
		copy.lightmapTexture = lightmapTexture;
		copy.lightmapStrength = lightmapStrength;
		copy.lightmapUV = lightmapUV;
		copy.lightmapScaleU = lightmapScaleU;
		copy.lightmapScaleV = lightmapScaleV;
		copy.lightmapOffsetU = lightmapOffsetU;
		copy.lightmapOffsetV = lightmapOffsetV;
		copy.blendTextureAlpha = blendTextureAlpha;
		copy.alphaCutoff = alphaCutoff;
		copy.maskFactor = maskFactor;
		return copy;
	}
}
