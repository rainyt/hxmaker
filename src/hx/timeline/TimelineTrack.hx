package hx.timeline;

/** 同一目标的每个属性只允许一条轨道。 */
typedef TimelineTrack = {
	var target:String;
	var property:String;
	var keys:Array<TimelineKeyframe>;
}
