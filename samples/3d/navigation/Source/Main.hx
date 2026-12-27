package;

import hx.core.HxmakerApplication;

/** 三维主场景与原有二维舞台共用窗口。 */
class Main extends HxmakerApplication {
	public function new() {
		super();
		init(GameStage, 0, 0);
	}
}
