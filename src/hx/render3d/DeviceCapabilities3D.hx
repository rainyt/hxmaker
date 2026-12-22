package hx.render3d;

/** 与 GL 无关的只读设备能力快照。由渲染后端在设备建立时探测一次，解绑或上下文丢失后失效。 */
class DeviceCapabilities3D {
	/** 实际可用的片段纹理槽数，例如阴影需要至少五个。 */
	public var textureSlots(default, null):Int;
	/** 顶点着色器 uniform 向量数，用于估算 GPU 蒙皮关节上限。 */
	public var vertexUniformVectors(default, null):Int;
	/** 单张二维纹理的最大边长。 */
	public var maxTextureSize(default, null):Int;
	/** 立方体贴图的最大边长。 */
	public var maxCubeMapSize(default, null):Int;
	/** 渲染缓冲的最大边长。 */
	public var maxRenderbufferSize(default, null):Int;
	/** 阴影目标可用边长上限，综合纹理与渲染缓冲上限并限制在 4096 以内。 */
	public var maxShadowSize(default, null):Int;
	public var maxVertexAttribs(default, null):Int;
	public var vao(default, null):Bool;
	public var instancing(default, null):Bool;
	public var uintIndices(default, null):Bool;
	public var multiTexture(default, null):Bool;
	/** 构建是否启用了 hxmaker_3d_profile。 */
	public var gpuTimerCompiled(default, null):Bool;
	/** 当前设备与适配层是否提供可用的 GPU 计时扩展。 */
	public var gpuTimerSupported(default, null):Bool;
	/** 只按能力保守估算的推荐档位，不自动应用。 */
	public var recommended(default, null):QualityTier3D;
	/** 探测阶段有方法缺失或异常时记录一次说明，便于区分能力与实际路径。 */
	public var warning(default, null):String;

	public function new(textureSlots:Int, vertexUniformVectors:Int, maxTextureSize:Int, maxCubeMapSize:Int,
			maxRenderbufferSize:Int, maxShadowSize:Int, maxVertexAttribs:Int, vao:Bool, instancing:Bool,
			uintIndices:Bool, multiTexture:Bool, gpuTimerCompiled:Bool, gpuTimerSupported:Bool, warning:String = null) {
		this.textureSlots = textureSlots;
		this.vertexUniformVectors = vertexUniformVectors;
		this.maxTextureSize = maxTextureSize;
		this.maxCubeMapSize = maxCubeMapSize;
		this.maxRenderbufferSize = maxRenderbufferSize;
		this.maxShadowSize = maxShadowSize;
		this.maxVertexAttribs = maxVertexAttribs;
		this.vao = vao;
		this.instancing = instancing;
		this.uintIndices = uintIndices;
		this.multiTexture = multiTexture;
		this.gpuTimerCompiled = gpuTimerCompiled;
		this.gpuTimerSupported = gpuTimerSupported;
		this.warning = warning;
		recommended = estimate();
	}

	/** 仅依据探测到的整数上限与功能标志估算，保留足够余量，不读取 UA。 */
	private function estimate():QualityTier3D {
		if (textureSlots >= 16 && vertexUniformVectors >= 256 && maxTextureSize >= 4096 && maxShadowSize >= 1024
			&& instancing && uintIndices && vao)
			return HIGH;
		if (textureSlots >= 8 && vertexUniformVectors >= 128 && maxTextureSize >= 2048 && maxShadowSize >= 512 && instancing)
			return MEDIUM;
		return LOW;
	}

	/** 结合当前开关计算 GPU 计时状态，不发起设备查询。 */
	public inline function gpuTimerState(enabled:Bool):GpuTimerState3D {
		return gpuTimerStateWith(enabled, gpuTimerSupported);
	}

	/** 运行期计时器失败时可传入实际支持状态，区分设备探测结果与实际路径。 */
	public inline function gpuTimerStateWith(enabled:Bool, supported:Bool):GpuTimerState3D {
		if (!gpuTimerCompiled) return UNCOMPILED;
		if (!supported) return UNAVAILABLE;
		return enabled ? AVAILABLE : DISABLED;
	}
}
