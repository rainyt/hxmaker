package;

#if (js && html5 && !wechat)
import js.Browser;
import js.html.CanvasElement;
import js.html.DOMElement;
import js.html.Event;
import js.html.PointerEvent;
#end

/** 浏览器只负责把画布坐标送给同一套舞台逻辑，并提供设备恢复和观测入口。 */
class PlatformBridge {
	public var pointerInput(default, null):Bool = false;
	private var _stage:CombinedStage;
	#if (js && html5 && !wechat)
	private var _canvas:CanvasElement;
	private var _restore:js.html.ButtonElement;
	private var _extension:Dynamic;
	private var _lost:Bool = false;
	private var _recovering:Bool = false;
	private var _recoveries:Int = 0;
	private var _timer:Int;
	private var _report:DOMElement;
	#end

	public function new(stage:CombinedStage) {
		_stage = stage;
		#if (js && html5 && !wechat)
		if (!SafeWeb.hasDom()) return;
		_canvas = cast Browser.document.querySelector("#stage canvas");
		if (_canvas == null) return;
		_restore = cast Browser.document.getElementById("restore");
		_report = Browser.document.getElementById("metrics");
		pointerInput = js.Syntax.code("typeof window.PointerEvent !== 'undefined'");
		if (pointerInput) {
			_canvas.addEventListener("pointerdown", pointer);
			_canvas.addEventListener("pointerup", pointer);
			_canvas.addEventListener("pointercancel", cancel);
			_canvas.addEventListener("lostpointercapture", cancel);
		}
		Browser.window.addEventListener("blur", blur);
		Browser.window.addEventListener("focus", focus);
		Browser.document.addEventListener("visibilitychange", focus);
		_canvas.addEventListener("webglcontextlost", lost);
		_canvas.addEventListener("webglcontextrestored", restored);
		if (_restore != null) _restore.onclick = function(_) {
			if (_lost || _recovering) return;
			var gl:Dynamic = _canvas.getContext("webgl2");
			if (gl == null) gl = _canvas.getContext("webgl");
			_extension = gl == null ? null : gl.getExtension("WEBGL_lose_context");
			if (_extension == null) {
				_restore.textContent = "设备不支持模拟恢复";
				return;
			}
			_restore.disabled = true;
			_extension.loseContext();
		};
		#end
	}

	public function mode():String return SafeWeb.query("case");
	public function measure():Bool return SafeWeb.query("bench") == "1";

	#if (js && html5 && !wechat)
	private function pointer(e:PointerEvent):Void {
		if (e.button != 0 || !e.isPrimary) return;
		e.preventDefault();
		var rect:js.html.DOMRect = _canvas.getBoundingClientRect();
		var x:Float = (e.clientX - rect.left) * _stage.stageWidth / rect.width;
		var y:Float = (e.clientY - rect.top) * _stage.stageHeight / rect.height;
		if (e.type == "pointerdown") {
			_canvas.setPointerCapture(e.pointerId);
			_stage.down(e.pointerId, x, y);
		} else _stage.up(e.pointerId, x, y);
	}
	private function cancel(e:PointerEvent):Void _stage.cancel(e.pointerId);
	private function blur(_:Event):Void _stage.setInactive(true);
	private function focus(_:Event):Void _stage.setInactive(Browser.document.hidden);
	private function lost(e:Event):Void {
		e.preventDefault();
		_lost = true;
		_stage.context(true);
		if (_report != null) _report.textContent = "上下文已丢失，等待恢复";
		if (_extension != null) _timer = Browser.window.setTimeout(function():Void {
			if (_lost && _extension != null) _extension.restoreContext();
		}, 650);
	}
	private function restored(_:Event):Void {
		_lost = false;
		_extension = null;
		_recovering = true;
		_stage.context(false);
		if (_report != null) _report.textContent = "正在重建画面…";
	}
	#end

	public function publish(session:HighlandSession, generation:Int, result:Dynamic):Void {
		#if (js && html5 && !wechat)
		if (_report == null || _lost) return;
		var stats:hx.render3d.RenderStats3D = session.live.scene.stats;
		if (stats.device == null || stats.lastError != null) {
			if (stats.lastError != null) _report.textContent = stats.lastError;
			return;
		}
		if (_recovering && stats.frames > 0) {
			_recovering = false;
			_recoveries++;
			if (_restore != null) _restore.disabled = false;
		}
		var route:HighlandRoute = session.route;
		var info:Dynamic = {generation:generation, recoveries:_recoveries, frames:stats.frames, device:stats.device.recommended,
			quality:stats.effectiveQuality, shadow:stats.effectiveShadowSize, gpuSkin:stats.gpuSkinnedMeshes, cpuSkin:stats.cpuSkinnedMeshes,
			draws:stats.drawCalls, textures:stats.textures, instances:stats.hardwareInstances, fallback:stats.fallbackInstances,
			state:route == null ? mode() : route.agent.state, plans:route == null ? 0 : route.agent.planCount,
			barriers:route == null ? 0 : route.barriers, picks:session.picks, chunks:session.rebuilt, moves:session.moves, jumps:session.jumps,
			x:session.actor.x, y:session.actor.y, z:session.actor.z, inside:session.inside, warning:stats.effectWarning};
		_report.setAttribute("data-state", haxe.Json.stringify(info));
		var summary:String = '画质 ${stats.effectiveQuality}　·　阴影 ${stats.effectiveShadowSize}　·　规划 ${info.plans} 次　·　恢复 ${_recoveries} 次';
		if (_report.textContent != summary) _report.textContent = summary;
		if (result != null) {
			var out:DOMElement = Browser.document.getElementById("result");
			if (out != null && out.hidden) {
				out.textContent = haxe.Json.stringify(result, null, "  ");
				out.hidden = false;
			}
		}
		#end
	}

	public function dispose():Void {
		#if (js && html5 && !wechat)
		if (_canvas == null) return;
		if (_restore != null) _restore.onclick = null;
		Browser.window.clearTimeout(_timer);
		Browser.window.removeEventListener("blur", blur);
		Browser.window.removeEventListener("focus", focus);
		Browser.document.removeEventListener("visibilitychange", focus);
		_canvas.removeEventListener("webglcontextlost", lost);
		_canvas.removeEventListener("webglcontextrestored", restored);
		_canvas.removeEventListener("pointerdown", pointer);
		_canvas.removeEventListener("pointerup", pointer);
		_canvas.removeEventListener("pointercancel", cancel);
		_canvas.removeEventListener("lostpointercapture", cancel);
		#end
	}
}
