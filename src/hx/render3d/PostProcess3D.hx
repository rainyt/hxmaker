package hx.render3d;

/** 主相机可选的后处理。默认值全部中性，按实际启用的功能合并为一次合成。 */
class PostProcess3D {
	/** 主相机绘制尺寸相对主视口的比例，范围 0.25～2。 */
	public var scale:Float = 1;
	public var fxaa:Bool = false;
	/** 对已着色颜色做曝光、对比度和饱和度调整，1 表示保持原值。 */
	public var exposure:Float = 1;
	public var contrast:Float = 1;
	public var saturation:Float = 1;
	/** 正焦平面到相机的轴向距离，单位与场景相同。 */
	public var focusDistance:Float = 5;
	/** 从正焦到最大散焦的单侧过渡距离。 */
	public var focusRange:Float = 2;
	/** 最大散焦半径，单位为渲染像素。0 表示不采样深度。 */
	public var blurRadius:Float = 0;
	/** 主相机离屏且没有天空时的背景色。 */
	public var clearColor:Int = 0x101827;
	public function new() {}
	public inline function active():Bool {
		return scale != 1 || fxaa || exposure != 1 || contrast != 1 || saturation != 1 || blurRadius > 0;
	}
}
