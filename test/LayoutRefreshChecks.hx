package;

import hx.display.Box;
import hx.display.BoxContainer;
import hx.display.DisplayObject;
import hx.display.DisplayObjectContainer;
import hx.layout.AnchorLayout;
import hx.layout.AnchorLayoutData;
import hx.layout.Layout;

/**
 * 验证 1.1.1 的布局刷新顺序，同时确认保留的尺寸判等仍然有效。
 */
@:access(hx.display.DisplayObject)
@:access(hx.display.DisplayObjectContainer)
class LayoutRefreshChecks {
	static function check(value:Bool, message:String):Void {
		if (!value)
			throw message;
	}

	static function main():Void {
		var root:LayoutProbe = new LayoutProbe();
		var child:LayoutProbe = new LayoutProbe();
		var leaf:LayoutProbe = new LayoutProbe();
		root.width = 400;
		root.height = 300;
		root.layout = new AnchorLayout();
		child.layout = new AnchorLayout();
		child.layoutData = AnchorLayoutData.fill();
		leaf.layoutData = AnchorLayoutData.fill();
		root.addChild(child);
		child.addChild(leaf);

		root.__updateLayout();
		check(root.layouts == 1 && child.layouts == 1 && leaf.layouts == 1, "首次递归每个容器只布局一次");
		check(!root.__layoutDirty && child.__layoutDirty && leaf.__layoutDirty, "按需入口只消费当前容器的失效");

		root.__updateLayout();
		check(root.layouts == 1 && child.layouts == 1 && leaf.layouts == 1, "没有失效时不重复布局");

		root.width = 400;
		root.height = 300;
		root.__updateLayout();
		check(root.layouts == 1 && child.layouts == 1, "重复尺寸赋值不制造布局失效");

		root.width = 800;
		root.__updateLayout();
		check(child.width == 800 && leaf.width == 800, "祖先变宽后百分比布局生效");

		// 公开刷新仍强制刷新整棵子树，保持原有 updateLayout 语义
		root.updateLayout();
		check(root.layouts == 3 && child.layouts == 3 && leaf.layouts == 3, "公开 updateLayout 仍刷新整棵子树");

		// 子容器的脏标记由其自己的按需入口消费。
		child.__updateLayout();
		check(child.layouts == 4 && leaf.layouts == 4 && !child.__layoutDirty && leaf.__layoutDirty, "按需查询子容器会再次递归布局");
		leaf.__updateLayout();
		check(leaf.layouts == 5 && !leaf.__layoutDirty, "叶容器按需消费自己的失效");

		// 布局过程中新产生的失效可被同一次布局里的按需查询立即消费。
		var changing:LayoutProbe = new LayoutProbe();
		var invalidating:InvalidatingLayout = new InvalidatingLayout();
		changing.width = 100;
		changing.layout = invalidating;
		changing.__updateLayout();
		check(invalidating.calls == 2 && !changing.__layoutDirty, "重入查询立即消费布局期间新增的失效");
		changing.__updateLayout();
		check(invalidating.calls == 2, "已消费的失效不再触发后续布局");

		// 旧版按需入口不在异常后自动恢复失效，调用方可显式重试。
		var failing:LayoutProbe = new LayoutProbe();
		failing.width = 100;
		var failingLayout:FailingLayout = new FailingLayout();
		failing.layout = failingLayout;
		var failed:Bool = false;
		try {
			failing.__updateLayout();
		} catch (error:Dynamic) {
			failed = true;
		}
		check(failed && !failing.__layoutDirty, "异常后不自动恢复已消费的失效");
		failing.__updateLayout();
		check(failingLayout.calls == 1, "未重新失效时不重试");
		failing.invalidateLayout();
		failing.__updateLayout();
		check(failingLayout.calls == 2 && !failing.__layoutDirty, "显式失效后允许重新布局");

		// BoxContainer 委托公开更新，内部 box 的失效留给自己的按需入口。
		var container:BoxContainer = new BoxContainer();
		container.width = 120;
		container.height = 80;
		container.layout = new AnchorLayout();
		var inside:LayoutProbe = new LayoutProbe();
		inside.layoutData = AnchorLayoutData.fill();
		container.addChild(inside);
		container.__updateLayout();
		check(inside.width == 120, "BoxContainer 内部布局生效");
		check(container.box.__layoutDirty, "BoxContainer 的公开更新不消费内部 box 的失效");
		container.box.__updateLayout();
		check(!container.box.__layoutDirty, "内部 box 的按需入口消费自己的失效");

		trace("1.1.1 布局刷新兼容检查完成");
	}
}

/** 统计 updateLayout 实际执行次数。 */
private class LayoutProbe extends Box {
	public var layouts:Int = 0;

	override public function updateLayout():Void {
		layouts++;
		super.updateLayout();
	}
}

/** 布局期间修改父容器尺寸并模拟坐标查询重入。 */
private class InvalidatingLayout extends Layout {
	public var calls:Int = 0;

	override public function update(children:Array<DisplayObject>):Void {
		calls++;
		if (calls == 1) {
			parent.width += 1;
			@:privateAccess cast(parent, DisplayObjectContainer).__updateLayout();
		}
	}
}

/** 首次布局抛异常，用于验证显式重试。 */
private class FailingLayout extends Layout {
	public var calls:Int = 0;

	override public function update(children:Array<DisplayObject>):Void {
		calls++;
		if (calls == 1)
			throw "模拟布局异常";
	}
}
