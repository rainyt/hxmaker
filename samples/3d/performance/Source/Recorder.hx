package;

import hx.render3d.RenderProfile3D;
import hx.render3d.RenderStats3D;

/** 单组采样。主帧数据同步统计，稀疏 GPU 样本按原始帧号归入同一时间窗口。 */
class Recorder {
	public var seconds(default, null):Float = 0;
	public var frames(default, null):Int = 0;
	public var warning(default, null):String;
	public var emptyFrames(default, null):Int = 0;
	private var _first:Int = -1;
	private var _last:Int = -1;
	private var _interval:Series = new Series();
	private var _cpu:Series = new Series();
	private var _update:Series = new Series();
	private var _gpu:Series = new Series();
	private var _disjoint:Int = 0;
	private var _slow16:Int = 0;
	private var _slow33:Int = 0;
	private var _peak:Float = 0;
	private var _emptyBytes:Float = 0;
	private var _lastCycle:Int = -1;
	public var sawCpu(default, null):Bool = false;
	public var sawGpu(default, null):Bool = false;
	public var sawHardware(default, null):Bool = false;
	public var sawFallback(default, null):Bool = false;
	public var sawIndex(default, null):Bool = false;
	public var sawMulti(default, null):Bool = false;
	private var _cycles:Array<Dynamic> = [];
	private var _timeline:Array<Dynamic> = [];
	private var _next:Float = 1;
	private var _bucketFrames:Int = 0;
	private var _bucketStart:Float = 0;
	private var _bucketCpu:Float = 0;
	private var _bucketPeak:Float = 0;
	private var _totals:Array<Float> = [];
	private var _started:String = Date.now().toString();
	private static var _keys:Array<String> = [
		"animationMs","queueMs","shadowMs","mainMs","effectsMs","stateMs",
		"drawCalls","mainDrawCalls","shadowDrawCalls","particleDrawCalls","skyDrawCalls","bloomDrawCalls",
		"visibleMeshes","culledMeshes","triangles","shadowTriangles","particles","visitedNodes","worldUpdates",
		"vertexBytes","textureBytes","targetBytes","vertexUploadBytes","textureUploadBytes","programBinds","textureBinds",
		"gpuSkinnedMeshes","cpuSkinnedMeshes","multiTextureBatches","shadowCached","vertexBuffers","textures","uiDrawCalls",
		"residentVertices","indexBytes","indexUploadBytes","instanceBytes","instanceUploadBytes","indexedDrawCalls","instancedDrawCalls",
		"hardwareInstances","fallbackInstances","staticBatches"
	];

	public function new() {
		for (_ in _keys) _totals.push(0);
	}

	public function gpu(p:RenderProfile3D):Void {
		if (p.gpuDisjoint) _disjoint++;
		if (_first >= 0 && p.gpuFrame >= _first && p.gpuFrame <= _last && p.gpuMs >= 0) _gpu.push(p.gpuMs);
	}

	public function sample(world:BenchmarkWorld, p:RenderProfile3D, ui:Int, animation:Float):Void {
		var s:RenderStats3D = world.scene.stats;
		if (_first < 0) _first = p.frame;
		_last = p.frame;
		gpu(p);
		if (s.cpuSkinnedMeshes > 0) sawCpu = true;
		if (s.gpuSkinnedMeshes > 0) sawGpu = true;
		if (s.hardwareInstances > 0) sawHardware = true;
		if (s.fallbackInstances > 0) sawFallback = true;
		if (s.indexedDrawCalls > 0) sawIndex = true;
		if (s.multiTextureBatches > 0) sawMulti = true;
		if (s.effectWarning != null) warning = s.effectWarning;
		frames++;
		seconds += p.frameMs / 1000;
		_interval.push(p.frameMs);
		_cpu.push(p.renderMs);
		_update.push(p.updateMs);
		if (p.frameMs > 16.667) _slow16++;
		if (p.frameMs > 33.333) _slow33++;
		var bytes:Float = memory(p, s);
		if (world.emptyPhase) {
			emptyFrames++;
			_emptyBytes = bytes;
			if (_lastCycle != world.cycles) {
				_lastCycle = world.cycles;
				_cycles.push({cycle:_lastCycle + 1, bytes:bytes, textures:s.textures, vertexBuffers:s.vertexBuffers, visible:s.visibleMeshes});
			}
		}
		_peak = Math.max(_peak, bytes);
		// 固定顺序写入，避免逐帧反射、序列化和临时对象。
		var i:Int = 0;
		_totals[i++] += animation;
		_totals[i++] += p.queueMs;
		_totals[i++] += p.shadowMs;
		_totals[i++] += p.mainMs;
		_totals[i++] += p.effectsMs;
		_totals[i++] += p.stateMs;
		_totals[i++] += s.drawCalls;
		_totals[i++] += s.mainDrawCalls;
		_totals[i++] += s.shadowDrawCalls;
		_totals[i++] += s.particleDrawCalls;
		_totals[i++] += s.skyDrawCalls;
		_totals[i++] += s.bloomDrawCalls;
		_totals[i++] += s.visibleMeshes;
		_totals[i++] += s.culledMeshes;
		_totals[i++] += s.triangles;
		_totals[i++] += p.shadowTriangles;
		_totals[i++] += p.particles;
		_totals[i++] += p.visitedNodes;
		_totals[i++] += p.worldUpdates;
		_totals[i++] += p.vertexBytes;
		_totals[i++] += p.textureBytes;
		_totals[i++] += s.targetBytes;
		_totals[i++] += p.vertexUploadBytes;
		_totals[i++] += p.textureUploadBytes;
		_totals[i++] += p.programBinds;
		_totals[i++] += p.textureBinds;
		_totals[i++] += s.gpuSkinnedMeshes;
		_totals[i++] += s.cpuSkinnedMeshes;
		_totals[i++] += s.multiTextureBatches;
		_totals[i++] += s.shadowCached ? 1 : 0;
		_totals[i++] += s.vertexBuffers;
		_totals[i++] += s.textures;
		_totals[i++] += ui;
		_totals[i++] += p.residentVertices;
		_totals[i++] += p.indexBytes;
		_totals[i++] += p.indexUploadBytes;
		_totals[i++] += p.instanceBytes;
		_totals[i++] += p.instanceUploadBytes;
		_totals[i++] += s.indexedDrawCalls;
		_totals[i++] += s.instancedDrawCalls;
		_totals[i++] += s.hardwareInstances;
		_totals[i++] += s.fallbackInstances;
		_totals[i++] += s.staticBatches;
		_bucketFrames++;
		_bucketCpu += p.renderMs;
		_bucketPeak = Math.max(_bucketPeak, p.frameMs);
		if (seconds >= _next) flushBucket();
	}

	private function flushBucket():Void {
		if (_bucketFrames == 0) return;
		_timeline.push({seconds:seconds, frames:_bucketFrames, fps:_bucketFrames / (seconds - _bucketStart),
			renderMs:_bucketCpu / _bucketFrames, maxFrameMs:_bucketPeak, peakBytes:_peak, lastEmptyBytes:_emptyBytes});
		_bucketFrames = 0;
		_bucketCpu = _bucketPeak = 0;
		_bucketStart = seconds;
		_next = Math.floor(seconds) + 1;
	}

	public static inline function memory(p:RenderProfile3D, stats:RenderStats3D):Float {
		return p.vertexBytes + p.indexBytes + p.instanceBytes + p.textureBytes + stats.targetBytes;
	}

	public function finish(world:BenchmarkWorld, runtime:Dynamic, signature:String):Dynamic {
		flushBucket();
		var mean:Dynamic = {};
		for (i in 0..._keys.length) Reflect.setField(mean, _keys[i], _totals[i] / frames);
		return {
			started:_started, config:world.config, signature:signature, runtime:runtime, warning:warning,
			frames:frames, seconds:seconds, fps:frames / seconds, frameMs:_interval.summary(),
			updateMs:_update.summary(), renderMs:_cpu.summary(), gpuMs:_gpu.summary(), gpuDisjoint:_disjoint,
			over16ms:_slow16, over33ms:_slow33, peakBytes:_peak, means:mean,
			cycles:world.cycles, emptyFrames:emptyFrames, lastEmptyBytes:emptyFrames > 0 ? _emptyBytes : null,
			released:_cycles, timeline:_timeline
		};
	}
}

private class Series {
	private var _values:Array<Float> = [];
	private var _total:Float = 0;

	public function new() {}

	public inline function push(value:Float):Void {
		_values.push(value);
		_total += value;
	}

	public function summary():Dynamic {
		var n:Int = _values.length;
		if (n == 0) return null;
		_values.sort(function(a:Float, b:Float):Int return a < b ? -1 : a > b ? 1 : 0);
		return {samples:n, mean:_total / n, median:_values[Math.ceil(n * 0.5) - 1],
			p95:_values[Math.ceil(n * 0.95) - 1], p99:_values[Math.ceil(n * 0.99) - 1], max:_values[n - 1]};
	}
}
