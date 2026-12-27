package hx.render3d;

#if hxmaker_3d_profile
/**
 * 当前三维帧的性能记录，复用同一对象。CPU 各阶段为提交侧的墙钟耗时。
 * GPU 结果异步返回，必须按 gpuFrame 关联，负值表示本次没有有效样本。
 */
class RenderProfile3D {
	public var frame:Int = 0;
	public var frameMs:Float = 0;
	public var updateMs:Float = 0;
	public var renderMs:Float = 0;
	public var queueMs:Float = 0;
	public var shadowMs:Float = 0;
	/** 副视图更新与主画面离屏准备，含目标重建。 */
	public var viewMs:Float = 0;
	/** 主后处理与视口合成，排除泛光。 */
	public var postMs:Float = 0;
	public var mainMs:Float = 0;
	public var effectsMs:Float = 0;
	public var stateMs:Float = 0;
	public var gpuFrame:Int = -1;
	public var gpuMs:Float = -1;
	public var gpuSupported:Bool = false;
	public var gpuEnabled:Bool = true;
	public var gpuDisjoint:Bool = false;
	public var width:Int = 0;
	public var height:Int = 0;
	public var shadowSize:Int = 0;
	/** 实际打包并生效的局部光源数量。 */
	public var localLights:Int = 0;
	public var vao:Bool = false;
	public var shadowTriangles:Int = 0;
	public var particles:Int = 0;
	public var instanceBytes:Float = 0;
	public var instanceUploadBytes:Float = 0;
	public var indexBytes:Float = 0;
	public var indexUploadBytes:Float = 0;
	public var residentVertices:Int = 0;
	public var vertexBytes:Float = 0;
	public var textureBytes:Float = 0;
	public var vertexUploadBytes:Float = 0;
	public var textureUploadBytes:Float = 0;
	public var programBinds:Int = 0;
	public var textureBinds:Int = 0;
	public var worldUpdates:Int = 0;
	public var visitedNodes:Int = 0;
	public var spatialTests:Int = 0;
	public var spatialSkipped:Int = 0;
	public var spatialBuilds:Int = 0;
	public var spatialRefits:Int = 0;
	public var poseUpdates:Int = 0;
	public var poseReuses:Int = 0;
	public var poseSkipped:Int = 0;
	public var createdResources:Int = 0;
	public var releasedResources:Int = 0;
	public var reuploads:Int = 0;
	public var reuploadTracking:Bool = false;
	public var beforeCollectionBytes:Float = 0;
	public var residencyMs:Float = 0;
	public var stateQueries:Int = 0;
	public var onFrame:RenderProfile3D->Void;
	private var _last:Float = -1;
	private var _start:Float;
	private var _pendingUpdate:Float = 0;
	private var _updates:Int = 0;
	private var _reuses:Int = 0;
	private var _skips:Int = 0;

	/** 在业务更新后按需汇总角色姿态，支持一次显示帧内多次逻辑更新。 */
	public inline function addPoses(updates:Int, reuses:Int, skipped:Int):Void {
		_updates += updates;
		_reuses += reuses;
		_skips += skipped;
	}

	@:noCompletion public inline function addUpdate(ms:Float):Void {
		_pendingUpdate += ms;
	}

	public function new() {}

	public static inline function now():Float {
		#if (js && html5)
		return js.Browser.window.performance.now();
		#else
		return haxe.Timer.stamp() * 1000;
		#end
	}

	@:noCompletion public function begin(id:Int, w:Int, h:Int):Void {
		_start = now();
		frameMs = _last < 0 ? 0 : _start - _last;
		_last = _start;
		frame = id;
		poseUpdates = _updates;
		poseReuses = _reuses;
		poseSkipped = _skips;
		_updates = _reuses = _skips = 0;
		updateMs = _pendingUpdate;
		_pendingUpdate = 0;
		width = w;
		height = h;
		queueMs = shadowMs = viewMs = postMs = mainMs = effectsMs = stateMs = 0;
		instanceUploadBytes = indexUploadBytes = vertexUploadBytes = textureUploadBytes = 0;
		createdResources = releasedResources = reuploads = stateQueries = 0;
		residencyMs = beforeCollectionBytes = 0;
		shadowTriangles = programBinds = textureBinds = 0;
		localLights = 0;
		gpuMs = gpuFrame = -1;
		gpuDisjoint = false;
	}

	@:noCompletion public function finish():Void {
		renderMs = now() - _start;
	}

	@:noCompletion public function reset():Void {
		spatialTests = spatialSkipped = spatialBuilds = spatialRefits = 0;
		poseUpdates = poseReuses = poseSkipped = _updates = _reuses = _skips = 0;
		_last = -1;
		gpuSupported = false;
		createdResources = releasedResources = reuploads = stateQueries = 0;
		residencyMs = beforeCollectionBytes = 0;
		reuploadTracking = false;
		gpuMs = gpuFrame = -1;
		viewMs = postMs = _pendingUpdate = updateMs = renderMs = frameMs = 0;
		instanceBytes = instanceUploadBytes = indexBytes = indexUploadBytes = vertexBytes = textureBytes = 0;
		residentVertices = 0;
		localLights = shadowSize = 0;
	}
}
#end
