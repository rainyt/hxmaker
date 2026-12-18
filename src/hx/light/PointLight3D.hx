package hx.light;

import hx.geom.Vector3D;

/** 世界空间中的局部光源。设置方向后启用聚光，角度为光锥半角。 */
class PointLight3D {
	public var position:Vector3D = new Vector3D();
	public var color:Int;
	public var intensity:Float;
	public var range:Float;
	public var direction:Vector3D;
	public var innerAngle:Float = 18;
	public var outerAngle:Float = 30;

	public function new(color:Int = 0xffffff, intensity:Float = 5, range:Float = 6) {
		this.color = color;
		this.intensity = intensity;
		this.range = range;
	}
}
