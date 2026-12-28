package;

import hx.assets.AssetObject;
import hx.assets.Assets;
import hx.assets.ModelAsset;
import hx.controls3d.ActionInput3D;
import hx.core.Hxmaker;
import hx.display.Stage;
import hx.events.Event;
import hx.events.FutureErrorEvent;
import hx.events.MouseEvent;
import hx.events.TouchEvent;
import hx.geom.Vector3D;
import hx.render3d.SceneQuality3D;
import hx.render3d.RenderStats3D;
import hx.scene3d.SceneAsset3D;

class CombinedStage extends Stage {
	private var _assets:Assets = new Assets();
	private var _robot:ModelAsset;
	private var _session:HighlandSession;
	private var _hud:CombinedHud;
	private var _input:ActionInput3D = new ActionInput3D();
	private var _move:Vector3D = new Vector3D();
	private var _tool:String = "navigate";
	private var _mode:String = "full";
	private var _quality:Int = 0;
	private var _tiers:Array<String> = ["auto", "low", "medium", "high"];
	private var _names:Array<String> = ["自动", "低", "中", "高"];
	private var _press:String;
	private var _pointer:Int;
	private var _x:Float;
	private var _y:Float;
	private var _lastTouch:Float = -1;
	private var _message:String = "";
	private var _time:Float = 0;
	private var _feedback:Float = 0;
	private var _lost:Bool = false;
	private var _inactive:Bool = false;
	private var _released:Bool = false;
	private var _generation:Int = 0;
	private var _hooks:PlatformBridge;
	#if (hxmaker_3d_profile && hxmaker_terrain_profile)
	private var _meter:CombinedMeter;
	#end

	override public function onStageInit():Void {
		super.onStageInit();
		_hud = new CombinedHud();
		addChild(_hud);
		_hud.fitHud(stageWidth, stageHeight);
		_hooks = new PlatformBridge(this);
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		var requested:String = _hooks.mode();
		if (requested == "land" || requested == "actor") _mode = requested;
		#end
		_input.bindStage(this);
		var keys:Array<Int> = [65, 68, 87, 83, 37, 39, 38, 40];
		var actions:Array<String> = ["left","right","forward","back"];
		for (i in 0...keys.length) _input.bindKey(actions[i % 4], keys[i]);
		_input.bindKey("jump", 32);
		_input.bindKey("spawn", 82);
		addEventListener(Event.RESIZE, fitStage);
		addEventListener(Event.DEACTIVATE, deactivate);
		addEventListener(Event.ACTIVATE, activate);
		if (!_hooks.pointerInput) {
			addEventListener(MouseEvent.MOUSE_DOWN, mouseDown);
			addEventListener(MouseEvent.MOUSE_UP, mouseUp);
			addEventListener(TouchEvent.TOUCH_BEGIN, touchDown);
			addEventListener(TouchEvent.TOUCH_END, touchUp);
		}
		_assets.loadModel("assets/robot.glb");
		_assets.onComplete(ready);
		_assets.onError(function(error:FutureErrorEvent):Void {
			_assets.stop();
			if (!_released) _hud.update("机器人载入失败", 0);
		});
		_assets.start();
	}

	private function ready(result:AssetObject<Assets>):Void {
		if (_released) {
			result.data.clean();
			return;
		}
		_robot = result.data.getModel("robot");
		open(Highland.scene(Highland.pine()));
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		if (_hooks.measure()) _meter = new CombinedMeter(_mode, _session);
		#end
	}

	private function open(asset:SceneAsset3D):Void {
		var next:HighlandSession = new HighlandSession(asset, _robot, _mode);
		next.live.scene.quality = new SceneQuality3D(_tiers[_quality]);
		next.live.scene.onUpdate = updateWorld;
		Hxmaker.setScene3D(next.live.scene, next.live.camera);
		if (_session != null) _session.dispose();
		_session = next;
		_generation++;
		clearInput();
		_hud.setText("gate", "封路");
		show("点击地面行走，或前往山屋");
	}

	private function fitStage(_:Event):Void {
		clearInput();
		_hud.fitHud(stageWidth, stageHeight);
		interrupt();
	}
	private function activate(_:Event):Void setInactive(false);
	private function deactivate(_:Event):Void setInactive(true);

	public function setInactive(value:Bool):Void {
		_inactive = value;
		if (value) {
			clearInput();
			interrupt();
		}
	}

	private function interrupt():Void {
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		if (_meter != null) _meter.cancel();
		#end
	}

	public function context(lost:Bool):Void {
		_lost = lost;
		clearInput();
		interrupt();
		if (!lost && _session != null) {
			_session.live.scene.requestRender();
			show("正在恢复绘制");
		}
	}

	private function clearInput():Void {
		_input.clear();
		_press = null;
	}

	private function mouseDown(e:MouseEvent):Void {
		if (haxe.Timer.stamp() - _lastTouch > 0.65) down(-1, e.stageX, e.stageY);
	}
	private function mouseUp(e:MouseEvent):Void up(-1, e.stageX, e.stageY);
	private function touchDown(e:TouchEvent):Void {
		_lastTouch = haxe.Timer.stamp();
		down(e.touchPointID, e.stageX, e.stageY);
	}
	private function touchUp(e:TouchEvent):Void {
		_lastTouch = haxe.Timer.stamp();
		up(e.touchPointID, e.stageX, e.stageY);
	}

	public function down(pointer:Int, x:Float, y:Float):Void {
		if (_press != null || _session == null || _inactive || _lost || _mode != "full") return;
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		if (_meter != null && _meter.active) return;
		#end
		_pointer = pointer;
		_x = x;
		_y = y;
		_press = _hud.hit(x, y);
	}

	public function cancel(pointer:Int):Void {
		if (pointer == _pointer) _press = null;
	}

	public function up(pointer:Int, x:Float, y:Float):Void {
		if (_press == null || pointer != _pointer) return;
		var key:String = _press;
		_press = null;
		if (key == "" || key != _hud.hit(x, y) || Math.abs(x - _x) + Math.abs(y - _y) > 24) return;
		var route:HighlandRoute = _session.route;
		switch (key) {
			case "world": show(_session.pick(_session.live.camera.screenRay(x, y, stageWidth, stageHeight), _tool));
			case "navigate", "barrier", "raise", "lower":
				_tool = key;
				_hud.select(key);
				show(switch (key) {
					case "navigate": "点击地面设置目的地";
					case "barrier": "点地面放置，点路障移除";
					case "raise": "点击地形抬高";
					default: "点击地形降低";
				});
			case "lodge": show(_session.toLodge());
			case "jump": _input.setAction("jump", "pad", 1); _input.setAction("jump", "pad", 0);
			case "gate": show(route.toggleGate());
			case "clear": route.clear(); show("路障已清除");
			case "reset": resetActor();
			case "quality":
				_quality = (_quality + 1) % _tiers.length;
				_session.live.scene.quality = new SceneQuality3D(_tiers[_quality]);
				_hud.setText("quality", "画质 " + _names[_quality]);
				show("画质已切换");
			case "bind":
				clearInput();
				Hxmaker.setScene3D(null);
				Hxmaker.setScene3D(_session.live.scene, _session.live.camera);
				_generation++;
				show("已重挂当前场景");
			case "reload":
				try {
					open(_session.snapshot());
					show("关卡已重载，保留地形编辑");
				} catch (error:Dynamic) {
					show("重载失败");
					trace(error);
				}
		}
		_hud.setText("gate", _session.route.closed ? "开放" : "封路");
	}

	private function resetActor():Void {
		_session.spawn();
		_hud.setText("gate", "封路");
		_tool = "navigate";
		_hud.select(_tool);
		show("已回到起点");
	}

	private function show(message:String):Void {
		_message = message.split("。")[0];
		_feedback = 1.5;
		_time = 0;
	}

	private function updateWorld(dt:Float):Void {
		if (_lost || _inactive) return;
		var elapsed:Float = Math.min(0.05, dt);
		_input.movement("left", "right", "forward", "back", _move);
		var jump:Bool = _input.pressed("jump");
		var reset:Bool = _input.pressed("spawn");
		_input.endFrame();
		var result:Dynamic = null;
		#if (hxmaker_3d_profile && hxmaker_terrain_profile)
		if (_meter != null) {
			result = _meter.result;
			if (_meter.active) {
				_meter.advance(_move);
				elapsed = 1 / 60;
				reset = jump = false;
			}
		}
		#end
		if (reset) resetActor();
		_session.update(elapsed, _move, jump);
		_time -= elapsed;
		_feedback -= elapsed;
		if (_time > 0) return;
		_time = 0.15;
		var route:HighlandRoute = _session.route;
		var stats:RenderStats3D = _session.live.scene.stats;
		var state:String = route == null ? _mode : route.summary().split(" · ")[0];
		if (_session.inside) state = "已进入山屋门前";
		var text:String = stats.lastError != null ? "绘制异常，请重新挂接" : _feedback > 0 ? _message : state + "  /  " + stats.drawCalls + " 次绘制";
		var progress:Float = 1;
		if (route != null && route.agent.path != null && route.agent.path.status == FOUND)
			progress = route.agent.waypointIndex / route.agent.path.nodeIds.length;
		_hud.update(text, progress);
		_hooks.publish(_session, _generation, result);
	}

	override public function dispose():Void {
		if (_released) return;
		_released = true;
		_hooks.dispose();
		_input.dispose();
		interrupt();
		removeEventListener(Event.RESIZE, fitStage);
		removeEventListener(Event.DEACTIVATE, deactivate);
		removeEventListener(Event.ACTIVATE, activate);
		removeEventListener(MouseEvent.MOUSE_DOWN, mouseDown);
		removeEventListener(MouseEvent.MOUSE_UP, mouseUp);
		removeEventListener(TouchEvent.TOUCH_BEGIN, touchDown);
		removeEventListener(TouchEvent.TOUCH_END, touchUp);
		Hxmaker.setScene3D(null);
		if (_session != null) _session.dispose();
		_assets.clean();
		super.dispose();
	}
}
