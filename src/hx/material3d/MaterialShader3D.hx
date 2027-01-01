package hx.material3d;

import haxe.ds.ReadOnlyArray;

/** 自定义材质参数的语义类型，仅用于校验和打包约定；着色器统一以 vec4 槽位接收。 */
enum abstract MaterialParamKind3D(String) {
	var SCALAR = "scalar";
	var VECTOR = "vector";
	var COLOR = "color";
}

/** 一个自定义着色器参数槽。标量使用 .x，向量使用 .xyz，颜色使用线性 .rgb。 */
class MaterialShaderParam3D {
	public var name(default, null):String;
	public var kind(default, null):MaterialParamKind3D;
	/** 规范化后的四分量默认值，长度固定为 4。 */
	public var defaults(default, null):ReadOnlyArray<Float>;

	public function new(name:String, kind:MaterialParamKind3D, defaults:Array<Float> = null) {
		if (name == null || name.length == 0) throw "材质着色参数缺少名称";
		this.name = name;
		if (kind != SCALAR && kind != VECTOR && kind != COLOR) throw "未知材质参数类型";
		this.kind = kind;
		var values:Array<Float> = [for (_ in 0...4) 0.0];
		if (kind == VECTOR || kind == COLOR) values[3] = kind == COLOR ? 1.0 : 0.0;
		if (defaults != null) {
			var expected:Int = kind == SCALAR ? 1 : 3;
			if (defaults.length != expected) throw "材质着色参数默认值数量不匹配：" + name;
			for (i in 0...expected) {
				var value:Float = defaults[i];
				if (!Math.isFinite(value)) throw "材质着色参数默认值必须有限：" + name;
				values[i] = value;
			}
		}
		this.defaults = values;
	}
}

/**
 * 不可变的自定义 GLSL ES 1.00 片段函数描述，可在多个材质间共享。
 * 调用方在本地源码中提供可选函数（签名见文档）：
 *   void customSurface(inout vec3 albedo, inout float metallic, inout float roughness,
 *       inout vec3 emission, vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv,
 *       vec4 p0, vec4 p1, vec4 p2, vec4 p3)
 *   vec3 customShade(vec3 color, vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv,
 *       vec3 albedo, vec4 p0, vec4 p1, vec4 p2, vec4 p3)
 *   float customAlpha(vec3 color, vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv,
 *       vec3 albedo, vec4 p0, vec4 p1, vec4 p2, vec4 p3)
 * 仅接受程序内显式构造的源码，不从 GLB、URL 等外部数据读取。
 * customAlpha 返回逐片元的透明度倍率，网格仍需位于透明队列才会混合。
 * 为保持旧着色器源码兼容，前 4 个参数槽仍按 p0~p3 传入上述函数；
 * 第 5~8 个槽位不进入函数签名，由自定义代码直接读取 uShaderParams[4..7]。
 */
class MaterialShader3D {
	/** 自定义材质参数槽数量，对应 uShaderParams[MAX_PARAMS]；前 4 个为旧调用约定保留。 */
	public static inline var MAX_PARAMS:Int = 8;
	private static var _nextId:Int = 1;

	public var id(default, null):Int;
	public var surfaceCode(default, null):String;
	public var shadeCode(default, null):String;
	public var alphaCode(default, null):String;
	public var params(default, null):ReadOnlyArray<MaterialShaderParam3D>;
	public var defaults(default, null):ReadOnlyArray<Float>;

	public var paramCount(get, never):Int;
	public inline function get_paramCount():Int return params.length;

	public function new(surfaceCode:String = null, shadeCode:String = null, params:Array<MaterialShaderParam3D> = null, alphaCode:String = null) {
		var surface:String = surfaceCode == null ? null : StringTools.trim(surfaceCode);
		var shade:String = shadeCode == null ? null : StringTools.trim(shadeCode);
		var alpha:String = alphaCode == null ? null : StringTools.trim(alphaCode);
		if (surface != null && surface.length == 0) surface = null;
		if (shade != null && shade.length == 0) shade = null;
		if (alpha != null && alpha.length == 0) alpha = null;
		if (surface == null && shade == null && alpha == null) throw "自定义材质着色器至少需要 surface、shade 或 alpha 函数";
		this.surfaceCode = surface;
		this.shadeCode = shade;
		this.alphaCode = alpha;
		var list:Array<MaterialShaderParam3D> = params == null ? [] : params.copy();
		if (list.length > MAX_PARAMS) throw "自定义材质最多支持 " + MAX_PARAMS + " 个 vec4 参数槽";
		this.params = list;
		var packed:Array<Float> = [for (_ in 0...MAX_PARAMS * 4) 0.0];
		for (i in 0...list.length) {
			var p:MaterialShaderParam3D = list[i];
			if (p == null) throw "自定义材质参数不能为空";
			for (j in 0...4) packed[i * 4 + j] = p.defaults[j];
		}
		defaults = packed;
		id = _nextId++;
	}
}
