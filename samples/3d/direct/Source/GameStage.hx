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
import hx.render3d.RenderStats3D;

/** 两个模型共用一份几何，近处的青色方块先提交。 */
class GameStage extends Stage {
	private var _scene:Scene3D;
	private var _camera:Camera3D;
	private var _front:Mesh3D;
	private var _back:Mesh3D;
	private var _bound:Bool = true;
	private var _frontFirst:Bool = true;
	private var _status:Label;
	private var _title:Label;
	private var _swatches:Array<BitmapData> = [];
	private var _controls:Box;
	private var _overlay:Box;

	override public function onStageInit():Void {
		super.onStageInit();
		_scene = new Scene3D();
		_camera = new Camera3D();
		_camera.z = 6.5;
		_camera.fieldOfView = 45;
		_scene.addChild(_camera);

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
		addChild(label("青色方块在前，橙色方块在后。暂停后交换提交顺序，遮挡关系应保持不变。", 24, 56, 15, 0xacc1df));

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

		_controls = new Box();
		addChild(_controls);
		_status = label("点击“读取统计”查看最近一次三维提交。", 0, 0, 14, 0xb5cde7);
		_controls.addChild(_status);
		button("暂停或继续", 0, toggleAnimation);
		button("交换提交顺序", 136, swapOrder);
		button("解绑或恢复", 272, toggleScene);
		button("读取统计", 408, report);
		button("切换标题描边", 544, toggleFilter);
		addEventListener(Event.RESIZE, placeOverlay);
		placeOverlay(null);
	}

	private function animate(dt:Float):Void {
		if (!_scene.autoRender) return;
		_front.rotationY = (_front.rotationY + dt * 32) % 360;
		_back.rotationY = (_back.rotationY - dt * 21) % 360;
	}

	private function toggleAnimation():Void {
		_scene.autoRender = !_scene.autoRender;
		_status.data = _scene.autoRender ? "正在旋转" : "已暂停。可以交换提交顺序观察深度遮挡。";
	}

	private function swapOrder():Void {
		var first:Mesh3D = _frontFirst ? _front : _back;
		_scene.removeChild(first);
		_scene.addChild(first);
		_frontFirst = !_frontFirst;
		_status.data = _frontFirst ? "先提交青色方块，再提交橙色方块。" : "先提交橙色方块，再提交青色方块。";
	}

	private function toggleScene():Void {
		_bound = !_bound;
		if (_bound) Hxmaker.setScene3D(_scene, _camera);
		else Hxmaker.setScene3D(null);
		_status.data = _bound ? "已重新挂接三维场景。" : "已释放三维设备资源，二维界面仍可操作。";
	}

	private function toggleFilter():Void {
		_title.filters = _title.filters == null ? [new LabelStrokeFilter(2, 0x357ac7)] : null;
	}

	private function report():Void {
		var stats:RenderStats3D = _scene.stats;
		var summary:String = '累计提交 ${stats.frames} 帧    绘制 ${stats.drawCalls} 次    三角形 ${stats.triangles}    顶点缓冲 ${stats.vertexBuffers}    深度 ${stats.depthBits} 位';
		#if debug
		var engine:Engine = cast Hxmaker.engine;
		summary += '    二维重建 ${engine.batchBuilds2D} 次';
		#end
		_status.data = stats.lastError != null ? stats.lastError : summary;
	}

	private function placeOverlay(event:Event):Void {
		_overlay.x = Math.round((stageWidth - 150) / 2);
		_overlay.y = Math.round((stageHeight - 30) / 2);
		_controls.x = 24;
		_controls.y = stageHeight - 88;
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
		box.addChild(label(title, 14, 7, 15, 0xffffff));
		box.addEventListener(MouseEvent.CLICK, (_:MouseEvent) -> action());
		_controls.addChild(box);
	}

	override public function dispose():Void {
		removeEventListener(Event.RESIZE, placeOverlay);
		if (_bound) Hxmaker.setScene3D(null);
		if (_scene != null) _scene.dispose();
		super.dispose();
		for (bitmap in _swatches) bitmap.dispose();
		_swatches.resize(0);
	}
}
