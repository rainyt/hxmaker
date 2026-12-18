package hx.light;

import hx.geom.Vector3D;

/** 主方向光。direction 表示光线传播的世界方向。 */
class DirectionalLight3D {
	public var direction:Vector3D = new Vector3D(0.5, -1, -0.45);
	public var color:Int;
	public var intensity:Float;
	public var shadows:Bool = false;
	public var shadowCenter:Vector3D = new Vector3D();
	/** 正交阴影覆盖区域的边长，单位为世界坐标。 */
	public var shadowExtent:Float = 12;
	public var shadowResolution:Int = 512;
	public var shadowBias:Float = 0.001;
	public var shadowStrength:Float = 0.8;
	public var softShadows:Bool = false;

	public function new(color:Int = 0xfff1da, intensity:Float = 3) {
		this.color = color;
		this.intensity = intensity;
	}
}
