package;

import hx.core.Hxmaker;
#if debug
import hx.core.Engine;
#end
import hx.core.OpenFlBitmapData;
import hx.display.BitmapData;
import hx.display.Box;
import hx.display.Image;
import hx.display.Label;
import hx.display.Quad;
import hx.display.Stage;
import hx.display.TextFormat;
import hx.display3d.Camera3D;
import hx.display3d.Mesh3D;
import hx.display3d.Scene3D;
import hx.events.Event;
import hx.events.MouseEvent;
import hx.filters.LabelStrokeFilter;
import hx.geom.Rectangle;
import hx.geometry3d.Geometry3D;
import hx.render3d.BatchMode3D;
import hx.render3d.RenderStats3D;
import hx.render3d.PostProcess3D;
import hx.render3d.QualityTier3D;
import hx.render3d.SceneQuality3D;
import hx.events.TouchEvent;

/** 两个模型共用一份几何，近处的青色方块先提交。 */
class GameStage extends Stage {
	private var _scene:Scene3D;
	private var _camera:Camera3D;
	private var _orbit:OrbitPreview;
	private var _front:Mesh3D;
	private var _back:Mesh3D;
	private var _bound:Bool = true;
	private var _frontFirst:Bool = true;
	private var _status:Label;
	private var _title:Label;
	private var _hint:Label;
	private var _indicator:Label;
	private var _batchPanel:Box;
	private var _batchModes:Array<BatchMode3D> = [OFF, MATERIAL, MULTI_TEXTURE];
	private var _batchStats:Label;
	private var _batchButtons:Array<Quad> = [];
	private var _lastDraws:Int = -1;
	private var _lastMeshes:Int = -1;
	private var _lastSkin:String;
	private var _gallery:GeometryGallery;
	private var _robots:RobotGallery;
	private var _lighting:LightingPanel;
	private var _lastShadow:Int = -1;
	private var _lastMain:Int = -1;
	private var _lastCached:Bool = false;
	private var _captions:Array<Label> = [];
	private var _mode:Int = 2;
	private static inline var DEPTH_HINT:String = "青色方块在前，橙色方块在后。暂停后交换提交顺序，遮挡关系应保持不变。";
	private var _swatches:Array<BitmapData> = [];
	private var _controls:Box;
	private var _overlay:Box;
	private var _qualityBox:Box;
	private var _qualityLabel:Label;
	private var _qualityIndex:Int = 0;
	private var _shownQuality:Int = -1;
	private var _shownEffective:QualityTier3D;
	private var _shownDevice:Bool = false;
	private var _lastQualityTouch:Float = -1;
	private var _qualityTouchId:Int = -1;
	private var _qualityTouchX:Float = 0;
	private var _qualityTouchY:Float = 0;
	private static inline var QUALITY_WIDTH:Int = 170;
	private static var QUALITIES:Array<String> = ["default","auto","low","medium","high"];

	override public function onStageInit():Void {
		super.onStageInit();
		_scene = new Scene3D();
		_scene.batchMode = switch (SafeWeb.query("batch")) {
			case "off": OFF;
			case "material": MATERIAL;
			default: MULTI_TEXTURE;
		};
		var requestedQuality:String = SafeWeb.query("quality");
		if (requestedQuality != null) {
			var found:Int = QUALITIES.indexOf(requestedQuality);
			if (found >= 0) _qualityIndex = found;
		}
		_camera = new Camera3D();
		_camera.z = 6.5;
		_camera.fieldOfView = 45;
		_scene.addChild(_camera);
		var views:SampleViews = new SampleViews();
		views.readQuery();
		var post:PostProcess3D = new PostProcess3D();
		post.clearColor = 0x0b1424;
		_scene.postProcess = views.process(post);
		if (views.mode == "inset" || views.mode == "both") {
			_scene.addView(views.inset(0, new Rectangle(0.025, 0.158, 0.18, 0.151875)));
		}

		var geometry:Geometry3D = Geometry3D.box();
		_front = new Mesh3D(geometry, 0x44e6d4);
		_front.setPosition(-0.46, -0.07, 1.6);
		_front.setScale(1.48, 1.48, 1.48);
		_front.rotationX = 22;
		_front.rotationY = -30;
		_back = new Mesh3D(geometry, 0xff9957);
		_back.setPosition(0.85, 0.18, -1.45);
		_back.setScale(2.36, 2.36, 2.36);
		_back.rotationX = -20;
		_back.rotationY = 35;
		_scene.addChild(_front);
		_scene.addChild(_back);
		_scene.onUpdate = animate;
		Hxmaker.setScene3D(_scene, _camera);

		_title = label("三维主场景直绘", 24, 18, 24, 0xf4f7fd);
		addChild(_title);
		_indicator = label("", 0, 26, 15, 0x55ddc7);
		addChild(_indicator);
		createBatchPanel();
		addChild(label("拖拽旋转 · 滚轮或双指缩放 · R 复位", 386, 26, 13, 0xc4d8e9));
		_hint = label(DEPTH_HINT, 24, 56, 15, 0xacc1df);
		addChild(_hint);

		// 两张独立纹理连续提交，可观察三维绘制后的多纹理批次。
		for (color in [0x44e6d4, 0xff9957]) {
			var bitmap:BitmapData = OpenFlBitmapData.fromSize(58, 5, false, color);
			var image:Image = new Image(bitmap);
			image.x = 24 + _swatches.length * 62;
			image.y = 87;
			_swatches.push(bitmap);
			addChild(image);
		}

		// 遮罩应将半透明横条准确截到白色刻度处，文字应始终覆盖模型。
		_overlay = new Box();
		var strip:Quad = new Quad(260, 30, 0x101a2e);
		strip.alpha = 0.68;
		strip.maskRect = new Rectangle(0, 0, 148, 30);
		_overlay.addChild(strip);
		var marker:Quad = new Quad(2, 30, 0xffffff);
		marker.x = 148;
		_overlay.addChild(marker);
		_overlay.addChild(label("二维遮罩与文字", 16, 4, 15, 0xffffff));
		addChild(_overlay);

		createQualityBox();
		applyQuality(false);
		_controls = new Box();
		var backdrop:Quad = new Quad(960, 98, 0x0b1424);
		backdrop.x = -24;
		backdrop.y = -10;
		backdrop.alpha = 0.91;
		backdrop.mouseEnabled = false;
		_controls.addChild(backdrop);
		addChild(_controls);
		_status = label("点击“读取统计”查看最近一次三维提交。", 0, 0, 14, 0xb5cde7);
		_controls.addChild(_status);
		button("暂停或继续", 0, toggleAnimation);
		button("切换动作", 130, swapOrder);
		button("切换蒙皮", 260, toggleScene);
		button("读取统计", 390, report);
		button("显示挂件", 520, toggleFilter);
		button("切换展示场景", 650, toggleGallery);
		button("旋转角色", 780, toggleProjection);
		_robots = new RobotGallery(function(message:String):Void {
			if (_mode == 2) _status.data = message;
			for (view in _scene.views) view.requestRender();
			_scene.requestRender();
		});
		if (SafeWeb.query("normal") == "on") _robots.setNormalMap(SampleIBL.normalTexture(), 0.20);
		_robots.applyStyle(SafeWeb.query("toon") == "on", SafeWeb.query("rim") == "on", SafeWeb.query("outline") == "on");
		_scene.addChild(_robots);
		_lighting = new LightingPanel(_scene);
		_lighting.x = 24;
		_lighting.y = 54;
		addChild(_lighting);
		if (SafeWeb.query("skin") == "cpu") _robots.toggleSkin();
		_orbit = new OrbitPreview(this, _scene, _camera);
		_orbit.allow = function(x:Float, y:Float):Bool {
			if (!_bound || y < 96 || y >= _controls.y - 10) return false;
			if (_qualityBox != null && x >= _qualityBox.x && x < _qualityBox.x + QUALITY_WIDTH && y >= _qualityBox.y && y < _qualityBox.y + 30) return false;
			return true;
		};
		_orbit.onClick = pickMesh;
		showMode();
		addEventListener(Event.RESIZE, placeOverlay);
		placeOverlay(null);
	}

	private function createQualityBox():Void {
		_qualityBox = new Box();
		_qualityBox.width = QUALITY_WIDTH;
		_qualityBox.height = 30;
		_qualityBox.mouseClickEnabled = true;
		_qualityBox.mouseChildren = false;
		_qualityBox.background = new Quad(QUALITY_WIDTH, 30, 0x1e344c);
		_qualityLabel = label("", 12, 6, 14, 0xffffff);
		_qualityBox.addChild(_qualityLabel);
		_qualityBox.addEventListener(MouseEvent.CLICK, onQualityClick);
		_qualityBox.addEventListener(TouchEvent.TOUCH_BEGIN, onQualityTouchBegin);
		_qualityBox.addEventListener(TouchEvent.TOUCH_MOVE, onQualityTouchMove);
		_qualityBox.addEventListener(TouchEvent.TOUCH_END, onQualityTouchEnd);
		addChild(_qualityBox);
	}

	private static function qualityTitle(value:String):String {
		return switch (value) {
			case "auto": "自动";
			case "low": "低";
			case "medium": "中";
			case "high": "高";
			default: "默认";
		};
	}

	private function applyQuality(notify:Bool = true):Void {
		var value:String = QUALITIES[_qualityIndex];
		_scene.quality = switch (value) {
			case "low": SceneQuality3D.low();
			case "medium": SceneQuality3D.medium();
			case "high": SceneQuality3D.high();
			case "auto": SceneQuality3D.auto();
			default: null;
		};
		_scene.requestRender();
		_shownQuality = -1;
		refreshQualityLabel();
		if (notify) {
			_status.data = switch (value) {
				case "low": "画质：低。关闭阴影、泛光与局部光源，材质与环境保持原值。";
				case "medium": "画质：中。阴影上限 512，局部光至多一盏，关闭泛光。";
				case "high": "画质：高。保留全部已开启的效果请求。";
				case "auto": "画质：自动。按设备能力快照保守选择，可点击继续切换。";
				default: "画质：默认。不额外限制，沿用原有行为。";
			};
		}
	}

	private function refreshQualityLabel():Void {
		var stats:RenderStats3D = _scene.stats;
		var hasDevice:Bool = stats.device != null;
		var effective:QualityTier3D = stats.effectiveQuality;
		if (_shownQuality == _qualityIndex && _shownDevice == hasDevice && _shownEffective == effective) return;
		_shownQuality = _qualityIndex;
		_shownDevice = hasDevice;
		_shownEffective = effective;
		_qualityLabel.data = hasDevice
			? "画质 " + qualityTitle(QUALITIES[_qualityIndex]) + " → " + qualityTitle(effective)
			: "画质 " + qualityTitle(QUALITIES[_qualityIndex]);
	}

	private function cycleQuality():Void {
		_qualityIndex = (_qualityIndex + 1) % QUALITIES.length;
		applyQuality();
	}

	private function onQualityClick(_:MouseEvent):Void {
		if (_lastQualityTouch >= 0 && haxe.Timer.stamp() - _lastQualityTouch < 0.5) return;
		cycleQuality();
	}

	private function onQualityTouchBegin(event:TouchEvent):Void {
		if (_qualityTouchId >= 0) return;
		_qualityTouchId = event.touchPointID;
		_qualityTouchX = event.stageX;
		_qualityTouchY = event.stageY;
	}

	private function onQualityTouchMove(event:TouchEvent):Void {
		if (event.touchPointID != _qualityTouchId) return;
		var dx:Float = event.stageX - _qualityTouchX, dy:Float = event.stageY - _qualityTouchY;
		if (dx * dx + dy * dy > 256) _qualityTouchId = -1;
	}

	private function onQualityTouchEnd(event:TouchEvent):Void {
		if (event.touchPointID != _qualityTouchId) return;
		_qualityTouchId = -1;
		_lastQualityTouch = haxe.Timer.stamp();
		cycleQuality();
	}

	private function createBatchPanel():Void {
		_batchPanel = new Box();
		addChild(_batchPanel);
		_batchStats = label("", 0, 0, 16, 0xf4f7fd);
		_batchPanel.addChild(_batchStats);
		var titles:Array<String> = ["关闭合批", "同材质", "多纹理"];
		for (i in 0..._batchModes.length) {
			var mode:BatchMode3D = _batchModes[i];
			var buttonBox:Box = new Box();
			buttonBox.x = 92 * i;
			buttonBox.y = 32;
			buttonBox.width = 88;
			buttonBox.height = 32;
			buttonBox.mouseClickEnabled = true;
			buttonBox.mouseChildren = false;
			var fill:Quad = new Quad(88, 32, 0x1e344c);
			_batchButtons.push(fill);
			buttonBox.background = fill;
			buttonBox.addChild(label(titles[i], i == 0 ? 13 : 21, 5, 15, 0xffffff));
			buttonBox.addEventListener(MouseEvent.CLICK, (_:MouseEvent) -> selectBatch(mode));
			_batchPanel.addChild(buttonBox);
		}
		selectBatch(_scene.batchMode);
	}

	private function selectBatch(mode:BatchMode3D):Void {
		_scene.batchMode = mode;
		for (i in 0..._batchButtons.length) _batchButtons[i].data = _batchModes[i] == mode ? 0x117971 : 0x1e344c;
	}

	private function animate(dt:Float):Void {
		if (_mode == 2) {
			var stats:RenderStats3D = _scene.stats;
			// 数值变化时才刷新标签，保持静态界面的批次缓存。
			if (_lastDraws != stats.drawCalls || _lastMeshes != stats.visibleMeshes || _lastShadow != stats.shadowDrawCalls || _lastMain != stats.mainDrawCalls || _lastCached != stats.shadowCached) {
				_lastCached = stats.shadowCached;
				_lastShadow = stats.shadowDrawCalls;
				_lastMain = stats.mainDrawCalls;
				_lastDraws = stats.drawCalls;
				_lastMeshes = stats.visibleMeshes;
				_batchStats.data = _scene.environment == null ? '3D 绘制  ${_lastMeshes} → ${_lastDraws} 次    节省 ${stats.savedDrawCalls} 次' :
					stats.outlineDrawCalls > 0 ? '主 ${_lastMain}  阴影 ${stats.shadowCached ? "复用" : Std.string(_lastShadow)}  描边 ${stats.outlineDrawCalls}  总计 ${_lastDraws}' :
					'主场景 ${_lastMain}   阴影 ${stats.shadowCached ? "复用" : Std.string(_lastShadow)}   合计 ${_lastDraws} 次';
			}
			var skin:String = stats.lastError != null ? "渲染暂停" : stats.gpuSkinnedMeshes > 0 ? "GPU 蒙皮" :
				stats.cpuSkinnedMeshes > 0 ? "CPU 蒙皮" : "";
			if (skin != _lastSkin) {
				_lastSkin = skin;
				_indicator.data = skin;
				if (stats.lastError != null) _status.data = stats.lastError;
			}
		}
		refreshQualityLabel();
		if (!_scene.autoRender) return;
		if (_mode == 2) {
			_lighting.updateSky(dt);
			_robots.animate(dt, _scene.particles);
			return;
		}
		if (_gallery != null && _gallery.visible) {
			_gallery.animate(dt);
			return;
		}
		_front.rotationY = (_front.rotationY + dt * 32) % 360;
		_back.rotationY = (_back.rotationY - dt * 21) % 360;
	}

	private function toggleGallery():Void {
		_mode = (_mode + 1) % 3;
		if (!_bound) {
			_bound = true;
			Hxmaker.setScene3D(_scene, _camera);
		}
		showMode();
	}

	private function showMode():Void {
		if (_mode == 1 && _gallery == null) {
			_gallery = new GeometryGallery();
			_scene.addChild(_gallery);
		}
		if (_gallery != null) _gallery.visible = _mode == 1;
		_robots.visible = _mode == 2;
		_lighting.show(_mode == 2);
		for (view in _scene.views) view.requestRender();
		_hint.visible = _mode != 2;
		_indicator.visible = _mode == 2;
		_batchPanel.visible = _mode == 2;
		_front.visible = _back.visible = _overlay.visible = _mode == 0;
		// 切换场景时重新取景，光照和材质开关保留用户视角。
		var floor:Bool = _scene.environment != null;
		_camera.fieldOfView = 45;
		_camera.orthographicHeight = 0;
		_camera.setPosition(0, floor ? 1.45 : 0, floor ? 7.5 : 6.5);
		_orbit.home(0, floor ? 0.08 : 0, 0, _mode == 2 ? -10 : -88);
		_captions[1].data = _mode == 2 ? "切换动作" : "交换提交顺序";
		_captions[2].data = _mode == 2 ? "切换蒙皮" : "解绑或恢复";
		_captions[4].data = _mode == 2 ? "切换挂件" : "切换标题描边";
		_captions[6].data = _mode == 2 ? "旋转角色" : "透视或正交";
		_title.data = ["三维主场景直绘", "几何体与拾取", "实时光照与阴影"][_mode];
		_hint.data = [DEPTH_HINT, "点击球体、方块或半透明平面。交换平面提交顺序，观察重叠区域的颜色。",
			"共用模型与贴图，独立播放动作。选中角色部件，或切换蒙皮方式比较画面。"][_mode];
		_status.data = _mode == 1 ? _gallery.select(null) : "点击“读取统计”查看最近一次三维提交。";
		_scene.requestRender();
	}

	private function toggleProjection():Void {
		if (_mode == 2) {
			_status.data = _robots.toggleTurn();
			return;
		}
		_orbit.setProjection(_camera.orthographicHeight == 0 ? 5.4 : 0);
		_status.data = _camera.orthographicHeight == 0 ? "透视投影" : "正交投影";
		_scene.requestRender();
	}

	private function pickMesh(x:Float, y:Float):Void {
		if (_mode == 0) return;
		var hit:hx.render3d.PickResult3D = _scene.pick(_camera, x, y, stageWidth, stageHeight);
		if (_mode == 2) _status.data = hit == null ? "未命中角色。" : '当前姿态命中  ${hit.mesh.name}    三角形  ${hit.triangle}';
		else _status.data = _gallery.select(hit);
		_scene.requestRender();
	}

	private function toggleAnimation():Void {
		_scene.autoRender = !_scene.autoRender;
		_status.data = _scene.autoRender ? "正在旋转" : "已暂停。点击暂停或继续可恢复动画。";
	}

	private function swapOrder():Void {
		if (_mode == 2) {
			_status.data = _robots.changeClip();
			_scene.requestRender();
			return;
		}
		if (_gallery != null && _gallery.visible) {
			_status.data = _gallery.swapSheets();
			_scene.requestRender();
			return;
		}
		var first:Mesh3D = _frontFirst ? _front : _back;
		_scene.removeChild(first);
		_scene.addChild(first);
		_frontFirst = !_frontFirst;
		_status.data = _frontFirst ? "先提交青色方块，再提交橙色方块。" : "先提交橙色方块，再提交青色方块。";
	}

	private function toggleScene():Void {
		if (_mode == 2) {
			_status.data = _robots.toggleSkin();
			_scene.requestRender();
			return;
		}
		_bound = !_bound;
		if (_bound) Hxmaker.setScene3D(_scene, _camera);
		else Hxmaker.setScene3D(null);
		_status.data = _bound ? "已重新挂接三维场景。" : "已释放三维设备资源，二维界面仍可操作。";
	}

	private function toggleFilter():Void {
		if (_mode == 2) {
			_status.data = _robots.toggleProps();
			_scene.requestRender();
			return;
		}
		_title.filters = _title.filters == null ? [new LabelStrokeFilter(2, 0x357ac7)] : null;
	}

	private function report():Void {
		var stats:RenderStats3D = _scene.stats;
		if (_scene.postProcess != null || _scene.views.length > 0) {
			var size:String = stats.postWidth == 0 ? "直绘" : stats.postWidth + "×" + stats.postHeight;
			_status.data = stats.lastError ?? stats.viewWarning ?? stats.effectWarning ??
				'主画面 ${size}    副视图 ${stats.viewCount} 路    副视图提交 ${stats.viewDrawCalls}    合成 ${stats.postDrawCalls}    额外目标 ${Math.round(stats.viewBytes / 1024)} KiB    总提交 ${stats.drawCalls}';
			return;
		}
		if (_mode == 2) {
			_status.data = stats.lastError != null ? stats.lastError :
				stats.effectWarning != null ? stats.effectWarning :
				'总计 ${stats.drawCalls}    主场景 ${stats.mainDrawCalls}    阴影 ${stats.shadowDrawCalls}${stats.shadowCached ? "（复用）" : ""}    天空 ${stats.skyDrawCalls}    粒子 ${stats.particleDrawCalls}    泛光 ${stats.bloomDrawCalls}    合批节省 ${stats.savedDrawCalls}    法线 ${stats.normalMappedMeshes}/${stats.normalRequestedMeshes}    IBL ${stats.iblMode}    缓冲 ${Math.round(stats.targetBytes / 1024)} KiB';
			return;
		}
		var summary:String = '帧 ${stats.frames}    绘制 ${stats.drawCalls}    三角形 ${stats.triangles}    顶点缓冲 ${stats.vertexBuffers}    深度 ${stats.depthBits} 位';
		summary += '    剔除 ${stats.culledMeshes}    透明 ${stats.transparentMeshes}';
		#if debug
		var engine:Engine = cast Hxmaker.engine;
		summary += '    二维重建 ${engine.batchBuilds2D} 次';
		#end
		_status.data = stats.lastError != null ? stats.lastError : summary;
	}

	private function placeOverlay(event:Event):Void {
		_indicator.x = 304;
		_batchPanel.x = stageWidth - 296;
		_batchPanel.y = 18;
		_overlay.x = Math.round((stageWidth - 150) / 2);
		_overlay.y = Math.round((stageHeight - 30) / 2);
		_controls.x = 24;
		_controls.y = stageHeight - 88;
		if (_qualityBox != null) {
			_qualityBox.x = stageWidth - QUALITY_WIDTH - 20;
			_qualityBox.y = 88;
		}
	}

	private function label(value:String, x:Float, y:Float, size:Int, color:Int):Label {
		var text:Label = new Label(value, new TextFormat(null, size, color));
		text.x = x;
		text.y = y;
		text.mouseEnabled = false;
		return text;
	}

	private function button(title:String, x:Float, action:Void->Void):Void {
		var box:Box = new Box();
		box.x = x;
		box.y = 30;
		box.width = 124;
		box.height = 36;
		box.background = new Quad(124, 36, 0x244568);
		box.mouseChildren = false;
		box.mouseClickEnabled = true;
		var caption:Label = label(title, 14, 7, 15, 0xffffff);
		_captions.push(caption);
		box.addChild(caption);
		box.addEventListener(MouseEvent.CLICK, (_:MouseEvent) -> action());
		_controls.addChild(box);
	}

	override public function dispose():Void {
		if (_orbit != null) _orbit.dispose();
		removeEventListener(Event.RESIZE, placeOverlay);
		if (_bound) Hxmaker.setScene3D(null);
		if (_robots != null) _robots.dispose();
		if (_scene != null) _scene.dispose();
		super.dispose();
		for (bitmap in _swatches) bitmap.dispose();
		_swatches.resize(0);
	}
}
