package hx.timeline;

/** 补间和缓动作用于从当前键到下一键的区间。 */
typedef TimelineKeyframe = {
	var frame:Int;
	var value:Float;
	@:optional var tween:String;
	@:optional var ease:String;
}
