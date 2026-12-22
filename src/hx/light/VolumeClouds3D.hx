package hx.light;

/**
 * 可选的 P3 体积云配置，仅在 Sky3D.procedural=true 且 sky.volume 非 null 时生效。
 * 与原 P1 解析云互斥：两者同时请求时体积云优先，P1 云作为失败回退请求保留。
 * 这里只保存图形参数；时间、风偏移推进由调用方更新。
 */
class VolumeClouds3D {
	/** 体积云请求档位。low 和 high 分别最多读取 4 和 8 次纹理，含一次细节采样。实际档位受场景画质限制。 */
	public var quality:CloudQuality3D = HIGH;
	/** 云底世界高度与厚度（世界单位）。 */
	public var baseHeight:Float = 16;
	public var thickness:Float = 12;
	/** 世界尺度（越小云团越密），覆盖 0..1，密度 0..4。 */
	public var worldScale:Float = 160;
	public var coverage:Float = 0.55;
	public var density:Float = 0.85;
	/** 风偏移（二维噪声 UV 偏移），由调用方按时间推进。 */
	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	/** 独立云影开关与强度 0..1；强度为 0 只关闭云影，不关闭体积云。 */
	public var cloudShadow:Bool = false;
	public var cloudShadowStrength:Float = 0.72;

	public function new() {}
}
