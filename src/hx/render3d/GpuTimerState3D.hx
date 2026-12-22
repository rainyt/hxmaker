package hx.render3d;

/** GPU 计时的实际状态，区分未编译、不可用、已关闭和可用。 */
enum abstract GpuTimerState3D(String) from String to String {
	/** 构建未启用 hxmaker_3d_profile，未进行计时扩展探测。 */
	var UNCOMPILED = "uncompiled";
	/** 构建启用了性能宏，但设备或适配层不支持计时扩展。 */
	var UNAVAILABLE = "unavailable";
	/** 计时扩展可用，但当前场景关闭了 GPU 计时开关。 */
	var DISABLED = "disabled";
	/** 计时扩展可用且当前开启。 */
	var AVAILABLE = "available";
}
