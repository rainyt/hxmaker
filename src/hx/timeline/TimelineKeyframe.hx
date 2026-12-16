package hx.timeline;

/** 补间和缓动作用于从当前键到下一键的区间。 */
typedef TimelineKeyframe = {
	var frame:Int;
	var value:Float;
	/** 默认保持当前值，填写 linear 才向下一键补间。 */
	@:optional var tween:String;
	@:optional var ease:String;
}
