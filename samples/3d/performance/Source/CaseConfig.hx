package;

/** 负载参数与采样时长分离，便于按相同条件跨版本比较。 */
typedef CaseConfig = {
	var kind:String;
	/** 仅视口实验保存镜头参数。 */
	var views:SampleViews;
	var effects:LakeSettings;
	var spatial:Bool;
	var lod:Bool;
	var pose:String;
	var sky:String;
	var yaw:Int;
	var perspective:Bool;
	var regionMode:String;
	var budget:Int;
	var hold:Int;
	var draw:String;
	var chunk:Int;
	var indexed:Bool;
	var count:Int;
	var batch:String;
	var skin:String;
	var shadow:Int;
	var animation:Bool;
	var lighting:Bool;
	var bloom:Bool;
	var gpuTimer:Bool;
	/** 请求画质档位：default、auto、low、medium、high。旧基线可能没有该字段。 */
	var quality:String;
	/** 请求的局部光源数量，支持 0、1、2；旧基线缺失时按 1 兼容。 */
	var lights:Int;
	/** 双天空混合权重 0..100；旧基线缺失按 0 兼容。 */
	var mix:Int;
	/** 动态云层请求：off、low、high；旧基线缺失按 off 兼容。 */
	var clouds:String;
	/** 太阳预设：off、follow、noon、dusk。 */
	var sunPreset:String;
	/** 月亮预设：off、night、follow。 */
	var moonPreset:String;
	/** P2 请求星空与大气开关；旧基线缺失按 false。 */
	var stars:Bool;
	var atmosphere:Bool;
	/** 星空密度 0..100，默认 55。 */
	var starDensity:Int;
	/** 太阳高度角（度），SampleSky.NO_SUN_HEIGHT 表示跟随预设方向。 */
	var sunHeight:Int;
	/** P3 体积云请求：off、low、high；旧基线缺失按 off 兼容。 */
	var volume:String;
	/** P3 独立云影开关；旧基线缺失按 false 兼容。 */
	var cloudShadow:Bool;
	/** P3 体积云覆盖量 0..100，默认 55。 */
	var volumeCoverage:Int;
	/** 6.2 法线贴图、全局 IBL 与局部反射探针请求；旧基线缺失按关闭与默认强度兼容。 */
	var normal:Bool;
	var ibl:Bool;
	var probe:Bool;
	/** 法线强度百分比 0..200，默认 100。 */
	var normalScale:Int;
	/** 全局 IBL 漫射 / 镜面强度百分比 0..200，默认 100。 */
	var iblDiffuse:Int;
	var iblSpecular:Int;
	/** 示例球体粗糙度偏移百分比 -50..50，默认 0。 */
	var roughnessOffset:Int;
	/** 6.3 材质实验开关与参数；旧基线缺失按全部关闭和默认参数兼容。 */
	var toon:Bool;
	var rim:Bool;
	var outline:Bool;
	var lightmap:Bool;
	var vertexColor:Bool;
	var custom:Bool;
	/** 色阶 2..4，阈值/过渡 0..100，边缘光 0..200%，描边宽度 0.1px 单位 0..80。 */
	var toonBands:Int;
	var toonThreshold:Int;
	var toonSoftness:Int;
	var rimStrength:Int;
	var outlineWidth:Int;
	var lightmapStrength:Int;
	var customShift:Int;
}
