package hx.light;

/** 动态云层的请求档位，实际生效仍受 5.6 画质档限制。 */
enum abstract CloudQuality3D(String) from String to String {
	var OFF = "off";
	var LOW = "low";
	var HIGH = "high";

	public static inline function parse(value:String):Null<CloudQuality3D> {
		return switch (value) {
			case "off": OFF;
			case "low": LOW;
			case "high": HIGH;
			default: null;
		};
	}
}
