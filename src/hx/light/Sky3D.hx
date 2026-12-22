package hx.light;

import hx.geom.Vector3D;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;

/**
 * 可选的高级天空参数。Environment3D.sky 默认 null，原有天空行为完全不变。
 * 这里只保存图形参数，不包含时间、天气或游戏业务；云偏移、日月方向由调用方更新。
 * 修改字段后，手动重绘场景需要调用 scene.requestRender()。
 */
class Sky3D {
	/** 程序化天空：使用 env.skyColor 作为天顶色、env.horizonColor 与 groundColor，优先于环境贴图。 */
	public var procedural:Bool = false;
	/** 程序化天空的下半球颜色。 */
	public var groundColor:Int = 0x263041;

	/** 第二张六面天空，与 env.skyCube 同类混合。 */
	public var secondCube:CubeTexture3D;
	/** 第二张全景天空，与 env.skyTexture 同类混合。 */
	public var secondTexture:Texture3D;
	/** 混合权重 0..1：0 用主天空，1 用第二天空，中间值双采样；仅支持同类纹理。 */
	public var blend:Float = 0;

	/** 请求的动态云层档位；低画质关闭，中画质至多低档，高档与默认档尊重请求。 */
	public var clouds:CloudQuality3D = OFF;
	public var cloudScale:Float = 1.45;
	public var cloudCoverage:Float = 0.48;
	public var cloudSoftness:Float = 0.28;
	/** 云层纹理坐标偏移，由调用方按时间和风向推进。 */
	public var cloudOffsetX:Float = 0;
	public var cloudOffsetY:Float = 0;

	/** 太阳独立开关、世界空间方向（从原点指向太阳）、颜色、角半径（度）与光晕强度。 */
	public var sunVisible:Bool = false;
	/** 为真时取主方向光传播方向的反向作为太阳方向；主光方向为零向量时太阳不绘制。 */
	public var sunFollowMainLight:Bool = true;
	public var sunDirection:Vector3D = new Vector3D(0.35, 0.72, -0.60);
	public var sunColor:Int = 0xfff1d0;
	public var sunRadius:Float = 2.2;
	public var sunGlow:Float = 1.0;

	/** 月亮独立开关、世界空间方向、颜色、角半径（度）与光晕强度。 */
	public var moonVisible:Bool = false;
	public var moonFollowMainLight:Bool = false;
	public var moonDirection:Vector3D = new Vector3D(-0.40, 0.52, -0.74);
	public var moonColor:Int = 0xdfe9ff;
	public var moonRadius:Float = 1.6;
	public var moonGlow:Float = 0.35;

	public function new() {}
}
