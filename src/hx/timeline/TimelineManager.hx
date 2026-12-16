package hx.timeline;

/** 由引擎的秒级时钟驱动。回调中新加入的动画从下一次更新开始计时。 */
@:allow(hx.timeline.TimelineAnimate)
class TimelineManager {
	private static var _active:Array<TimelineAnimate> = [];
	private static var _updating:Bool = false;
	private static var _dirty:Bool = false;

	private static function add(animation:TimelineAnimate):Void {
		animation._slot = _active.length;
		_active.push(animation);
	}

	private static function remove(animation:TimelineAnimate):Void {
		var index:Int = animation._slot;
		animation._slot = -1;
		if (_updating) {
			_active[index] = null;
			_dirty = true;
		} else {
			_active.splice(index, 1);
			for (i in index..._active.length) _active[i]._slot = i;
		}
	}

	private static function finish():Void {
		_updating = false;
		if (!_dirty) return;
		var count:Int = 0;
		for (item in _active) {
			if (item == null) continue;
			item._slot = count;
			_active[count++] = item;
		}
		_active.resize(count);
		_dirty = false;
	}

	public static function update(dt:Float):Void {
		if (_active.length == 0 || _updating || dt <= 0 || !Math.isFinite(dt)) return;
		_updating = true;
		try {
			for (i in 0..._active.length) {
				var item:TimelineAnimate = _active[i];
				if (item != null) item.advance(dt);
			}
		} catch (error:Dynamic) {
			finish();
			throw error;
		}
		finish();
	}
}
