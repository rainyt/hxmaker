package hx.light;

import hx.geom.Vector3D;
import hx.material3d.CubeTexture3D;

/**
 * 局部反射探针。调用方提供六面环境贴图并显式 bake() 预滤；
 * 不执行逐帧六面场景捕获。范围以中心和半尺寸描述，着色器按盒体做反射投影修正，
 * 范围边缘平滑淡出到原半球环境；场景可按位置选择，也可通过材质显式绑定。
 */
class ReflectionProbe3D {
	private static var _nextId:Int = 1;
	/** 后端仅保存编号，避免着色器缓存长期持有场景探针和图集。 */
	@:noCompletion public var id(default, null):Int = _nextId++;
	public var center:Vector3D = new Vector3D();
	/** 轴对齐盒体的半尺寸，决定范围与盒投影修正。 */
	public var halfExtents:Vector3D = new Vector3D(6, 4, 6);
	public var edgeBlend:Float = 0.18;
	public var diffuseIntensity:Float = 1;
	public var specularIntensity:Float = 1;
	public var rotationY:Float = 0;
	public var enabled:Bool = true;
	public var source(default, null):CubeTexture3D;
	/** bake() 后的共享预滤资源；未烘焙时为 null。 */
	public var environment(default, null):EnvironmentIBL3D;
	public var size(default, null):Int;
	public var samples(default, null):Int;
	public var version(default, null):Int = 0;

	public function new(source:CubeTexture3D = null, size:Int = 128, samples:Int = 16) {
		this.source = source;
		this.size = size < EnvironmentIBL3D.MIN_SIZE ? EnvironmentIBL3D.MIN_SIZE : size > EnvironmentIBL3D.MAX_SIZE ? EnvironmentIBL3D.MAX_SIZE : size;
		this.samples = samples < EnvironmentIBL3D.MIN_SAMPLES ? EnvironmentIBL3D.MIN_SAMPLES : samples > EnvironmentIBL3D.MAX_SAMPLES ? EnvironmentIBL3D.MAX_SAMPLES : samples;
	}

	/** 更换六面源后需要再次显式 bake()；在烘焙前按未启用处理。 */
	public function setCube(cube:CubeTexture3D):Void {
		source = cube;
		environment = null;
		version++;
	}

	/** 显式预滤当前六面源；相同源、尺寸与精度的探针共享同一份 CPU 图集。传 true 强制刷新。 */
	public function bake(refresh:Bool = false):Bool {
		if (source == null) {
			environment = null;
			return false;
		}
		environment = EnvironmentIBL3D.shared(source, size, samples, refresh);
		version++;
		return true;
	}


	/** 修改 center / halfExtents / edgeBlend 后调用，使渲染器的按位置选择缓存失效。 */
	public function invalidate():Void {
		version++;
	}

	public function contains(x:Float, y:Float, z:Float):Bool {
		return Math.abs(x - center.x) <= halfExtents.x && Math.abs(y - center.y) <= halfExtents.y && Math.abs(z - center.z) <= halfExtents.z;
	}
}
