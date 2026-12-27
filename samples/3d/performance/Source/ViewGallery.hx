package;

import hx.display3d.Camera3D;
import hx.display3d.Mesh3D;
import hx.display3d.Node3D;
import hx.display3d.Scene3D;
import hx.geom.Rectangle;
import hx.geom.Vector3D;
import hx.geometry3d.Geometry3D;
import hx.material3d.RenderTexture3D;
import hx.render3d.CameraView3D;
import hx.render3d.PostProcess3D;

/** 展台右侧的屏幕只拍摄角色，左上角的俯视窗口拍摄整个展台。两台相机共享同一帧姿态。 */
class ViewGallery {
	private var _scene:Scene3D;
	private var _portrait:CameraView3D;
	private var _inset:CameraView3D;
	private var _screen:Mesh3D;
	private var _post:PostProcess3D = new PostProcess3D();

	public function new(scene:Scene3D, actor:Node3D, settings:SampleViews) {
		_scene = scene;
		var camera:Camera3D = new Camera3D();
		camera.fieldOfView = 32;
		camera.setPosition(-1.1, 2.6, 2.85);
		camera.lookAt(new Vector3D(0, 2.18, 0));
		_portrait = new CameraView3D(camera, new RenderTexture3D(320, 180));
		_portrait.root = actor;
		_portrait.sky = false;
		_portrait.clearColor = 0x164361;
		_inset = settings.inset(0.9, new Rectangle(0.025, 0.045, 0.26, 0.26));

		var frame:Mesh3D = new Mesh3D(Geometry3D.box(2.36, 1.38, 0.09), 0x213853);
		frame.setPosition(2.92, 2.40, -0.85);
		frame.rotationY = -16;
		frame.castShadow = false;
		// 渲染纹理从左下角开始采样，翻转普通平面的 V 轴。
		_screen = new Mesh3D(Geometry3D.plane(2.24, 1.26));
		_screen.scaleY = -1;
		// 为使用 16 位深度的设备和俯视窗口留出间隔，避免与外框表面重叠。
		_screen.z = 0.08;
		_screen.material.lit = false;
		_screen.material.receiveShadow = false;
		_screen.castShadow = false;
		frame.addChild(_screen);
		scene.addChild(frame);
		// 固定注册顺序，俯视相机可看到本帧已经刷新的屏幕。
		scene.addView(_portrait);
		scene.addView(_inset);
		apply(settings);
	}

	public function apply(settings:SampleViews):Void {
		_portrait.enabled = settings.mode == "texture" || settings.mode == "both";
		_inset.enabled = settings.mode == "inset" || settings.mode == "both";
		_screen.material.texture = _portrait.enabled ? _portrait.target : null;
		_screen.color = _portrait.enabled ? 0xffffff : 0x0b1b2b;
		for (view in _scene.views) {
			view.target.resize(settings.width, Std.int(settings.width * 9 / 16));
			if (view.interval != settings.interval) {
				view.interval = settings.interval;
				view.requestRender();
			}
		}
		_scene.postProcess = settings.process(_post);
		_scene.requestRender();
	}

	public function dispose():Void {
		_portrait.target.dispose();
		_inset.target.dispose();
		_scene.postProcess = null;
	}
}
