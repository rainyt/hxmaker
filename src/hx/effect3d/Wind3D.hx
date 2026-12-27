package hx.effect3d;

/** 世界 XZ 平面的风场。调用方推进时钟，所有视图共用同一时刻。 */
class Wind3D {
	public var x(default, null):Float = 1;
	public var z(default, null):Float = 0;
	/** 顶端最大位移相对高度的比例，渲染时限制在 0～0.5。 */
	public var strength:Float = 0.18;
	public var frequency:Float = 1.3;
	public var speed:Float = 2.4;
	public var phase:Float = 0;

	public function new(x:Float = 1, z:Float = 0) {
		setDirection(x, z);
	}

	public function setDirection(x:Float, z:Float):Void {
		var length:Float = Math.sqrt(x * x + z * z);
		if (!(length > 0 && Math.isFinite(length))) throw "风向必须是有效的非零向量";
		this.x = x / length;
		this.z = z / length;
	}

	public inline function update(dt:Float):Void {
		phase = (phase + speed * dt) % (2 * Math.PI);
	}
}
