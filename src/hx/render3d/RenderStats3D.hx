package hx.render3d;

/** 最近一次主场景提交的统计，独立于二维批次统计。 */
class RenderStats3D {
	public var frames(default, null):Int = 0;
	public var drawCalls(default, null):Int = 0;
	public var triangles(default, null):Int = 0;
	public var vertexBuffers(default, null):Int = 0;
	public var depthBits(default, null):Int = 0;
	public var lastError(default, null):String;

	public function new() {}

	@:noCompletion public function record(calls:Int, faces:Int, buffers:Int, depth:Int):Void {
		frames++;
		drawCalls = calls;
		triangles = faces;
		vertexBuffers = buffers;
		depthBits = depth;
		lastError = null;
	}

	@:noCompletion public function reset(error:String = null):Void {
		drawCalls = triangles = vertexBuffers = depthBits = 0;
		lastError = error;
	}
}
