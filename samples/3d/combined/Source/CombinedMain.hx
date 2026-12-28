package;

import hx.core.HxmakerApplication;

/** 独立入口。宿主模式由 Start 初始化同一个引擎，避免创建两套舞台。 */
class CombinedMain extends HxmakerApplication {
	public function new() {
		super();
		#if host_ui
		new CombinedHost(this);
		#else
		init(CombinedStage, 960, 600);
		#end
	}
}

#if host_ui
private class CombinedHost extends zygame.core.Start {
	public function new(root:HxmakerApplication) {
		// 与 OpenFL 文档类顺序一致，Start 构造期间已需要读取所属窗口。
		root.addChild(this);
		super(960, 600);
		dispatchEvent(new openfl.events.Event(openfl.events.Event.ADDED_TO_STAGE));
	}

	override public function onInit():Void {
		super.onInit();
		hx.core.Hxmaker.engine.addToStage(new CombinedStage());
		var mark:zygame.components.ZQuad = new zygame.components.ZQuad(48, 6, 0xffbc57);
		mark.x = 12;
		mark.y = 66;
		mark.mouseEnabled = false;
		addChild(mark);
	}
}
#end
