package hx.display3d;

import hx.render3d.RenderStats3D;

/** 独立于二维布局和 GPU 的三维世界。场景解绑后仍可重新使用。 */
class Scene3D {
	public var root(default, null):Node3D = new Node3D();

	/** 关闭后，改变场景内容时调用 requestRender。二维重绘仍会重画主场景。 */
	public var autoRender:Bool = true;
	public var stats(default, null):RenderStats3D = new RenderStats3D();

	/** 每次引擎更新调用一次，时间单位为秒。 */
	public var onUpdate:Float->Void;

	public var isDisposed(default, null):Bool = false;
	@:noCompletion public var renderVersion(default, null):Int = 0;

	public function new() {
		root._isRoot = true;
	}

	public function addChild(child:Node3D):Node3D {
		if (isDisposed) throw "三维场景已经释放";
		root.addChild(child);
		requestRender();
		return child;
	}

	public function removeChild(child:Node3D):Node3D {
		requestRender();
		return root.removeChild(child);
	}

	/** 请求下一次引擎更新时重绘，不使二维舞台置脏。 */
	public inline function requestRender():Void {
		renderVersion++;
	}

	/** 引擎在下一次更新时自动解绑已释放的场景。 */
	public function dispose():Void {
		if (isDisposed) return;
		isDisposed = true;
		onUpdate = null;
		root.removeChildren();
	}
}
