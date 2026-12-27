package hx.animation3d;

import haxe.ds.ReadOnlyArray;
import hx.display.EventDispatcher;
import hx.events.AnimationEvent3D;

/** 由业务 UPDATE 驱动，绘制回调不修改播放时间。 */
class AnimationPlayer3D extends EventDispatcher {
	/** 是否推进播放；暂停时为 false，仍保留当前姿态与时间。 */
	public var playing(default, null):Bool = false;

	/** 当前目标片段名称；停止或未选择片段时为 null。 */
	public var currentName(get, never):String;

	/** 相对当前目标片段起点的播放时间，单位为秒。 */
	public var time(default, null):Float = 0;

	/** 当前目标片段时长，单位为秒；没有片段时为零。 */
	public var duration(get, never):Float;

	/** 按导入顺序返回可播放片段的名称列表副本。 */
	public var names(get, never):Array<String>;

	/** 非负有限播放倍率，默认 1；零冻结时间与过渡，不支持倒放。 */
	public var speed(get, set):Float;

	/** 是否正在执行姿态过渡。 */
	public var transitioning(default, null):Bool = false;

	/** 过渡完成比例，范围 0 至 1；没有过渡时为 1。 */
	public var transitionProgress(get, never):Float;

	/** 仅限制常规播放时的姿态采样，零为每帧。时间、事件及动作过渡保持逐帧推进。 */
	public var poseRate(default, set):Float = 0;
	public var skippedPose(default, null):Bool = false;
	private var _poseInterval:Float = 0;
	private var _poseElapsed:Float = 0;

	private function set_poseRate(value:Float):Float {
		if (!(value >= 0 && Math.isFinite(value))) throw "动画姿态频率无效";
		if (poseRate != value) {
			_poseInterval = value > 0 ? 1 / value : 0;
			_poseElapsed = _poseInterval;
		}
		return poseRate = value;
	}

	private var _playbackSpeed:Float = 1;
	private var _clips:Array<AnimationClip3D>;
	private var _clip:AnimationClip3D;
	private var _markers:ReadOnlyArray<AnimationMarker3D> = [];
	private var _markerOverrides:Map<String, ReadOnlyArray<AnimationMarker3D>>;
	private var _loop:Bool = true;
	private var _finished:Bool = false;
	private var _completionSent:Bool = false;
	private var _sourceClip:AnimationClip3D;
	private var _sourceTime:Float = 0;
	private var _sourceLoop:Bool = true;
	private var _fadeTime:Float = 0;
	private var _fadeDuration:Float = 0;
	private var _apply:AnimationClip3D->Float->Void;
	private var _blending:AnimationBlend3D;
	private var _disposed:Bool = false;
	private var _executing:Bool = false;
	private var _deferred:Array<Void->Void> = [];
	private var _events:Array<AnimationEvent3D> = [];

	private function get_currentName():String {
		return _clip == null ? null : _clip.name;
	}

	private function get_duration():Float {
		return _clip == null ? 0 : _clip.duration;
	}

	private function get_names():Array<String> {
		return [for (value in _clips) value.name];
	}

	private function get_speed():Float {
		return _playbackSpeed;
	}

	private function set_speed(value:Float):Float {
		ensureAlive();
		if (!Math.isFinite(value) || value < 0)
			throw "动画速度必须是非负有限数值";
		execute(() -> {
			if (value == 0) syncPose();
			_playbackSpeed = value;
		});
		return value;
	}

	private function get_transitionProgress():Float {
		return transitioning ? _fadeTime / _fadeDuration : 1;
	}

	/** 保留原有单片段回调；独立使用播放器时，可选提供姿态混合适配。 */
	public function new(clips:Array<AnimationClip3D>, apply:AnimationClip3D->Float->Void, blending:AnimationBlend3D = null) {
		if (clips == null || apply == null)
			throw "动画片段与姿态回调不能为空";
		if (blending != null && (blending.capture == null || blending.apply == null))
			throw "姿态混合适配必须同时提供 capture 与 apply";
		this._clips = clips.copy();
		this._apply = apply;
		this._blending = blending;
	}

	/** 给导入片段配置实例级时间点。传 null 恢复片段默认值，修改时不补发已越过的时间点。 */
	public function setMarkers(name:String, markers:Array<AnimationMarker3D>):Void {
		var clip:AnimationClip3D = findClip(name);
		var sorted:ReadOnlyArray<AnimationMarker3D> = markers == null ? null : AnimationClip3D.sortMarkers(markers, clip.duration);
		execute(() -> {
			if (sorted == null) {
				if (_markerOverrides != null) _markerOverrides.remove(name);
			} else {
				if (_markerOverrides == null) _markerOverrides = [];
				_markerOverrides.set(name, sorted);
			}
			if (_clip == clip) _markers = sorted == null ? clip.markers : sorted;
		});
	}

	private function chooseClip(clip:AnimationClip3D):Void {
		_clip = clip;
		var stored:ReadOnlyArray<AnimationMarker3D> = _markerOverrides == null ? null : _markerOverrides.get(clip.name);
		_markers = stored == null ? clip.markers : stored;
	}

	/** 从片段起点重新播放；默认循环，片段不存在时先报错再保持原状态。 */
	public function play(name:String, loop:Bool = true):Void {
		var found:AnimationClip3D = findClip(name);
		execute(() -> start(found, loop));
	}

	/** 同一目标不重播；中断过渡时从当前混合姿态继续。 */
	public function crossFade(name:String, seconds:Float = 0.2, loop:Bool = true):Void {
		var found:AnimationClip3D = findClip(name);
		if (!Math.isFinite(seconds) || seconds < 0)
			throw "动画过渡时间必须是非负有限数值";
		if (seconds > 0 && _blending == null)
			throw "动画播放器未提供姿态混合适配";
		execute(() -> {
			if (seconds == 0) {
				start(found, loop);
				return;
			}
			if (_clip == found)
				return;
			// null 源片段表示使用适配器保存的姿态快照，不能继续叠加旧过渡。
			if (transitioning || _clip == null) {
				_blending.capture();
				_sourceClip = null;
			} else
				_sourceClip = _clip;
			_sourceTime = _sourceClip == null ? 0 : time;
			_sourceLoop = this._loop;
			chooseClip(found);
			this._loop = loop;
			time = 0;
			_finished = false;
			_completionSent = false;
			playing = true;
			_fadeTime = 0;
			_fadeDuration = seconds;
			transitioning = true;
			applyCurrent();
			emit(AnimationEvent3D.START);
			emitInitialMarkers();
		});
	}

	/** 冻结播放和过渡，保留当前姿态。 */
	public function pause():Void {
		execute(() -> {
			syncPose();
			playing = false;
		});
	}

	/** 继续当前片段；没有目标片段时无操作。 */
	public function resume():Void {
		execute(() -> {
			if (_clip != null)
				playing = true;
		});
	}

	/** 时间以片段起点为零；取消过渡，但不改变暂停状态。 */
	public function seek(seconds:Float):Void {
		ensureAlive();
		if (!Math.isFinite(seconds))
			throw "动画时间必须是有限数值";
		execute(() -> {
			if (_clip == null)
				return;
			cancelFade();
			time = Math.max(0, Math.min(duration, seconds));
			_finished = false;
			_completionSent = false;
			_apply(_clip, _clip.start + time);
		});
	}

	/** 取消过渡、清空目标并恢复初始姿态。 */
	public function stop():Void {
		execute(() -> {
			cancelFade();
			playing = false;
			_clip = null;
			time = 0;
			_finished = false;
			_apply(null, 0);
		});
	}

	/** 按非负秒数推进一次时间和姿态，姿态应用后派发合并的播放事件。 */
	public function update(dt:Float):Void {
		ensureAlive();
		if (!Math.isFinite(dt) || dt < 0)
			throw "动画时间步长必须是非负有限数值";
		// 常见的无事件、无延迟命令路径不创建命令闭包和队列快照。
		if (_deferred.length == 0 && !_executing) {
			_executing = true;
			try {
				advance(dt);
				flushEvents();
			} catch (error:Dynamic) {
				abortCommands();
				throw error;
			}
			_executing = false;
			flushDeferred();
		} else
			execute(() -> advance(dt));
	}

	private function start(found:AnimationClip3D, loop:Bool):Void {
		cancelFade();
		chooseClip(found);
		this._loop = loop;
		time = 0;
		_finished = false;
		_completionSent = false;
		playing = true;
		_apply(_clip, _clip.start);
		emit(AnimationEvent3D.START);
		emitInitialMarkers();
	}

	private function advance(dt:Float):Void {
		if (!playing || _clip == null || dt == 0 || _playbackSpeed == 0)
			return;
		var step:Float = dt * _playbackSpeed;
		if (!Math.isFinite(step) || !Math.isFinite(time + step) || !Math.isFinite(_sourceTime + step))
			throw "动画时间计算超出有限范围";
		if (_loop && duration > 0 && !Math.isFinite((time + step) / duration))
			throw "动画循环次数超出有限范围";
		var completed:Bool = false, loops:Float = 0.;
		var previous:Float = time;
		var markers:Bool = !_finished && _markers.length > 0 && hasEventListener(AnimationEvent3D.MARKER);
		if (markers && _loop && duration > 0 && (time + step) / duration >= 9007199254740992.)
			throw "动画时间点循环次数超出精确表示范围";
		if (!_finished) {
			if (duration <= 0) {
				time = 0;
				_finished = true;
				completed = true;
			} else if (_loop) {
				var total:Float = time + step;
				loops = Math.ffloor(total / duration);
				time = loops > 0 && total == loops * duration ? 0 : total % duration;
			} else {
				time = Math.min(duration, time + step);
				if (time >= duration) {
					_finished = true;
					completed = true;
				}
			}
		}
		var faded:Bool = false;
		if (transitioning) {
			if (_sourceClip != null && _sourceClip.duration > 0) {
				var total:Float = _sourceTime + step;
				_sourceTime = _sourceLoop ? total % _sourceClip.duration : Math.min(_sourceClip.duration, total);
			}
			_fadeTime = Math.min(_fadeDuration, _fadeTime + step);
			faded = _fadeTime >= _fadeDuration;
		}
		if (markers) emitCrossedMarkers(previous, loops);
		if (_poseInterval > 0) {
			_poseElapsed += dt;
			if (!transitioning && !completed && loops == 0 && _poseElapsed + 1e-9 < _poseInterval) {
				skippedPose = true;
				return;
			}
			// 保留不足一个周期的余量，避免帧间隔波动导致持续降到更低频率。
			_poseElapsed = _poseElapsed >= _poseInterval ? _poseElapsed % _poseInterval : 0;
		}
		applyCurrent();
		if (faded)
			cancelFade();
		if (_finished && !transitioning)
			playing = false;
		if (loops > 0)
			emit(AnimationEvent3D.LOOP, loops);
		if (completed && !_completionSent) {
			_completionSent = true;
			emit(AnimationEvent3D.COMPLETE);
		}
		if (faded)
			emit(AnimationEvent3D.FADE_COMPLETE);
	}

	private function emitInitialMarkers():Void {
		if (_markers.length > 0 && hasEventListener(AnimationEvent3D.MARKER))
			emitMarkerRange(-1, 0);
	}

	private function emitCrossedMarkers(previous:Float, loops:Float):Void {
		if (loops == 0) {
			if (time > previous) emitMarkerRange(previous, time);
			return;
		}
		var end:Float = duration;
		emitMarkerRange(previous, end);
		while (loops > 1) {
			emitMarkerRange(-1, end);
			loops--;
		}
		emitMarkerRange(-1, time);
	}

	/** 左开右闭。循环在同一边界先派发上一轮末尾，再派发下一轮起点。 */
	private function emitMarkerRange(previous:Float, end:Float):Void {
		var low:Int = 0, high:Int = _markers.length;
		while (low < high) {
			var middle:Int = (low + high) >>> 1;
			if (_markers[middle].time <= previous) low = middle + 1;
			else high = middle;
		}
		while (low < _markers.length) {
			var marker:AnimationMarker3D = _markers[low++];
			if (marker.time > end) break;
			_events.push(new AnimationEvent3D(AnimationEvent3D.MARKER, _clip.name, marker.time, 0, marker));
		}
	}

	private function syncPose():Void {
		if (skippedPose && _clip != null) {
			applyCurrent();
			_poseElapsed = 0;
		}
	}

	private function applyCurrent():Void {
		skippedPose = false;
		if (transitioning && _fadeTime < _fadeDuration) {
			_blending.apply(_sourceClip, _sourceClip == null ? 0 : _sourceClip.start + _sourceTime, _clip, _clip.start + time, transitionProgress);
		} else
			_apply(_clip, _clip == null ? 0 : _clip.start + time);
	}

	private function cancelFade():Void {
		skippedPose = false;
		_poseElapsed = 0;
		transitioning = false;
		_sourceClip = null;
		_sourceTime = 0;
		_fadeTime = _fadeDuration = 0;
	}

	private function findClip(name:String):AnimationClip3D {
		ensureAlive();
		for (value in _clips)
			if (value.name == name)
				return value;
		throw "找不到三维动画：" + name;
	}

	private function emit(type:String, loopCount:Float = 0):Void {
		if (hasEventListener(type))
			_events.push(new AnimationEvent3D(type, currentName, time, loopCount));
	}

	private function flushEvents():Void {
		if (_events.length == 0)
			return;
		var batch:Array<AnimationEvent3D> = _events;
		_events = [];
		for (event in batch) {
			if (_disposed)
				break;
			event.target = this;
			dispatchEvent(event);
		}
	}

	/** 回调中的命令延迟到本批事件结束；再次产生的命令留到下一次播放器操作。 */
	private function execute(command:Void->Void):Void {
		ensureAlive();
		if (_executing) {
			_deferred.push(command);
			return;
		}
		_deferred.push(command);
		runCommands();
		flushDeferred();
	}

	private function flushDeferred():Void {
		if (!_disposed && _deferred.length > 0)
			runCommands();
	}

	private function runCommands():Void {
		var batch:Array<Void->Void> = _deferred;
		_deferred = [];
		_executing = true;
		try {
			for (command in batch) {
				if (_disposed)
					break;
				command();
				flushEvents();
			}
		} catch (error:Dynamic) {
			abortCommands();
			throw error;
		}
		_executing = false;
	}

	private function abortCommands():Void {
		_executing = false;
		_events = [];
		_deferred = [];
	}

	private function ensureAlive():Void {
		if (_disposed)
			throw "三维动画播放器已经销毁";
	}

	/** 幂等清空回调、片段引用、事件和延迟命令，不销毁模型资源。 */
	public function dispose():Void {
		if (_disposed)
			return;
		_disposed = true;
		playing = false;
		cancelFade();
		_clips = [];
		_clip = null;
		_markerOverrides = null;
		_markers = [];
		_apply = null;
		_blending = null;
		_events = [];
		_deferred = [];
		removeEventListeners();
	}
}

/** 可选的宿主姿态适配；源片段为 null 时使用 capture 保存的姿态。 */
typedef AnimationBlend3D = {
	/** 保存宿主当前混合姿态，用于中断过渡时继续混合。 */
	var capture:Void->Void;

	/** 按源片段时间、目标片段时间和权重应用姿态；源片段为 null 时使用捕获快照。 */
	var apply:AnimationClip3D->Float->AnimationClip3D->Float->Float->Void;
}
