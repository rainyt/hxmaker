package;

import hx.display.Stage;
import hx.display3d.Camera3D;
import hx.display3d.Scene3D;
import hx.events.Event;
import hx.events.KeyboardEvent;
import hx.events.MouseEvent;
import hx.events.TouchEvent;
import hx.geom.Vector3D;
#if (js && html5)
import js.Browser;
import js.html.CanvasElement;
import js.html.WheelEvent;
#end

/** 示例共用的调试镜头。只响应输入，不在引擎中注册全局控制器或逐帧更新。 */
class OrbitPreview {
	public var enabled(default, set):Bool = true;
	public var allow:Float->Float->Bool;
	public var onClick:Float->Float->Void;
	private var _stage:Stage;
	private var _scene:Scene3D;
	private var _camera:Camera3D;
	private var _target:Vector3D = new Vector3D();
	private var _distance:Float;
	private var _initialElevation:Float;
	private var _minElevation:Float;
	private var _yaw:Float;
	private var _elevation:Float;
	private var _zoom:Float;
	private var _field:Float;
	private var _height:Float;
	private var _pressed:Bool = false;
	private var _dragging:Bool = false;
	private var _startX:Float;
	private var _startY:Float;
	private var _startYaw:Float;
	private var _startElevation:Float;
	private var _offsetX:Float = 0;
	private var _touchPointId:Int = -1;
	private var _nativeX:Float = 0;
	private var _nativeY:Float = 0;
	private var _pinchPointA:Int = -1;
	private var _pinchPointB:Int = -1;
	private var _pinchAX:Float = 0;
	private var _pinchAY:Float = 0;
	private var _pinchBX:Float = 0;
	private var _pinchBY:Float = 0;
	private var _nativePinchDistance:Float = 0;
	private var _dom:Bool = false;
	#if (js && html5)
	private var _canvas:CanvasElement;
	private var _touchId:Int = -1;
	private var _pinchA:Int = -1;
	private var _pinchB:Int = -1;
	private var _domPinchDistance:Float = 0;
	private var _domPinching:Bool = false;
	private var _left:Float;
	private var _top:Float;
	private var _scaleX:Float;
	private var _scaleY:Float;
	#end

	public function new(stage:Stage, scene:Scene3D, camera:Camera3D) {
		_stage = stage;
		_scene = scene;
		_camera = camera;
		stage.addEventListener(Event.DEACTIVATE, cancel);
		stage.addEventListener(Event.RESIZE, cancel);
		#if (js && html5)
		if (setupDom()) return;
		#end
		stage.addEventListener(KeyboardEvent.KEY_DOWN, key);
		stage.addEventListener(MouseEvent.MOUSE_DOWN, nativeDown);
		stage.addEventListener(MouseEvent.MOUSE_MOVE, nativeMove);
		stage.addEventListener(MouseEvent.MOUSE_UP, nativeUp);
		stage.addEventListener(MouseEvent.MOUSE_WHEEL, nativeWheel);
		stage.addEventListener(TouchEvent.TOUCH_BEGIN, nativeTouchDown);
		stage.addEventListener(TouchEvent.TOUCH_MOVE, nativeTouchMove);
		stage.addEventListener(TouchEvent.TOUCH_END, nativeTouchEnd);
	}

	/** 两个示例的默认相机都在目标的正 Z 侧。切换场景时重新指定基准镜头。 */
	public function home(targetX:Float, targetY:Float, targetZ:Float, elevationMin:Float = -88):Void {
		_target.setTo(targetX, targetY, targetZ);
		var dy:Float = _camera.y - targetY;
		var dz:Float = _camera.z - targetZ;
		_distance = Math.sqrt(dy * dy + dz * dz);
		_initialElevation = Math.atan2(dy, dz);
		_minElevation = elevationMin * Math.PI / 180;
		_field = _camera.fieldOfView;
		_height = _camera.orthographicHeight;
		reset();
	}

	/** 水平移动的裁剪和跨区负载以其自身路线为中心。 */
	public inline function followX(x:Float):Void {
		_target.x = x;
		_camera.x = x + _offsetX;
	}

	public function setProjection(height:Float):Void {
		_height = height;
		apply();
	}

	public function reset():Void {
		cancel(null);
		_yaw = 0;
		_elevation = _initialElevation;
		_zoom = 1;
		apply();
	}

	private function set_enabled(value:Bool):Bool {
		if (!value) cancel(null);
		return enabled = value;
	}

	private function apply():Void {
		var radius:Float = _distance * Math.cos(_elevation);
		_offsetX = Math.sin(_yaw) * radius;
		_camera.setPosition(_target.x + _offsetX, _target.y + _distance * Math.sin(_elevation), _target.z + radius * Math.cos(_yaw));
		_camera.lookAt(_target);
		// 固定观察半径，缩小透视视场角时不会穿过前排模型。
		_camera.fieldOfView = _zoom == 1 ? _field : Math.atan(Math.tan(_field * Math.PI / 360) / _zoom) * 360 / Math.PI;
		_camera.orthographicHeight = _height / _zoom;
		_scene.requestRender();
	}

	private inline function accepts(x:Float, y:Float):Bool {
		return enabled && x >= 0 && x < _stage.stageWidth && y >= 0 && y < _stage.stageHeight && (allow == null || allow(x, y));
	}

	private function start(x:Float, y:Float):Bool {
		if (_pressed || !accepts(x, y)) return false;
		_pressed = true;
		_dragging = false;
		_startX = x;
		_startY = y;
		_startYaw = _yaw;
		_startElevation = _elevation;
		return true;
	}

	private function move(x:Float, y:Float):Void {
		if (!_pressed) return;
		var dx:Float = x - _startX, dy:Float = y - _startY;
		if (!_dragging && dx * dx + dy * dy < 16) return;
		_dragging = true;
		_yaw = (_startYaw - dx * 2 * Math.PI / _stage.stageWidth) % (2 * Math.PI);
		_elevation = Math.max(_minElevation, Math.min(88 * Math.PI / 180, _startElevation + dy * Math.PI / _stage.stageHeight));
		apply();
	}

	private function finish(x:Float, y:Float):Void {
		if (!_pressed) return;
		move(x, y);
		var click:Bool = !_dragging && accepts(x, y);
		cancel(null);
		if (click && onClick != null) onClick(x, y);
	}

	private function zoom(delta:Float):Void {
		var next:Float = Math.max(0.4, Math.min(8, _zoom * Math.exp(Math.max(-0.45, Math.min(0.45, delta)))));
		if (next == _zoom) return;
		_zoom = next;
		apply();
	}

	private function key(event:KeyboardEvent):Void {
		if (enabled && event.keyCode == 82 && !event.ctrlKey && !event.metaKey && !event.altKey && !event.isComposing) reset();
	}

	private function cancel(event:Event):Void {
		#if (js && html5)
		if (_pressed && _dom && _canvas != null) {
			Browser.window.removeEventListener("mousemove", mouseMove, true);
			Browser.window.removeEventListener("mouseup", mouseUp, true);
			_canvas.style.cursor = "";
		}
		_touchId = -1;
		_domPinching = false;
		_pinchA = _pinchB = -1;
		_domPinchDistance = 0;
		#end
		_touchPointId = _pinchPointA = _pinchPointB = -1;
		_nativePinchDistance = 0;
		_pressed = _dragging = false;
	}

	#if (js && html5)
	/** 只在浏览器 DOM 存在且具备所需方法时接管画布指针与触控；失败则退回舞台事件。 */
	private function setupDom():Bool {
		try {
			if (!js.Syntax.code("typeof window !== 'undefined' && typeof document !== 'undefined'")) return false;
			var doc:Dynamic = Browser.document;
			var win:Dynamic = Browser.window;
			if (doc == null || win == null || !Reflect.isFunction(Reflect.field(win, "addEventListener"))
				|| !Reflect.isFunction(Reflect.field(doc, "querySelector"))) return false;
			var found:Dynamic = Reflect.callMethod(doc, Reflect.field(doc, "querySelector"), ["#openfl-content canvas, #stage canvas"]);
			if (found == null || !Reflect.isFunction(Reflect.field(found, "addEventListener"))
				|| !Reflect.isFunction(Reflect.field(found, "getBoundingClientRect"))) return false;
			_canvas = cast found;
			win.addEventListener("mousedown", mouseDown, true);
			win.addEventListener("keydown", browserKey);
			_canvas.addEventListener("wheel", wheel, {passive: false});
			_canvas.addEventListener("dblclick", doubleClick);
			_canvas.addEventListener("touchstart", touchStart, {passive: false});
			_canvas.addEventListener("touchmove", touchMove, {passive: false});
			_canvas.addEventListener("touchend", touchEnd, {passive: false});
			_canvas.addEventListener("touchcancel", touchCancel, {passive: false});
			win.addEventListener("blur", blur);
			_dom = true;
			return true;
		} catch (_:Dynamic) {
			teardownDom();
			return false;
		}
	}

	private function teardownDom():Void {
		if (!_dom && _canvas == null) return;
		try {
			var win:Dynamic = Browser.window;
			if (win != null && Reflect.isFunction(Reflect.field(win, "removeEventListener"))) {
				win.removeEventListener("mousedown", mouseDown, true);
				win.removeEventListener("keydown", browserKey);
				win.removeEventListener("blur", blur);
			}
		} catch (_:Dynamic) {}
		if (_canvas != null) {
			try {
				_canvas.removeEventListener("wheel", wheel);
				_canvas.removeEventListener("dblclick", doubleClick);
				_canvas.removeEventListener("touchstart", touchStart);
				_canvas.removeEventListener("touchmove", touchMove);
				_canvas.removeEventListener("touchend", touchEnd);
				_canvas.removeEventListener("touchcancel", touchCancel);
			} catch (_:Dynamic) {}
		}
		_dom = false;
		_canvas = null;
		_touchId = -1;
	}

	private function measure():Bool {
		var rect:js.html.DOMRect = _canvas.getBoundingClientRect();
		if (rect.width <= 0 || rect.height <= 0) return false;
		_left = rect.left;
		_top = rect.top;
		_scaleX = _stage.stageWidth / rect.width;
		_scaleY = _stage.stageHeight / rect.height;
		return true;
	}

	private function mouseDown(event:js.html.MouseEvent):Void {
		if (!_dom || !enabled || _pressed || _touchId >= 0 || event.target != _canvas || event.button != 0 || !measure()) return;
		if (!start((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY)) return;
		// 只有从观察区开始的手势交给镜头，避免在按钮上松开时合成一次二维点击。
		event.stopPropagation();
		if (event.cancelable) event.preventDefault();
		Browser.window.addEventListener("mousemove", mouseMove, true);
		Browser.window.addEventListener("mouseup", mouseUp, true);
		_canvas.style.cursor = "grabbing";
	}

	private function mouseMove(event:js.html.MouseEvent):Void {
		if ((event.buttons & 1) == 0) cancel(null);
		else move((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY);
	}

	private function mouseUp(event:js.html.MouseEvent):Void {
		if (event.button != 0 || !_pressed) return;
		event.stopPropagation();
		finish((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY);
	}

	private function changedTouch(event:js.html.TouchEvent, id:Int):Dynamic {
		var list:Dynamic = untyped event.changedTouches;
		if (list == null) return null;
		var count:Int = Std.int(list.length);
		for (i in 0...count) {
			var touch:Dynamic = list[i];
			if (id < 0 || Std.int(touch.identifier) == id) return touch;
		}
		return null;
	}

	private function findTouch(list:Dynamic, id:Int):Dynamic {
		if (list == null) return null;
		var count:Int = Std.int(list.length);
		for (i in 0...count) {
			var touch:Dynamic = list[i];
			if (Std.int(touch.identifier) == id) return touch;
		}
		return null;
	}

	/** 双指必须从画布内开始，且两根手指的起点都通过 allow 过滤。 */
	private function acceptedPinchTouch(touch:Dynamic):Bool {
		if (_canvas == null || touch.target != _canvas) return false;
		if (_touchId >= 0 && _pressed && Std.int(touch.identifier) == _touchId) return accepts(_startX, _startY);
		if (!measure()) return false;
		return accepts((touch.clientX - _left) * _scaleX, (touch.clientY - _top) * _scaleY);
	}

	private function beginDomPinch(list:Dynamic):Bool {
		if (list == null || Std.int(list.length) != 2) return false;
		var a:Dynamic = list[0], b:Dynamic = list[1];
		if (!acceptedPinchTouch(a) || !acceptedPinchTouch(b)) return false;
		var dx:Float = a.clientX - b.clientX, dy:Float = a.clientY - b.clientY;
		var distance:Float = Math.sqrt(dx * dx + dy * dy);
		if (!(distance > 0)) return false;
		_pinchA = Std.int(a.identifier);
		_pinchB = Std.int(b.identifier);
		_domPinchDistance = distance;
		_domPinching = true;
		_pressed = _dragging = false;
		_touchId = -1;
		return true;
	}

	private function updateDomPinch(list:Dynamic):Void {
		var a:Dynamic = findTouch(list, _pinchA), b:Dynamic = findTouch(list, _pinchB);
		if (a == null || b == null) {
			_domPinching = false;
			return;
		}
		var dx:Float = a.clientX - b.clientX, dy:Float = a.clientY - b.clientY;
		var distance:Float = Math.sqrt(dx * dx + dy * dy);
		if (distance > 0 && _domPinchDistance > 0) zoom(Math.log(distance / _domPinchDistance) * 1.35);
		_domPinchDistance = distance;
	}

	private function touchStart(event:js.html.TouchEvent):Void {
		if (!enabled) return;
		if (_domPinching) {
			if (event.cancelable) event.preventDefault();
			event.stopPropagation();
			return;
		}
		var active:Dynamic = untyped event.touches;
		if (active != null && Std.int(active.length) >= 2) {
			if (beginDomPinch(active)) {
				if (event.cancelable) event.preventDefault();
				event.stopPropagation();
			}
			return;
		}
		if (_pressed || _touchId >= 0 || !measure()) return;
		var touch:Dynamic = changedTouch(event, -1);
		if (touch == null || touch.target != _canvas) return;
		var x:Float = (touch.clientX - _left) * _scaleX;
		var y:Float = (touch.clientY - _top) * _scaleY;
		if (!start(x, y)) return;
		_touchId = Std.int(touch.identifier);
		if (event.cancelable) event.preventDefault();
		event.stopPropagation();
	}

	private function touchMove(event:js.html.TouchEvent):Void {
		if (!enabled) return;
		var active:Dynamic = untyped event.touches;
		if (_domPinching) {
			updateDomPinch(active);
			if (event.cancelable) event.preventDefault();
			event.stopPropagation();
			return;
		}
		if (_touchId < 0 || !_pressed) return;
		var touch:Dynamic = changedTouch(event, _touchId);
		if (touch == null) return;
		move((touch.clientX - _left) * _scaleX, (touch.clientY - _top) * _scaleY);
		if (event.cancelable) event.preventDefault();
		event.stopPropagation();
	}

	private function touchEnd(event:js.html.TouchEvent):Void {
		if (_domPinching) {
			var remaining:Dynamic = untyped event.touches;
			if (remaining == null || Std.int(remaining.length) < 2) {
				_domPinching = false;
				_pinchA = _pinchB = -1;
			}
			if (event.cancelable) event.preventDefault();
			event.stopPropagation();
			return;
		}
		if (_touchId < 0) return;
		var touch:Dynamic = changedTouch(event, _touchId);
		if (touch == null) return;
		var x:Float = (touch.clientX - _left) * _scaleX;
		var y:Float = (touch.clientY - _top) * _scaleY;
		_touchId = -1;
		if (event.cancelable) event.preventDefault();
		event.stopPropagation();
		finish(x, y);
	}

	private function touchCancel(_:js.html.TouchEvent):Void {
		cancel(null);
	}

	private function blur(_:js.html.Event):Void cancel(null);

	private function browserKey(event:js.html.KeyboardEvent):Void {
		if (!enabled || event.ctrlKey || event.metaKey || event.altKey || event.repeat || event.isComposing) return;
		if (event.target != Browser.document.body && event.target != _canvas) return;
		if (event.code == "KeyR") reset();
	}

	private function doubleClick(event:js.html.MouseEvent):Void {
		if (enabled && _dom && measure() && accepts((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY)) reset();
	}

	private function wheel(event:WheelEvent):Void {
		if (!enabled || event.ctrlKey || event.metaKey || event.deltaY == 0 || !measure()) return;
		if (!accepts((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY)) return;
		if (event.cancelable) event.preventDefault();
		var unit:Float = event.deltaMode == 1 ? 32 : event.deltaMode == 2 ? 360 : 1;
		zoom(-event.deltaY * unit * 0.00145);
	}
	#end

	private function nativeDown(e:MouseEvent):Void start(e.stageX, e.stageY);
	private function nativeMove(e:MouseEvent):Void move(e.stageX, e.stageY);
	private function nativeUp(e:MouseEvent):Void finish(e.stageX, e.stageY);
	private function nativeWheel(e:MouseEvent):Void {
		if (accepts(e.stageX, e.stageY)) zoom(e.delta * 0.05);
	}
	private inline function nativePinchDistance():Float {
		var dx:Float = _pinchAX - _pinchBX, dy:Float = _pinchAY - _pinchBY;
		return Math.sqrt(dx * dx + dy * dy);
	}

	private function nativeTouchDown(e:TouchEvent):Void {
		if (!enabled || _pinchPointA >= 0) return;
		if (_touchPointId >= 0 && e.touchPointID != _touchPointId) {
			// 第二根手指必须通过手势起点过滤，避免从工具条或允许区域外加入时劫持镜头。
			if (!accepts(_startX, _startY) || !accepts(e.stageX, e.stageY)) return;
			// 第二根手指加入后结束单指拖拽，改用双指距离缩放。
			_pinchPointA = _touchPointId;
			_pinchAX = _nativeX;
			_pinchAY = _nativeY;
			_pinchPointB = e.touchPointID;
			_pinchBX = e.stageX;
			_pinchBY = e.stageY;
			_nativePinchDistance = nativePinchDistance();
			_touchPointId = -1;
			_pressed = _dragging = false;
			return;
		}
		if (_pressed || _touchPointId >= 0) return;
		if (!start(e.stageX, e.stageY)) return;
		_touchPointId = e.touchPointID;
		_nativeX = e.stageX;
		_nativeY = e.stageY;
	}

	private function nativeTouchMove(e:TouchEvent):Void {
		if (!enabled) return;
		if (_pinchPointA >= 0) {
			if (e.touchPointID == _pinchPointA) {
				_pinchAX = e.stageX;
				_pinchAY = e.stageY;
			} else if (e.touchPointID == _pinchPointB) {
				_pinchBX = e.stageX;
				_pinchBY = e.stageY;
			} else return;
			var distance:Float = nativePinchDistance();
			if (distance > 0 && _nativePinchDistance > 0) zoom(Math.log(distance / _nativePinchDistance) * 1.35);
			_nativePinchDistance = distance;
			return;
		}
		if (!_pressed || _touchPointId != e.touchPointID) return;
		_nativeX = e.stageX;
		_nativeY = e.stageY;
		move(e.stageX, e.stageY);
	}

	private function nativeTouchEnd(e:TouchEvent):Void {
		if (_pinchPointA >= 0) {
			if (e.touchPointID == _pinchPointA || e.touchPointID == _pinchPointB) {
				_pinchPointA = _pinchPointB = -1;
				_nativePinchDistance = 0;
			}
			return;
		}
		if (!_pressed || _touchPointId != e.touchPointID) return;
		_touchPointId = -1;
		finish(e.stageX, e.stageY);
	}

	public function dispose():Void {
		enabled = false;
		_stage.removeEventListener(Event.DEACTIVATE, cancel);
		_stage.removeEventListener(Event.RESIZE, cancel);
		_stage.removeEventListener(KeyboardEvent.KEY_DOWN, key);
		#if (js && html5)
		teardownDom();
		#end
		_stage.removeEventListener(MouseEvent.MOUSE_DOWN, nativeDown);
		_stage.removeEventListener(MouseEvent.MOUSE_MOVE, nativeMove);
		_stage.removeEventListener(MouseEvent.MOUSE_UP, nativeUp);
		_stage.removeEventListener(MouseEvent.MOUSE_WHEEL, nativeWheel);
		_stage.removeEventListener(TouchEvent.TOUCH_BEGIN, nativeTouchDown);
		_stage.removeEventListener(TouchEvent.TOUCH_MOVE, nativeTouchMove);
		_stage.removeEventListener(TouchEvent.TOUCH_END, nativeTouchEnd);
		allow = null;
		onClick = null;
	}
}
