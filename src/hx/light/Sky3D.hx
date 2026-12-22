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

	/**
	 * P2 可控星空，仅在 procedural=true 时生效，默认关闭。
	 * 星点方位使用 skyRotationY 旋转；强度或密度为 0 时不启用星空着色器。
	 * starPhase 为周期 0..1 的闪烁相位，starTwinkle 为 0..1 闪烁幅度，均由调用方推进。
	 */
	public var stars:Bool = false;
	public var starIntensity:Float = 1.0;
	public var starDensity:Float = 0.55;
	public var starPhase:Float = 0;
	public var starTwinkle:Float = 0;

	/**
	 * P2 轻量近似大气散射，仅在 procedural=true 时生效，默认关闭。
	 * 大气使用与日轮解耦的太阳方向：sunFollowMainLight=true 时取主光反向，否则取 sunDirection；
	 * 即使 sunVisible=false 仍可产生散射。强度为 0 时不启用大气着色器。
	 */
	public var atmosphere:Bool = false;
	public var atmosphereIntensity:Float = 1.0;
	/** 0..1，控制地平线雾霾与前向光晕宽度。 */
	public var atmosphereHaze:Float = 0.35;
	/** 0..1，控制 Mie 风格前向光晕比例。 */
	public var atmosphereForward:Float = 0.65;

	/**
	 * P3 可选体积云配置，默认 null。仅 procedural=true 时生效且与 P1 解析云互斥；
	 * 设置后由引擎按质量和纹理能力降级，时间与风偏移由调用方推进。
	 */
	public var volume:VolumeClouds3D;

	/** 月亮独立开关、世界空间方向、颜色、角半径（度）与光晕强度。 */
	public var moonVisible:Bool = false;
	public var moonFollowMainLight:Bool = false;
	public var moonDirection:Vector3D = new Vector3D(-0.40, 0.52, -0.74);
	public var moonColor:Int = 0xdfe9ff;
	public var moonRadius:Float = 1.6;
	public var moonGlow:Float = 0.35;

	public function new() {}
}
