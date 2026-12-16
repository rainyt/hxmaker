package hx.timeline;

import hx.display.DisplayObject;
import hx.display.DisplayObjectContainer;
import motion.easing.IEasing;

private typedef BoundKey = {
	var frame:Int;
	var value:Float;
	var hold:Bool;
	var ease:IEasing;
}

/** 绑定时确定写入方法，播放时只查找关键帧区间。 */
private class BoundTrack {
	private var _keys:Array<BoundKey>;
	private var _index:Int = 0;
	private var _write:Float->Void;
	public var target(default, null):DisplayObject;
	public var affectsLayout(default, null):Bool;

	public function new(track:TimelineTrack, display:DisplayObject) {
		target = display;
		_keys = [for (key in track.keys) {
			frame: key.frame, value: key.value, hold: key.tween != "linear",
			ease: key.tween == "linear" ? TimelineEasing.resolve(key.ease) : null
		}];
		affectsLayout = false;
		switch track.property {
			case "x":
				_write = (v:Float) -> { display.x = v; };
			case "y":
				_write = (v:Float) -> { display.y = v; };
			case "alpha":
				_write = (v:Float) -> { display.alpha = v; };
			case "rotation":
				_write = (v:Float) -> { display.rotation = v; };
			case "scaleX":
				_write = (v:Float) -> { display.scaleX = v; };
			case "scaleY":
				_write = (v:Float) -> { display.scaleY = v; };
			case "width":
				affectsLayout = true;
				_write = (v:Float) -> { display.width = v; };
			case "height":
				affectsLayout = true;
				_write = (v:Float) -> { display.height = v; };
			case "left":
				affectsLayout = true;
				if (display.left == null) throw '目标 ${track.target} 缺少锚点 left';
				_write = (v:Float) -> { display.left = v; };
			case "right":
				affectsLayout = true;
				if (display.right == null) throw '目标 ${track.target} 缺少锚点 right';
				_write = (v:Float) -> { display.right = v; };
			case "top":
				affectsLayout = true;
				if (display.top == null) throw '目标 ${track.target} 缺少锚点 top';
				_write = (v:Float) -> { display.top = v; };
			case "bottom":
				affectsLayout = true;
				if (display.bottom == null) throw '目标 ${track.target} 缺少锚点 bottom';
				_write = (v:Float) -> { display.bottom = v; };
			case "centerX":
				affectsLayout = true;
				if (display.centerX == null) throw '目标 ${track.target} 缺少锚点 centerX';
				_write = (v:Float) -> { display.centerX = v; };
			case "centerY":
				affectsLayout = true;
				if (display.centerY == null) throw '目标 ${track.target} 缺少锚点 centerY';
				_write = (v:Float) -> { display.centerY = v; };
		}
	}

	public function apply(frame:Float):Void {
		var last:Int = _keys.length - 1;
		if (frame <= _keys[0].frame) _index = 0;
		else if (frame >= _keys[last].frame) _index = last;
		else if (frame < _keys[_index].frame || frame >= _keys[_index + 1].frame) {
			var lo:Int = 0;
			var hi:Int = last;
			while (hi - lo > 1) {
				var mid:Int = (lo + hi) >>> 1;
				if (_keys[mid].frame <= frame) lo = mid; else hi = mid;
			}
			_index = lo;
		}
		var key:BoundKey = _keys[_index];
		var value:Float = key.value;
		if (_index < last && frame > key.frame && !key.hold) {
			var next:BoundKey = _keys[_index + 1];
			var ratio:Float = (frame - key.frame) / (next.frame - key.frame);
			if (key.ease != null) ratio = key.ease.calculate(ratio);
			value += (next.value - value) * ratio;
		}
		_write(value);
	}
}

/** 单个播放头控制所有轨道。帧号从零开始，时间单位为秒。 */
@:allow(hx.timeline.TimelineManager)
class TimelineAnimate {
	public var id(default, null):String;
	public var fps(default, null):Int;
	public var endFrame(default, null):Int;
	public var playTimes(default, null):Int;
	public var auto(default, null):Bool;
	public var direction(default, null):String;
	public var yoyo(default, null):Bool;
	public var currentFrame(default, null):Float = 0;
	public var completedLoops(default, null):Int = 0;
	public var isPlaying(default, null):Bool = false;
	public var isPaused(default, null):Bool = false;
	public var isDisposed(default, null):Bool = false;
	public var onComplete:Void->Void;

	private var _tracks:Array<BoundTrack> = [];
	private var _owner:DisplayObjectContainer;
	private var _slot:Int = -1;
	private var _position:Float = 0;
	private var _length:Float;
	private var _layouts:Array<DisplayObjectContainer> = [];

	public static function fromXml(xml:Xml, owner:DisplayObjectContainer, ?ids:Map<String, Dynamic>):TimelineAnimate {
		return new TimelineAnimate(TimelineParser.read(xml), owner, ids);
	}

	public function new(data:TimelineData, owner:DisplayObjectContainer, ?ids:Map<String, Dynamic>) {
		TimelineParser.validate(data);
		if (owner == null || owner.isDisposed) throw "时间轴宿主无效";
		if (owner.getTimeline(data.id) != null) throw "宿主已存在同名时间轴";
		id = data.id;
		fps = data.fps ?? 30;
		endFrame = data.endFrame;
		playTimes = data.playTimes ?? 1;
		auto = data.auto == true;
		direction = data.direction ?? "forward";
		yoyo = data.yoyo == true;
		_length = endFrame * (yoyo ? 2.0 : 1.0);
		_owner = owner;
		currentFrame = direction == "reverse" ? endFrame : 0;
		for (track in data.tracks) {
			// 空轨道不绑定目标，播放头仍按时间轴长度推进。
			if (track.keys.length == 0) continue;
			var target:Dynamic = track.target == "this" ? owner : (ids == null ? null : ids.get(track.target));
			if (!(target is DisplayObject) || cast(target, DisplayObject).isDisposed)
				throw '找不到有效目标 ${track.target}.${track.property}';
			_tracks.push(new BoundTrack(track, cast target));
		}
		@:privateAccess owner.attachTimeline(this);
		if (auto) play();
	}

	public function play():Void {
		if (isDisposed || isPlaying) return;
		if (isPaused) resume(); else replay();
	}

	public function replay():Void {
		gotoAndPlay(direction == "reverse" ? endFrame : 0);
	}

	public function pause():Void {
		if (!isPlaying) return;
		stop();
		isPaused = true;
	}

	public function resume():Void {
		if (!isPaused || isDisposed) return;
		isPaused = false;
		isPlaying = true;
		TimelineManager.add(this);
	}

	public function stop():Void {
		if (isPlaying) TimelineManager.remove(this);
		isPlaying = false;
		isPaused = false;
	}

	private inline function clamp(frame:Float):Float {
		return Math.isFinite(frame) ? Math.max(0, Math.min(endFrame, frame)) : 0;
	}

	public function gotoAndStop(frame:Float):Void {
		if (isDisposed) return;
		stop();
		completedLoops = 0;
		currentFrame = clamp(frame);
		_position = direction == "reverse" ? endFrame - currentFrame : currentFrame;
		sample(currentFrame);
	}

	public function gotoAndPlay(frame:Float):Void {
		gotoAndStop(frame);
		if (isDisposed) return;
		isPlaying = true;
		TimelineManager.add(this);
	}

	/** 只应用姿态，预览不会改变播放进度或触发完成回调。 */
	public function sample(frame:Float):Void {
		if (_tracks.length == 0) return;
		frame = clamp(frame);
		for (track in _tracks) {
			if (track.target.isDisposed) {
				dispose();
				return;
			}
			track.apply(frame);
			if (track.affectsLayout) {
				var parent:DisplayObjectContainer = track.target.parent;
				if (parent != null && parent.layout != null && _layouts.indexOf(parent) < 0) _layouts.push(parent);
			}
		}
		for (parent in _layouts) parent.updateLayout();
		_layouts.resize(0);
	}

	private function advance(dt:Float):Void {
		_position += dt * fps;
		var nearest:Float = Math.fround(_position);
		if (Math.abs(_position - nearest) < 1e-9) _position = nearest;
		var loops:Float = _position >= _length ? Math.ffloor(_position / _length) : 0;
		if (playTimes > 0 && loops >= playTimes - completedLoops) {
			completedLoops = playTimes;
			// 往返停在出发点，单程停在播放方向的终点。
			var reverse:Bool = direction == "reverse";
			currentFrame = (yoyo ? reverse : !reverse) ? endFrame : 0;
			stop();
			sample(currentFrame);
			if (onComplete != null) onComplete();
			return;
		}
		if (loops > 0) {
			completedLoops += Std.int(loops);
			_position = Math.max(0, _position - loops * _length);
		}
		var frame:Float = _position > endFrame ? _length - _position : _position;
		currentFrame = direction == "reverse" ? endFrame - frame : frame;
		sample(currentFrame);
	}

	public function dispose():Void {
		if (isDisposed) return;
		stop();
		isDisposed = true;
		onComplete = null;
		_tracks.resize(0);
		_layouts.resize(0);
		@:privateAccess _owner.detachTimeline(this);
		_owner = null;
	}
}
