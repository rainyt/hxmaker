package hx.material3d;

import hx.render3d.CameraView3D;

/** 由场景副相机写入的颜色纹理，UV 原点在左下。CPU 不保留整张像素副本。 */
class RenderTexture3D extends Texture3D {
	@:allow(hx.display3d.Scene3D)
	private var _writer:CameraView3D;
	public var disposed(default, null):Bool = false;
	public var revision(default, null):Int = 1;

	public function new(width:Int, height:Int) {
		super(width, height, null);
	}

	public function resize(w:Int, h:Int):Void {
		if (disposed || w <= 0 || h <= 0) throw "渲染纹理已释放或尺寸无效";
		if (width == w && height == h) return;
		setTargetSize(w, h);
		invalidate();
	}

	/** 即使场景关闭自动重绘，也会在下一次提交时刷新该目标。 */
	public function invalidate():Void {
		revision++;
		if (_writer != null) _writer._scene.requestRender();
	}

	/** 注销写入视图，下一帧或解绑时由后端释放显存。 */
	public function dispose():Void {
		if (disposed) return;
		disposed = true;
		if (_writer != null) _writer._scene.removeView(_writer);
	}
}
