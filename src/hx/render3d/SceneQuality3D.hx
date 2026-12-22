package hx.render3d;

/**
 * 可选的场景画质上限，默认场景保持 null 并完全沿用原有行为。
 * 这里只限制调用方已在 Environment3D、灯光和材质上开启的效果，不会修改或复制这些对象。
 * 直接在字段上自定义后，手动重绘的场景需要调用 scene.requestRender()。
 */
class SceneQuality3D {
	/** 档位。切换档位会把四个限制字段重置为该档默认值，之后可继续单独修改。 */
	public var tier(default, set):QualityTier3D;

	/** 是否允许主光阴影。关闭后不分配阴影目标、不执行阴影队列裁剪。 */
	public var allowShadows:Bool = true;
	/** 是否允许泛光。关闭后释放泛光目标且不提交提取与模糊。 */
	public var allowBloom:Bool = true;
	/** 阴影分辨率上限，0 表示不额外限制；实际仍受设备阴影上限约束。 */
	public var maxShadowSize:Int = 0;
	/** 局部光源数量上限，负数表示不额外限制；0 表示全部关闭。 */
	public var maxLocalLights:Int = -1;

	public function new(tier:QualityTier3D = HIGH) {
		this.tier = tier;
	}

	private function set_tier(value:QualityTier3D):QualityTier3D {
		if (tier == value) return value;
		tier = value;
		switch (value) {
			case LOW:
				allowShadows = false;
				allowBloom = false;
				maxShadowSize = 0;
				maxLocalLights = 0;
			case MEDIUM:
				allowShadows = true;
				allowBloom = false;
				maxShadowSize = 512;
				maxLocalLights = 1;
			case HIGH, AUTO:
				allowShadows = true;
				allowBloom = true;
				maxShadowSize = 0;
				maxLocalLights = -1;
		}
		return value;
	}

	/** 低档：关闭阴影、泛光与局部光源。 */
	public static inline function low():SceneQuality3D return new SceneQuality3D(LOW);
	/** 中档：保留阴影但上限 512，局部光至多一盏，关闭泛光。 */
	public static inline function medium():SceneQuality3D return new SceneQuality3D(MEDIUM);
	/** 高档：不额外限制，保留调用方请求的效果。 */
	public static inline function high():SceneQuality3D return new SceneQuality3D(HIGH);
	/** 自动档：按 DeviceCapabilities3D.recommended 保守选择，再叠加本对象的自定义限制。 */
	public static inline function auto():SceneQuality3D return new SceneQuality3D(AUTO);
}
