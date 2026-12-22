package;

/** 负载参数与采样时长分离，便于按相同条件跨版本比较。 */
typedef CaseConfig = {
	var kind:String;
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
}
