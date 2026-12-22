package;

import hx.display.Stage;
import hx.display3d.Camera3D;
import hx.display3d.Scene3D;
import hx.events.Event;
import hx.events.KeyboardEvent;
import hx.events.MouseEvent;
import hx.geom.Vector3D;
#if (js && html5 && !wechat)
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
	#if (js && html5 && !wechat)
	private var _canvas:CanvasElement;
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
		#if (js && html5 && !wechat)
		_canvas = cast Browser.document.querySelector("#openfl-content canvas, #stage canvas");
		if (_canvas != null) {
			Browser.window.addEventListener("mousedown", mouseDown, true);
			Browser.window.addEventListener("keydown", browserKey);
			_canvas.addEventListener("wheel", wheel, {passive:false});
			_canvas.addEventListener("dblclick", doubleClick);
			Browser.window.addEventListener("blur", blur);
			return;
		}
		#end
		stage.addEventListener(KeyboardEvent.KEY_DOWN, key);
		stage.addEventListener(MouseEvent.MOUSE_DOWN, nativeDown);
		stage.addEventListener(MouseEvent.MOUSE_MOVE, nativeMove);
		stage.addEventListener(MouseEvent.MOUSE_UP, nativeUp);
		stage.addEventListener(MouseEvent.MOUSE_WHEEL, nativeWheel);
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
		if (!accepts(x, y)) return false;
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
		#if (js && html5 && !wechat)
		if (_pressed && _canvas != null) {
			Browser.window.removeEventListener("mousemove", mouseMove, true);
			Browser.window.removeEventListener("mouseup", mouseUp, true);
			_canvas.style.cursor = "";
		}
		#end
		_pressed = _dragging = false;
	}

	#if (js && html5 && !wechat)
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
		if (!enabled || event.target != _canvas || event.button != 0 || !measure()) return;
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

	private function blur(_:js.html.Event):Void cancel(null);

	private function browserKey(event:js.html.KeyboardEvent):Void {
		if (!enabled || event.ctrlKey || event.metaKey || event.altKey || event.repeat || event.isComposing) return;
		if (event.target != Browser.document.body && event.target != _canvas) return;
		if (event.code == "KeyR") reset();
	}

	private function doubleClick(event:js.html.MouseEvent):Void {
		if (enabled && measure() && accepts((event.clientX - _left) * _scaleX, (event.clientY - _top) * _scaleY)) reset();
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

	public function dispose():Void {
		enabled = false;
		_stage.removeEventListener(Event.DEACTIVATE, cancel);
		_stage.removeEventListener(Event.RESIZE, cancel);
		_stage.removeEventListener(KeyboardEvent.KEY_DOWN, key);
		#if (js && html5 && !wechat)
		if (_canvas != null) {
			Browser.window.removeEventListener("mousedown", mouseDown, true);
			Browser.window.removeEventListener("keydown", browserKey);
			_canvas.removeEventListener("wheel", wheel);
			_canvas.removeEventListener("dblclick", doubleClick);
			Browser.window.removeEventListener("blur", blur);
		}
		#end
		_stage.removeEventListener(MouseEvent.MOUSE_DOWN, nativeDown);
		_stage.removeEventListener(MouseEvent.MOUSE_MOVE, nativeMove);
		_stage.removeEventListener(MouseEvent.MOUSE_UP, nativeUp);
		_stage.removeEventListener(MouseEvent.MOUSE_WHEEL, nativeWheel);
		allow = null;
		onClick = null;
	}
}
