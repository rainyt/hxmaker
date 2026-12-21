package hx.render3d;

/**
 * 三维设备资源的可选软预算。按成功绘制帧计算保留期，超出预算时先淘汰最久未使用的资源。
 * 当前帧使用的缓冲、纹理和效果目标始终保留。修改参数后手动重绘的场景需要请求重绘。
 */
class GpuCachePolicy3D {
	public var budgetBytes(default, set):Float;
	public var idleFrames(default, set):Int;

	public function new(budgetBytes:Float, idleFrames:Int = 120) {
		this.budgetBytes = budgetBytes;
		this.idleFrames = idleFrames;
	}

	private function set_budgetBytes(value:Float):Float {
		if (!Math.isFinite(value) || value < 0) throw "三维显存预算必须是非负有限字节数";
		return budgetBytes = value;
	}

	private function set_idleFrames(value:Int):Int {
		if (value < 0) throw "闲置保留帧数不能为负数";
		return idleFrames = value;
	}
}
