package hx.light;

import hx.material3d.Texture3D;
import hx.material3d.CubeTexture3D;

/** 可选的前向光照环境。局部光和主光共用一次网格提交。 */
class Environment3D {
	public static inline var MAX_LOCAL_LIGHTS:Int = 3;
	public var sun(default, null):DirectionalLight3D = new DirectionalLight3D();
	public var lights(default, null):Array<PointLight3D> = [];
	public var ambientColor:Int = 0xb4d3ff;
	public var groundColor:Int = 0x766a67;
	public var ambientIntensity:Float = 0.42;
	public var exposure:Float = 1;
	public var toneMapping:Bool = true;
	/** 启用渐变天空，可选提供等距柱状全景纹理。 */
	public var skyEnabled:Bool = false;
	public var skyTexture:Texture3D;
	/** 六面立方体贴图优先于全景和渐变背景。 */
	public var skyCube:CubeTexture3D;
	/** 可选高级天空参数，默认 null 完全沿用渐变、全景和六面天空盒的原有路径。 */
	public var sky:Sky3D;
	/** 可选环境 IBL 资源；默认 null 保持原半球环境光与反射路径。 */
	public var ibl:EnvironmentIBL3D;
	public var iblEnabled:Bool = true;
	public var iblDiffuseIntensity:Float = 1;
	public var iblSpecularIntensity:Float = 1;
	public var iblRotationY:Float = 0;
	/** 天空绕世界 Y 轴的旋转角度，单位为度。 */
	public var skyRotationY:Float = 0;
	public var skyExposure:Float = 1;
	public var skyTint:Int = 0xffffff;
	public var skyColor:Int = 0x162846;
	public var horizonColor:Int = 0x7d99b2;
	/** 线性雾。结束距离大于起始距离时启用。 */
	public var fogStart:Float = 0;
	public var fogEnd:Float = 0;
	public var fogColor:Int = 0x7d99b2;
	/** 正值时开启低分辨率泛光，阈值使用色调映射后的亮度。 */
	public var bloomStrength:Float = 0;
	public var bloomThreshold:Float = 0.8;

	public function new() {}

	public function addLight(light:PointLight3D):Void {
		if (light == null || lights.indexOf(light) >= 0) return;
		if (lights.length >= MAX_LOCAL_LIGHTS) throw "每个环境最多支持三个局部光源";
		lights.push(light);
	}

	public function removeLight(light:PointLight3D):Bool {
		return lights.remove(light);
	}
}
