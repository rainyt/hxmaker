package hx.animation3d;

import haxe.ds.ReadOnlyArray;
import haxe.ds.ArraySort;

/** 只读关键帧数据，播放状态由每个模型实例独立持有。 */
class AnimationClip3D {
	/** 动画片段名称。 */
	public var name(default, null):String;

	/** 源轨道最早关键帧时间，单位为秒。 */
	public var start(default, null):Float;

	/** 源轨道最晚关键帧时间，单位为秒。 */
	public var end(default, null):Float;

	/** 片段时长，等于 end-start，单位为秒。 */
	public var duration(get, never):Float;

	/** 关键帧轨道数据，供实例共享；构建完成后应视为只读。 */
	public var tracks(default, null):Array<AnimationTrack3D>;

	/** 按时间递增；同一时间的标记按构建时传入的顺序排列。 */
	public var markers(default, null):ReadOnlyArray<AnimationMarker3D>;

	private function get_duration():Float {
		return end - start;
	}

	/** 由轨道集合计算片段时间范围；空轨道集合的起止时间均为零。 */
	public function new(name:String, tracks:Array<AnimationTrack3D>, ?markers:Array<AnimationMarker3D>) {
		this.name = name;
		this.tracks = tracks;
		start = Math.POSITIVE_INFINITY;
		end = Math.NEGATIVE_INFINITY;
		for (track in tracks) {
			start = Math.min(start, track.times[0]);
			end = Math.max(end, track.times[track.times.length - 1]);
		}
		if (tracks.length == 0)
			start = end = 0;
		this.markers = sortMarkers(markers, duration);
	}

	@:allow(hx.animation3d.AnimationPlayer3D)
	private static function sortMarkers(markers:Array<AnimationMarker3D>, duration:Float):ReadOnlyArray<AnimationMarker3D> {
		if (markers == null || markers.length == 0) return [];
		var sorted:Array<AnimationMarker3D> = markers.copy();
		for (marker in sorted)
			if (marker == null || !(marker.time <= duration))
				throw "动画时间点超出片段时长";
		ArraySort.sort(sorted, function(a:AnimationMarker3D, b:AnimationMarker3D):Int {
			return a.time < b.time ? -1 : a.time > b.time ? 1 : 0;
		});
		return sorted;
	}

	/** 输出复用目标数组，旋转插值归一化并选择四元数最短路径。 */
	public static function sample(track:AnimationTrack3D, time:Float, out:Array<Float>):Void {
		var times:Array<Float> = track.times, width:Int = track.path == "rotation" ? 4 : 3;
		var low:Int = 0, high:Int = times.length - 1;
		while (low < high) {
			var middle:Int = Std.int((low + high + 1) / 2);
			if (times[middle] <= time)
				low = middle;
			else
				high = middle - 1;
		}
		var next:Int = Std.int(Math.min(low + 1, times.length - 1));
		var t:Float = time <= times[0] || next == low || track.interpolation == "STEP" ? 0. : (time - times[low]) / (times[next] - times[low]);
		t = Math.max(0, Math.min(1, t));
		var a:Int = low * width, b:Int = next * width, values:Array<Float> = track.values;
		if (width == 4)
			blendRotation(values, a, values, b, t, out);
		else
			for (i in 0...width)
				out[i] = values[a + i] * (1 - t) + values[b + i] * t;
	}

	/** 关键帧和跨片段混合使用相同的四元数最短路径插值。 */
	public static function blendRotation(a:Array<Float>, offsetA:Int, b:Array<Float>, offsetB:Int, t:Float, out:Array<Float>):Void {
		var dot:Float = 0.;
		for (i in 0...4)
			dot += a[offsetA + i] * b[offsetB + i];
		var sign:Float = dot < 0 ? -1. : 1.;
		dot = Math.min(1, Math.abs(dot));
		var wa:Float = 1 - t, wb:Float = t;
		if (dot < 0.9995) {
			var angle:Float = Math.acos(dot), sine:Float = Math.sin(angle);
			wa = Math.sin((1 - t) * angle) / sine;
			wb = Math.sin(t * angle) / sine;
		}
		var length:Float = 0.;
		for (i in 0...4) {
			out[i] = a[offsetA + i] * wa + b[offsetB + i] * wb * sign;
			length += out[i] * out[i];
		}
		length = Math.sqrt(length);
		if (length > 1e-12)
			for (i in 0...4)
				out[i] /= length;
		else {
			out[0] = out[1] = out[2] = 0;
			out[3] = 1;
		}
	}
}

/** 单个节点的平移、旋转或缩放关键帧轨道。 */
typedef AnimationTrack3D = {
	/** 目标导入节点索引。 */
	var node:Int;

	/** 轨道目标：translation、rotation 或 scale。 */
	var path:String;

	/** 已支持的关键帧插值方式 LINEAR 或 STEP。 */
	var interpolation:String;

	/** 按时间递增的关键帧秒数数组，构建后视为只读。 */
	var times:Array<Float>;

	/** 逐帧连续分量：平移缩放每帧 3 项，四元数旋转每帧 4 项。 */
	var values:Array<Float>;
}
