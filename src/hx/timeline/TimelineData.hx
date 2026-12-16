package hx.timeline;

/** 与显示树无关的时间轴描述。绑定后修改数据需重新创建播放器。 */
typedef TimelineData = {
	var id:String;
	var endFrame:Int;
	var tracks:Array<TimelineTrack>;
	@:optional var fps:Int;
	@:optional var auto:Bool;
	@:optional var playTimes:Int;
	@:optional var direction:String;
	@:optional var yoyo:Bool;
}
