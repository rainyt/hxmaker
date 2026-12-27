package hx.display3d;

import haxe.ds.ReadOnlyArray;
import hx.geom.Ray3D;
import hx.render3d.PickResult3D;
import hx.render3d.Raycaster3D;
import hx.render3d.RenderStats3D;
import hx.render3d.GpuCachePolicy3D;
import hx.render3d.BatchMode3D;
import hx.render3d.SceneQuality3D;
import hx.light.ReflectionProbe3D;
import hx.render3d.CameraView3D;
import hx.render3d.PostProcess3D;

/** 独立于二维布局和 GPU 的三维世界。场景解绑后仍可重新使用。 */
class Scene3D {
	public var root(default, null):Node3D = new Node3D();

	/** 关闭后，改变场景内容时调用 requestRender。二维重绘仍会重画主场景。 */
	public var autoRender:Bool = true;

	/** 默认沿用原有可见性回收逻辑。设置后按实际使用帧和统一预算管理闲置资源。 */
	public var gpuCache(default, set):GpuCachePolicy3D;

	private function set_gpuCache(value:GpuCachePolicy3D):GpuCachePolicy3D {
		if (gpuCache != value) requestRender();
		return gpuCache = value;
	}
	/** 默认复用索引。关闭时仅在上传阶段展开顶点，供兼容性和性能对照。 */
	public var useIndices(default, set):Bool = true;

	private function set_useIndices(value:Bool):Bool {
		if (useIndices != value) requestRender();
		return useIndices = value;
	}

	/** 留空时沿用无光照直绘，不创建灯光、天空或阴影资源。 */
	public var environment(default, set):hx.light.Environment3D;

	private function set_environment(value:hx.light.Environment3D):hx.light.Environment3D {
		if (value != environment) requestRender();
		return environment = value;
	}

	/** 多个面片组共用的风场。为空时不执行风动计算。 */
	public var wind:hx.effect3d.Wind3D;

	/** 可选的世界空间粒子和拖尾。未绑定时不创建动态缓冲。 */
	public var particles:hx.effect3d.ParticleSystem3D;

	/**
	 * 可选画质上限。默认 null 完全沿用原有行为，只限制调用方已开启的效果，不修改环境、灯光、材质或模型。
	 * 替换配置会请求重绘；直接修改现有配置字段时手动重绘场景需调用 requestRender。
	 */
	public var quality(default, set):SceneQuality3D;

	private function set_quality(value:SceneQuality3D):SceneQuality3D {
		if (quality != value) requestRender();
		return quality = value;
	}

	/** 为 null 或参数全部中性时，主画面直接绘制到舞台。 */
	public var postProcess(default, set):PostProcess3D;
	/** 按注册顺序刷新并合成。通过 addView 和 removeView 管理写入权。 */
	public var views(get, never):ReadOnlyArray<CameraView3D>;
	private var _views:Array<CameraView3D> = [];
	@:noCompletion public var viewVersion(default, null):Int = 0;
	@:noCompletion public var enabledViews(default, null):Int = 0;

	/** 在注册、注销和开关时更新，避免每帧为关闭的副视图准备队列和设备资源。 */
	@:allow(hx.render3d.CameraView3D)
	private function changeViews(delta:Int):Void {
		enabledViews += delta;
		viewVersion++;
		requestRender();
	}

	private inline function get_views():ReadOnlyArray<CameraView3D> return _views;

	private function set_postProcess(value:PostProcess3D):PostProcess3D {
		if (postProcess != value) requestRender();
		return postProcess = value;
	}

	public function addView(view:CameraView3D):CameraView3D {
		if (isDisposed || view == null || view.target.disposed) throw "无法添加无效视图";
		if (view._scene == this) return view;
		if (view.target._writer != null) throw "每张渲染纹理只能有一个写入视图";
		view.target.invalidate();
		view._scene = this;
		view.target._writer = view;
		_views.push(view);
		changeViews(view.enabled ? 1 : 0);
		return view;
	}

	public function removeView(view:CameraView3D):Bool {
		if (!_views.remove(view)) return false;
		view.target._writer = null;
		view._scene = null;
		changeViews(view.enabled ? -1 : 0);
		return true;
	}

	public var stats(default, null):RenderStats3D = new RenderStats3D();
	/** 可选的局部反射探针列表，按位置为未显式绑定材质的网格选择；只做静态预滤，不逐帧捕获。 */
	public var reflectionProbes(default, null):Array<ReflectionProbe3D> = [];
	public var probeVersion(default, null):Int = 0;
	/** 仅影响兼容的不透明蒙皮部件。切换后会请求重绘。 */
	public var batchMode(default, set):BatchMode3D = MULTI_TEXTURE;

	private function set_batchMode(value:BatchMode3D):BatchMode3D {
		if (batchMode != value) requestRender();
		return batchMode = value;
	}

	/** 每次引擎更新调用一次，时间单位为秒。 */
	public var onUpdate:Float->Void;

	public var isDisposed(default, null):Bool = false;
	@:noCompletion public var renderVersion(default, null):Int = 0;
	private var _raycaster:Raycaster3D;

	public function new() {
		root._isRoot = true;
	}


	/** 注册探针；重复添加不会产生副本，变更后请求重绘。 */
	public function addReflectionProbe(probe:ReflectionProbe3D):ReflectionProbe3D {
		if (isDisposed) throw "三维场景已经释放";
		if (probe != null && reflectionProbes.indexOf(probe) < 0) {
			reflectionProbes.push(probe);
			probeVersion++;
			requestRender();
		}
		return probe;
	}

	public function removeReflectionProbe(probe:ReflectionProbe3D):Bool {
		if (probe == null) return false;
		var removed:Bool = reflectionProbes.remove(probe);
		if (removed) {
			probeVersion++;
			requestRender();
		}
		return removed;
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

	/** 使用逻辑舞台坐标拾取。二维界面的命中优先级由调用方决定。 */
	public function pick(camera:Camera3D, stageX:Float, stageY:Float, width:Float, height:Float):PickResult3D {
		if (isDisposed || !(stageX >= 0 && stageX < width && stageY >= 0 && stageY < height)) return null;
		return raycast(camera.screenRay(stageX, stageY, width, height));
	}

	/** 返回射线范围内最近的可拾取三角形，无命中时返回空。 */
	public function raycast(ray:Ray3D):PickResult3D {
		if (isDisposed) return null;
		if (_raycaster == null) _raycaster = new Raycaster3D();
		return _raycaster.intersect(root, ray);
	}

	/** 引擎在下一次更新时自动解绑已释放的场景。 */
	public function dispose():Void {
		if (isDisposed) return;
		isDisposed = true;
		onUpdate = null;
		#if hxmaker_3d_profile
		stats.profile.onFrame = null;
		#end
		for (view in _views) {
			view.target._writer = null;
			view._scene = null;
		}
		_views.resize(0);
		enabledViews = 0;
		viewVersion++;
		postProcess = null;
		wind = null;
		particles = null;
		environment = null;
		reflectionProbes.resize(0);
		probeVersion++;
		_raycaster = null;
		root.removeChildren();
	}
}
