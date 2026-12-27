package;

#if (js && html5)
import js.Browser;
import js.html.DOMElement;
import js.html.Event;
import js.html.InputElement;
import js.html.KeyboardEvent;
import js.html.MouseEvent;
import js.html.PointerEvent;
import js.html.WheelEvent;

/** HTML5 示例把浏览器指针转换为引擎动作，键盘由 hxmaker 舞台转发。 */
class CharacterPage {
	private var _game:GameStage;
	private var _surface:DOMElement;
	private var _stage:DOMElement;
	private var _pointer:Null<Int>;
	private var _startX:Float;
	private var _startY:Float;
	private var _lastX:Float;
	private var _lastY:Float;
	private var _dragging:Bool = false;
	private var _outputs:Map<String, DOMElement> = [];
	private var _cleanup:Array<Void->Void> = [];

	public function new(game:GameStage) {
		_game = game;
		_surface = element("surface");
		_stage = element("stage");
		for (id in ["target", "position", "ground", "contact", "animation", "markers", "ray", "events"]) _outputs.set(id, element(id));
		_surface.addEventListener("pointerdown", pointerDown);
		_surface.addEventListener("pointermove", pointerMove);
		_surface.addEventListener("pointerup", pointerUp);
		_surface.addEventListener("pointercancel", pointerCancelled);
		_surface.addEventListener("lostpointercapture", pointerCancelled);
		_surface.addEventListener("wheel", onWheel, {passive: false});
		Browser.window.addEventListener("resize", resize);
		Browser.window.addEventListener("blur", blur);
		Browser.window.addEventListener("keydown", handleKeys, true);
		Browser.document.addEventListener("click", releasePointerFocus);
		resize(null);
		for (action in ["left", "right", "forward", "back", "jump"]) bindPad(action);
		element("switch-target").onclick = function(_:Event):Void game.toggleTarget();
		element("reset").onclick = function(_:Event):Void game.reset();
		element("advance").onclick = function(_:Event):Void game.previewMarkers();
		var poseRate:InputElement = cast element("pose-rate");
		poseRate.onchange = function(_:Event):Void game.setPoseRate(poseRate.checked);
	}

	private function element(id:String):DOMElement return Browser.document.getElementById(id);

	public function text(id:String, value:String):Void {
		var output:DOMElement = _outputs.get(id);
		if (output.textContent != value) output.textContent = value;
	}

	private function resize(event:Event):Void {
		_stage.style.transform = "scale(" + (_surface.clientWidth / 960) + ")";
	}

	private function blur(event:Event):Void {
		_pointer = null;
		_game.input.clear();
	}

	/** 鼠标点击后把空格交还给角色，键盘导航时仍可用空格操作获得焦点的控件。 */
	private function releasePointerFocus(event:MouseEvent):Void {
		var target:DOMElement = cast event.target;
		if (event.detail > 0 && (target.tagName == "BUTTON" || target.tagName == "INPUT")) target.blur();
	}

	private function handleKeys(event:KeyboardEvent):Void {
		var target:DOMElement = cast event.target;
		if (event.keyCode == 32 && target != null && (target.tagName == "INPUT" || target.tagName == "BUTTON")) {
			event.stopImmediatePropagation();
			return;
		}
		if (event.keyCode == 32 || (event.keyCode >= 37 && event.keyCode <= 40)) event.preventDefault();
	}

	private function pointerDown(event:PointerEvent):Void {
		if (_pointer != null || event.button != 0) return;
		_pointer = event.pointerId;
		_surface.setPointerCapture(event.pointerId);
		_startX = _lastX = event.clientX;
		_startY = _lastY = event.clientY;
		_dragging = false;
	}

	private function pointerMove(event:PointerEvent):Void {
		if (_pointer != event.pointerId) return;
		var dx:Float = event.clientX - _startX, dy:Float = event.clientY - _startY;
		if (!_dragging && dx * dx + dy * dy < 16) return;
		_dragging = true;
		_game.input.addPointerDelta(event.clientX - _lastX, event.clientY - _lastY);
		_lastX = event.clientX;
		_lastY = event.clientY;
	}

	private function pointerUp(event:PointerEvent):Void {
		if (_pointer != event.pointerId) return;
		pointerMove(event);
		_pointer = null;
		if (_dragging) return;
		var rect:js.html.DOMRect = _surface.getBoundingClientRect();
		var x:Float = (event.clientX - rect.left) / rect.width;
		var y:Float = (event.clientY - rect.top) / rect.height;
		if (x >= 0 && x <= 1 && y >= 0 && y <= 1) _game.pick(x * _game.stageWidth, y * _game.stageHeight);
	}

	private function pointerCancelled(event:PointerEvent):Void {
		if (_pointer == event.pointerId) _pointer = null;
	}

	private function onWheel(event:WheelEvent):Void {
		event.preventDefault();
		var pixels:Float = event.deltaY * (event.deltaMode == 1 ? 16 : event.deltaMode == 2 ? _surface.clientHeight : 1);
		_game.input.addPointerDelta(0, 0, pixels * 0.004);
	}

	private function bindPad(action:String):Void {
		var button:DOMElement = element("pad-" + action);
		var down:PointerEvent->Void = function(event:PointerEvent):Void {
			if (event.button != 0) return;
			event.preventDefault();
			button.setPointerCapture(event.pointerId);
			_game.input.setAction(action, "pointer:" + event.pointerId, 1);
		};
		var up:PointerEvent->Void = function(event:PointerEvent):Void {
			_game.input.setAction(action, "pointer:" + event.pointerId, 0);
		};
		button.addEventListener("pointerdown", down);
		button.addEventListener("pointerup", up);
		button.addEventListener("pointercancel", up);
		button.addEventListener("lostpointercapture", up);
		_cleanup.push(function():Void {
			button.removeEventListener("pointerdown", down);
			button.removeEventListener("pointerup", up);
			button.removeEventListener("pointercancel", up);
			button.removeEventListener("lostpointercapture", up);
		});
	}

	public function dispose():Void {
		for (unbind in _cleanup) unbind();
		_surface.removeEventListener("pointerdown", pointerDown);
		_surface.removeEventListener("pointermove", pointerMove);
		_surface.removeEventListener("pointerup", pointerUp);
		_surface.removeEventListener("pointercancel", pointerCancelled);
		_surface.removeEventListener("lostpointercapture", pointerCancelled);
		_surface.removeEventListener("wheel", onWheel);
		Browser.window.removeEventListener("resize", resize);
		Browser.window.removeEventListener("blur", blur);
		Browser.window.removeEventListener("keydown", handleKeys, true);
		Browser.document.removeEventListener("click", releasePointerFocus);
		for (id in ["switch-target", "reset", "advance"]) element(id).onclick = null;
		element("pose-rate").onchange = null;
	}
}
#end
