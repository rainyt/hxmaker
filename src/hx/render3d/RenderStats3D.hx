package hx.render3d;

/** 最近一次主场景提交的统计，独立于二维批次统计。 */
class RenderStats3D {
	public var frames(default, null):Int = 0;
	public var drawCalls(default, null):Int = 0;
	/** 完成可见性裁剪后的网格数，每网格单独绘制时的提交次数。 */
	public var visibleMeshes(default, null):Int = 0;
	public var savedDrawCalls(get, never):Int;
	public var multiTextureBatches(default, null):Int = 0;

	private inline function get_savedDrawCalls():Int {
		return visibleMeshes - drawCalls;
	}
	public var triangles(default, null):Int = 0;
	public var culledMeshes(default, null):Int = 0;
	public var transparentMeshes(default, null):Int = 0;
	public var vertexBuffers(default, null):Int = 0;
	public var textures(default, null):Int = 0;
	public var gpuSkinnedMeshes(default, null):Int = 0;
	public var cpuSkinnedMeshes(default, null):Int = 0;
	public var depthBits(default, null):Int = 0;
	public var lastError(default, null):String;

	public function new() {}

	@:noCompletion public function record(calls:Int, faces:Int, buffers:Int, depth:Int, culled:Int = 0, transparent:Int = 0,
		textureCount:Int = 0, gpu:Int = 0, cpu:Int = 0, visible:Int = -1, multi:Int = 0):Void {
		frames++;
		drawCalls = calls;
		visibleMeshes = visible < 0 ? calls : visible;
		multiTextureBatches = multi;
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
		drawCalls = triangles = vertexBuffers = depthBits = 0;
		visibleMeshes = multiTextureBatches = 0;
		culledMeshes = transparentMeshes = 0;
		textures = gpuSkinnedMeshes = cpuSkinnedMeshes = 0;
		lastError = error;
	}
}
