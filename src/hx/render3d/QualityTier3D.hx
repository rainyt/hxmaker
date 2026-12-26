package hx.render3d;

/** 画质档位。AUTO 由设备能力快照保守选择，不会读取浏览器或平台标识。 */
enum abstract QualityTier3D(String) from String to String {
	var AUTO = "auto";
	var LOW = "low";
	var MEDIUM = "medium";
	var HIGH = "high";

	/** 将外部字符串解析为档位，无效值返回 null。 */
	public static inline function parse(value:String):Null<QualityTier3D> {
		return switch (value) {
			case "auto": AUTO;
			case "low": LOW;
			case "medium": MEDIUM;
			case "high": HIGH;
			default: null;
		};
	}
}
