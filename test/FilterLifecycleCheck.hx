package;

import hx.core.Engine;
import hx.core.Hxmaker;
import hx.core.OpenFlBitmapData;
import hx.core.Render;
import hx.display.BitmapData;
import hx.display.BlendMode;
import hx.display.DisplayObject;
import hx.display.Label;
import hx.display.Sprite;
import hx.filters.*;
import hx.geom.Matrix;
import hx.geom.Rectangle;

@:access(hx.core.Engine)
@:access(hx.core.Hxmaker)
@:access(hx.core.Render)
@:access(hx.display.DisplayObject)
@:access(hx.display.Label)
@:access(hx.filters.BloomFilter)
@:access(hx.filters.GeryFilter)
@:access(hx.filters.LayerFilter)
@:access(hx.filters.LabelStrokeFilter)
@:access(hx.filters.RenderFilter)
@:access(hx.filters.StageBitmapData)
@:access(hx.filters.StrokeFilter)
class FilterLifecycleCheck {
	static function check(value:Bool, message:String):Void {
		if (!value)
			throw message;
	}

	static function checkAttachments():Void {
		var display = new Sprite();
		var retained = new CountingFilter();
		var removed = new CountingFilter();
		display.filters = [retained, removed, removed];
		display.filters = [retained];
		check(removed.disposals == 1 && retained.disposals == 0, "替换只销毁被移除的滤镜，同一实例只销毁一次");
		display.blendMode = ADD;
		var blend:AddFilter = cast @:privateAccess display.__blendFilter;
		var target = blend.displayImage.data.data;
		display.blendMode = NORMAL;
		check(blend.render == null && target.getWidth() == 0, "切换混合模式应释放旧目标");
		display.dispose();
		display.dispose();
		check(display.filters == null && retained.disposals == 1, "显示对象销毁只释放剩余滤镜一次");

		var label = new Label();
		label.stroke();
		var stroke = label.__filter;
		stroke.output.data = FilterBitmap.resize(null, 32, 16);
		var bitmap = stroke.output.data.data;
		stroke.__dirty = false;
		label.color = 0xff0000;
		check(stroke.__dirty, "文字颜色变化应使描边缓存失效");
		stroke.__dirty = false;
		label.setRangeTextFormat(new hx.display.TextFormat(), 0, 1);
		check(stroke.__dirty, "分段格式变化应使描边缓存失效");
		label.stroke(0xff0000, 2);
		check(label.__filter != stroke && bitmap.getWidth() == 0, "重复设置描边应释放旧滤镜");
		var replacement = label.__filter;
		replacement.output.data = FilterBitmap.resize(null, 32, 16);
		var replacementBitmap = replacement.output.data.data;
		label.filters = null;
		check(label.__filter == null && replacementBitmap.getWidth() == 0, "清除列表时应同时释放描边并断开 Label 引用");
	}

	static function checkXmlStrokeColor():Void {
		var manager = hx.ui.UIManager.getInstance();
		var label = new Label();
		var xml = Xml.parse('<Label stroke="3"/>').firstElement();
		manager.applyAttributes(label, xml, null);
		check(label.__filter.color == 0 && label.__filter.radius == 3, "未设置描边颜色时沿用黑色与 XML 描边宽度");
		for (value in ["0x123abc", "1194684", " #123ABC "]) {
			xml.set("strokeColor", value);
			manager.applyAttributes(label, xml, null);
			check(label.__filter.color == 0x123abc, "应解析 XML 描边颜色：" + value);
		}
		for (value in ["", "invalid", "0x123abcX", "16777216"]) {
			xml.set("strokeColor", value);
			manager.applyAttributes(label, xml, null);
			check(label.__filter.color == 0, "无效描边颜色应回退到黑色：" + value);
		}
		label.dispose();
	}

	static function checkLocalFilters():Void {
		var display = new FixedBounds();
		var stroke = new StrokeFilter(1);
		var input = new RecordedBitmap(24, 14);
		var output = new RecordedBitmap(24, 14);
		stroke.ready.data = BitmapData.formData(input);
		stroke.image.data = BitmapData.formData(output);
		stroke.update(display, 0);
		stroke.invalidate();
		stroke.update(display, 0);
		check(input.events.join(",") == "clear,draw,clear,draw", "复用描边输入时先清空再画字");
		check(output.events.join(",") == "clear,draw,draw,clear,draw,draw", "同尺寸重建应复用并清空描边输出");
		display.bounds.width = 0;
		stroke.invalidate();
		stroke.update(display, 0);
		stroke.dispose();
		check(stroke.render == null && input.disposals == 1 && output.disposals == 1, "空文本应释放两张位图，不保留旧输出");

		var labelStroke = new LabelStrokeFilter(1, 0);
		var labelInput = new RecordedBitmap(25, 15);
		var labelOutput = new RecordedBitmap(25, 15);
		labelStroke.source.data = BitmapData.formData(labelInput);
		labelStroke.output.data = BitmapData.formData(labelOutput);
		display.bounds.setTo(3, 4, 20.5, 10.25);
		labelStroke.update(display, 0);
		check(labelStroke.translateX == 1 && labelStroke.translateY == 2, "增加留白不应移动字面");
		labelStroke.update(display, 0);
		check(labelOutput.events.join(",") == "clear,draw", "静态描边应复用输出，不重复绘制");
		labelStroke.invalidate();
		labelStroke.update(display, 0);
		check(labelInput.events.join(",") == "clear,draw,clear,draw", "重建时应清空并复用原字缓存");
		check(labelOutput.events.join(",") == "clear,draw,clear,draw", "重建时只需一遍滤镜合成");
		display.bounds.width = 0;
		labelStroke.invalidate();
		labelStroke.update(display, 0);
		labelStroke.dispose();
		check(labelStroke.render == null && labelInput.disposals == 1 && labelOutput.disposals == 1, "新滤镜清空后应释放两张缓存");

		var gray = new GeryFilter();
		display.bounds.setTo(0, 0, 20, 10);
		var grayInput = new RecordedBitmap(20, 10);
		var grayOutput = new RecordedBitmap(20, 10);
		gray.input.data = BitmapData.formData(grayInput);
		gray.image.data = BitmapData.formData(grayOutput);
		gray.update(display, 0);
		gray.invalidate();
		gray.update(display, 0);
		check(grayInput.events.join(",") == "clear,draw,clear,draw" && grayOutput.events.join(",") == "clear,draw,clear,draw", "灰度应复用两张位图");
		gray.dispose();
		gray.dispose();
		check(grayInput.disposals == 1 && grayOutput.disposals == 1, "灰度两张自有位图应各释放一次");
	}

	static function checkLabelStrokeScale(engine:Engine):Void {
		var renderer = new Render();
		engine.renderer = renderer;
		// 模拟 OpenFL 已经包含 DPI 的舞台变换，无需创建真实窗口。
		var target = Type.createEmptyInstance(openfl.display.Stage);
		@:privateAccess renderer.stage.stage = target;
		var displayMatrix = new openfl.geom.Matrix(2, 0, 0, 2);
		@:privateAccess target.__displayMatrix = displayMatrix;
		check(renderer.updateLabelFilterScale() && renderer.__labelFilterScale == 2, "窗口倍率应由实际舞台矩阵提供");
		check(!renderer.updateLabelFilterScale(), "倍率不变不应要求主舞台重绘");

		var display = new FixedBounds();
		display.bounds.setTo(3, 4, 20.5, 10.25);
		var world = new Matrix(0, 2, -3, 0, 40, 50);
		display.__worldTransform.copyFrom(world);
		display.__worldAlpha = 0.5;
		var filter = new LabelStrokeFilter(1, 0);
		var input = new RecordedBitmap(47, 27);
		var output = new RecordedBitmap(47, 27);
		filter.source.data = BitmapData.formData(input);
		filter.output.data = BitmapData.formData(output);
		filter.update(display, 0);
		check(filter.cacheScale == 2 && input.drawMatrix.a == 2 && input.drawMatrix.d == 2, "2× 应从字形源重新绘制而不是拉伸滤镜结果");
		check(input.drawMatrix.tx == -3 && input.drawMatrix.ty == -5, "2× 绘制矩阵的平移应与纹素留白一致");
		check(LabelStrokeFilter.shader.data.strokeRadius.value[0] == 2, "1 逻辑像素的描边在 2× 下应为 2 个纹素");
		var result = filter.output.__worldTransform;
		check(result.a == 0 && result.b == 1 && result.c == -1.5 && result.d == 0, "输出应以逆倍率贴回并保留原旋转、缩放");
		check(result.tx == 32.5 && result.ty == 53 && filter.output.__worldAlpha == 0.5, "输出偏移应跟随世界变换，并保留透明度");
		filter.update(display, 0);
		check(output.events.join(",") == "clear,draw", "2× 静态文字仍应复用输出");

		displayMatrix.a = displayMatrix.d = 1.5;
		check(renderer.updateLabelFilterScale(), "分数倍率变化应该触发重绘");
		var fractionalInput = new RecordedBitmap(37, 22);
		var fractionalOutput = new RecordedBitmap(37, 22);
		filter.source.data.dispose();
		filter.output.data.dispose();
		filter.source.data = BitmapData.formData(fractionalInput);
		filter.output.data = BitmapData.formData(fractionalOutput);
		filter.update(display, 0);
		check(fractionalInput.drawMatrix.a == 1.5 && LabelStrokeFilter.shader.data.strokeRadius.value[0] == 1.5,
			"即使对象未置脏，倍率变化也应重建缓存并保留分数描边半径");
		filter.dispose();

		renderer.stage.scaleX = renderer.stage.scaleY = 2;
		check(renderer.updateLabelFilterScale() && renderer.__labelFilterScale == 3, "直接输出应计入设计分辨率适配");
		renderer.cacheAsBitmap = true;
		check(renderer.updateLabelFilterScale() && renderer.__labelFilterScale == 2, "高清整屏缓存应按实际 2× 目标绘制");
		renderer.highDpi = false;
		check(renderer.updateLabelFilterScale() && renderer.__labelFilterScale == 1, "普通整屏缓存不需要超采样");
		renderer.cacheAsBitmap = false;
		engine.renderer = null;
	}

	static function checkStageFilters(engine:Engine):Void {
		var add = new AddFilter();
		var screen = new ScreenFilter();
		var blur = new BlurFilter(1, 1);
		var bloom = new BloomFilter();
		var layer = new LayerFilter();
		layer.__alphaImage = new hx.display.Image(FilterBitmap.resizeToStage(null));
		layer.__eraseImage = new hx.display.Image(FilterBitmap.resizeToStage(null));
		var filters:Array<RenderFilter> = [add, screen, blur, bloom, layer];
		var targets = [add.displayImage.data, screen.displayImage.data, blur.bitmapData, blur.blurImage.data, bloom.__thresholdImage.data,
			bloom.__bloomImage.data, layer.__alphaImage.data, layer.__eraseImage.data];
		var initial = targets.map(target -> target.data);
		for (filter in filters)
			filter.updateStageSize();
		for (index => target in targets)
			check(target.data == initial[index], "舞台尺寸不变时不重新分配位图");

		var gpuDisposals = 0;
		var root:openfl.display.BitmapData = initial[0].getTexture();
		@:privateAccess root.__texture = cast {dispose: () -> gpuDisposals++};
		engine.____stageWidth = 80;
		for (filter in filters)
			filter.updateStageSize();
		for (index => target in targets)
			check(target.width == 80 && initial[index].getWidth() == 0, "舞台尺寸变化应释放旧目标并替换");
		check(gpuDisposals == 1, "应显式销毁独占的硬件纹理");
		for (filter in filters) {
			filter.dispose();
			filter.dispose();
		}
		for (target in targets)
			check(target.data == null, "所有自有位图都应在销毁时清空");
	}

	static function checkPool():Void {
		var cached = new RecordedBitmap(64, 48);
		var temporary = new RecordedBitmap(64, 48);
		StageBitmapData.__pool = [cached, temporary];
		StageBitmapData.__cacheSize = 1;
		var filter = new StageBitmapRenderFilter();
		filter.bitmapData.clear();
		check(filter.bitmapData.data == cached, "池滤镜从池中借用纹理");
		filter.dispose();
		check(cached.disposals == 0, "滤镜销毁不得释放池纹理");
		StageBitmapData.update(7);
		check(temporary.disposals == 0, "不重绘时保留池目标");
		StageBitmapData.resetPool();
		StageBitmapData.update(7);
		check(temporary.disposals == 1 && cached.disposals == 0 && StageBitmapData.counts == 1, "空闲回收保留预缓存容量");
		StageBitmapData.disposeAll(true);
		check(cached.disposals == 1 && StageBitmapData.counts == 0, "强制清理释放预缓存以及所有池槽位");
	}

	static function main():Void {
		// 生命周期检查不提交 GPU 绘制；只提供着色器构造时读取的纹理单元上限。
		@:privateAccess lime.graphics.opengl.GL.context = cast {getParameter: (_:Int) -> 16};
		var engine = new Engine();
		engine.____stageWidth = 64;
		engine.____stageHeight = 48;
		Hxmaker.__engine = engine;
		checkAttachments();
		checkXmlStrokeColor();
		checkLocalFilters();
		checkLabelStrokeScale(engine);
		checkStageFilters(engine);
		checkPool();
		trace("滤镜生命周期回归检查完成");
	}
}

private class CountingFilter extends RenderFilter {
	public var disposals(default, null) = 0;

	override public function dispose():Void {
		disposals++;
		super.dispose();
	}
}

private class FixedBounds extends DisplayObject {
	public var bounds = new Rectangle(0, 0, 20, 10);

	override public function getBounds(targetCoordinateSpace:DisplayObject = null):Rectangle {
		return bounds;
	}
}

private class RecordedBitmap extends OpenFlBitmapData {
	public var disposals(default, null) = 0;
	public var events(default, null):Array<String> = [];
	public var drawMatrix(default, null):Matrix;

	public function new(width:Int, height:Int) {
		super(new openfl.display.BitmapData(width, height, true, 0));
	}

	override public function clear(?rect:Rectangle):Void {
		events.push("clear");
	}

	override public function draw(source:DisplayObject, matrix:Matrix, ?blendMode:BlendMode, updateTransform:Bool = true):Void {
		drawMatrix = matrix.clone();
		events.push("draw");
	}

	override public function dispose():Void {
		disposals++;
		super.dispose();
	}
}
