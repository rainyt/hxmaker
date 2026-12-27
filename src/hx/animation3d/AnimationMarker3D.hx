package hx.animation3d;

/** 片段上的只读时间点，秒数相对片段起点。 */
class AnimationMarker3D {
	public var name(default, null):String;
	public var time(default, null):Float;

	public function new(name:String, time:Float) {
		if (name == null || name == "" || !(time >= 0 && Math.isFinite(time)))
			throw "动画时间点需要非空名称和非负有限秒数";
		this.name = name;
		this.time = time;
	}
}
