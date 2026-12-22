package hx.render3d;

/** 最近一次主场景提交的统计，独立于二维批次统计。 */
class RenderStats3D {
	#if hxmaker_3d_profile
	public var profile(default, null):RenderProfile3D = new RenderProfile3D();
	#end

	public var frames(default, null):Int = 0;
	/** 含主网格、阴影、天空和后处理，排除二维 UI。 */
	public var drawCalls(default, null):Int = 0;
	public var mainDrawCalls(default, null):Int = 0;
	public var shadowDrawCalls(default, null):Int = 0;
	public var skyDrawCalls(default, null):Int = 0;
	public var particleDrawCalls(default, null):Int = 0;
	public var bloomDrawCalls(default, null):Int = 0;
	public var shadowCached(default, null):Bool = false;
	public var targetBytes(default, null):Int = 0;
	public var effectWarning(default, null):String;

	/** 启用预算或性能统计后提供，按逻辑资源计数，几何顶点与索引视为同一项。 */
	public var usedResources(default, null):Int = 0;
	public var idleResources(default, null):Int = 0;
	public var activeBytes(default, null):Float = 0;
	public var idleBytes(default, null):Float = 0;
	public var overBudgetBytes(default, null):Float = 0;
	public var evictions(default, null):Int = 0;

	@:noCompletion public function recordResidency(used:Int, idle:Int, activeSize:Float, idleSize:Float, excess:Float, evicted:Int):Void {
		usedResources = used;
		idleResources = idle;
		activeBytes = activeSize;
		idleBytes = idleSize;
		overBudgetBytes = excess;
		evictions = evicted;
	}

	@:noCompletion public function recordEffects(shadows:Int, sky:Int, bloom:Int, cached:Bool, bytes:Int, warning:String, particles:Int = 0):Void {
		shadowDrawCalls = shadows;
		skyDrawCalls = sky;
		bloomDrawCalls = bloom;
		particleDrawCalls = particles;
		shadowCached = cached;
		targetBytes = bytes;
		effectWarning = warning;
		drawCalls = mainDrawCalls + shadows + sky + bloom + particles;
	}
	/** 完成可见性裁剪后的网格数，每网格单独绘制时的提交次数。 */
	public var visibleMeshes(default, null):Int = 0;
	public var savedDrawCalls(get, never):Int;
	public var multiTextureBatches(default, null):Int = 0;

	private inline function get_savedDrawCalls():Int {
		return visibleMeshes - mainDrawCalls;
	}
	public var lodMeshes(default, null):Int = 0;
	public var lodSavedTriangles(default, null):Int = 0;

	@:noCompletion public inline function recordLod(meshes:Int, triangles:Int):Void {
		lodMeshes = meshes;
		lodSavedTriangles = triangles;
	}

	public var triangles(default, null):Int = 0;
	public var culledMeshes(default, null):Int = 0;
	public var transparentMeshes(default, null):Int = 0;
	/** 主场景中实际通过索引提交的绘制次数，阴影单独计数。 */
	public var indexedDrawCalls(default, null):Int = 0;
	public var instancedDrawCalls(default, null):Int = 0;
	public var hardwareInstances(default, null):Int = 0;
	public var fallbackInstances(default, null):Int = 0;
	public var staticBatches(default, null):Int = 0;
	public var vertexBuffers(default, null):Int = 0;
	public var textures(default, null):Int = 0;
	public var gpuSkinnedMeshes(default, null):Int = 0;
	public var cpuSkinnedMeshes(default, null):Int = 0;
	public var depthBits(default, null):Int = 0;
	public var lastError(default, null):String;

	public function new() {}

	@:noCompletion public function record(calls:Int, faces:Int, buffers:Int, depth:Int, culled:Int = 0, transparent:Int = 0,
		textureCount:Int = 0, gpu:Int = 0, cpu:Int = 0, visible:Int = -1, multi:Int = 0, indexed:Int = 0, instanced:Int = 0, hardware:Int = 0, fallback:Int = 0, baked:Int = 0):Void {
		frames++;
		mainDrawCalls = calls;
		recordEffects(0, 0, 0, false, 0, null);
		visibleMeshes = visible < 0 ? calls : visible;
		multiTextureBatches = multi;
		indexedDrawCalls = indexed;
		instancedDrawCalls = instanced;
		hardwareInstances = hardware;
		fallbackInstances = fallback;
		staticBatches = baked;
		triangles = faces;
		culledMeshes = culled;
		transparentMeshes = transparent;
		textures = textureCount;
		gpuSkinnedMeshes = gpu;
		cpuSkinnedMeshes = cpu;
		vertexBuffers = buffers;
		depthBits = depth;
		lastError = null;
	}

	@:noCompletion public function reset(error:String = null):Void {
		#if hxmaker_3d_profile
		profile.reset();
		#end
		recordResidency(0, 0, 0, 0, 0, 0);
		recordLod(0, 0);
		mainDrawCalls = triangles = vertexBuffers = depthBits = 0;
		recordEffects(0, 0, 0, false, 0, null);
		instancedDrawCalls = hardwareInstances = fallbackInstances = staticBatches = 0;
		indexedDrawCalls = visibleMeshes = multiTextureBatches = 0;
		culledMeshes = transparentMeshes = 0;
		textures = gpuSkinnedMeshes = cpuSkinnedMeshes = 0;
		lastError = error;
	}
}
