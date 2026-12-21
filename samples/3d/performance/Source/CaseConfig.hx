package;

/** 负载参数与采样时长分离，便于按相同条件跨版本比较。 */
typedef CaseConfig = {
	var kind:String;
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
}
