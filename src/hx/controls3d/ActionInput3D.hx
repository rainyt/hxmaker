package hx.controls3d;

import hx.display.Stage;
import hx.events.Event;
import hx.events.KeyboardEvent;
import hx.geom.Vector3D;

/** 合并键盘、触控按钮、摇杆等输入来源，提供动作值及按下、抬起边沿。 */
class ActionInput3D {
	public var lookX(default, null):Float = 0;
	public var lookY(default, null):Float = 0;
	public var wheel(default, null):Float = 0;
	public var enabled(default, set):Bool = true;

	private var _actions:Map<String, InputAction3D> = [];
	private var _keyActions:Map<Int, Array<String>> = [];
	private var _stage:Stage;

	public function new() {}

	public function bindStage(stage:Stage):Void {
		if (_stage == stage) return;
		if (_stage != null) {
			_stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			_stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
			_stage.removeEventListener(Event.DEACTIVATE, onDeactivate);
		}
		clear();
		_stage = stage;
		if (stage != null) {
			stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);
			stage.addEventListener(Event.DEACTIVATE, onDeactivate);
		}
	}

	/** 同一动作可绑定多个键，同一键也可驱动多个动作。 */
	public function bindKey(action:String, keyCode:Int):Void {
		if (action == null || action == "") throw "动作名称不能为空";
		var actions:Array<String> = _keyActions.get(keyCode);
		if (actions == null) {
			actions = [];
			_keyActions.set(keyCode, actions);
		}
		if (!actions.contains(action)) actions.push(action);
	}

	/** source 在同一动作内标识独立输入来源；值范围为 [0,1]，零释放此来源。 */
	public function setAction(action:String, source:String, value:Float):Void {
		if (action == null || action == "" || source == null || source == "" || !(value >= 0 && value <= 1))
			throw "输入动作需要名称、来源和零至一之间的值";
		if (enabled) updateAction(action, source, value);
	}

	private function updateAction(action:String, source:String, value:Float):Void {
		var state:InputAction3D = _actions.get(action);
		if (state == null) {
			if (value == 0) return;
			state = {sources: [], value: 0, pressed: false, released: false};
			_actions.set(action, state);
		}
		var previous:Float = state.sources.exists(source) ? state.sources.get(source) : 0;
		if (previous == value) return;
		if (value == 0) state.sources.remove(source);
		else state.sources.set(source, value);
		var next:Float = Math.max(state.value, value);
		if (previous == state.value && value < previous) {
			next = 0;
			for (active in state.sources) if (active > next) next = active;
		}
		if (state.value == 0 && next > 0) state.pressed = true;
		if (state.value > 0 && next == 0) state.released = true;
		state.value = next;
	}

	public function value(action:String):Float {
		var state:InputAction3D = _actions.get(action);
		return state == null ? 0 : state.value;
	}

	public function pressed(action:String):Bool {
		var state:InputAction3D = _actions.get(action);
		return state != null && state.pressed;
	}

	public function released(action:String):Bool {
		var state:InputAction3D = _actions.get(action);
		return state != null && state.released;
	}

	public inline function axis(negative:String, positive:String):Float {
		return value(positive) - value(negative);
	}

	/** 将两个方向轴写入 X/Z，长度最多为一。Y 固定为零。 */
	public function movement(left:String, right:String, forward:String, back:String, out:Vector3D):Void {
		var x:Float = axis(left, right), z:Float = axis(forward, back);
		var lengthSquared:Float = x * x + z * z;
		var scale:Float = lengthSquared > 1 ? 1 / Math.sqrt(lengthSquared) : 1;
		out.setTo(x * scale, 0, z * scale);
	}

	/** 指针驱动每次传入增量，单位由调用方统一。 */
	public function addPointerDelta(dx:Float, dy:Float, wheelDelta:Float = 0):Void {
		if (!enabled) return;
		if (!(Math.isFinite(lookX + dx) && Math.isFinite(lookY + dy) && Math.isFinite(wheel + wheelDelta)))
			throw "指针增量必须有限";
		lookX += dx;
		lookY += dy;
		wheel += wheelDelta;
	}

	/** 一帧内所有消费者读取完成后清除边沿和指针增量。 */
	public function endFrame():Void {
		for (state in _actions) state.pressed = state.released = false;
		lookX = lookY = wheel = 0;
	}

	/** 窗口失焦或设备断开时可清空本输入集，保留配置好的按键绑定。 */
	public function clear():Void {
		_actions.clear();
		lookX = lookY = wheel = 0;
	}

	public function dispose():Void {
		bindStage(null);
		_keyActions.clear();
		enabled = false;
	}

	private function set_enabled(value:Bool):Bool {
		if (!value) clear();
		return enabled = value;
	}

	private function onKeyDown(event:KeyboardEvent):Void {
		if (!enabled || event.isDefaultPrevented || event.isComposing || event.ctrlKey || event.altKey || event.metaKey)
			return;
		applyKey(event.keyCode, 1);
	}

	private function onKeyUp(event:KeyboardEvent):Void {
		if (enabled) applyKey(event.keyCode, 0);
	}

	private function applyKey(code:Int, value:Float):Void {
		var actions:Array<String> = _keyActions.get(code);
		if (actions == null) return;
		var source:String = "keyboard:" + code;
		for (action in actions) updateAction(action, source, value);
	}

	private function onDeactivate(event:Event):Void clear();
}

private typedef InputAction3D = {
	var sources:Map<String, Float>;
	var value:Float;
	var pressed:Bool;
	var released:Bool;
}
