package hx.controls3d;

import hx.display3d.Camera3D;
import hx.geom.Vector3D;
import hx.geom.Matrix3D;

/** 显式 update(dt) 驱动的世界坐标环绕相机；不注册输入和帧回调。 */
class OrbitCameraController3D {
	/** 借用的透视相机，控制器仅管理其姿态。 */
	public var camera(default, null):Camera3D;

	/** 环绕中心的世界坐标；构造时复制，之后可直接修改该向量。 */
	public var target:Vector3D;

	/** 是否启用；关闭后停止本组件的主动处理。 */
	public var enabled:Bool = true;

	/** 是否已经销毁；销毁后不得继续修改或更新。 */
	public var isDisposed(default, null):Bool = false;

	/** 目标水平角，单位为度，绕世界 Y 轴旋转。 */
	public var yaw:Float = 0;

	/** 目标俯仰角，单位为度，在 minPitch 与 maxPitch 之间限制。 */
	public var pitch:Float = 20;

	/** 目标相机距离，单位为世界单位，受最小与最大距离限制。 */
	public var distance:Float = 6;

	/** 允许的最小观察距离，默认 0.2，必须大于零。 */
	public var minDistance:Float = 0.2;

	/** 允许的最大观察距离，默认 100，不得小于最小距离。 */
	public var maxDistance:Float = 100;

	/** 允许的最小俯仰角，默认 -80 度，须大于 -90 度。 */
	public var minPitch:Float = -80;

	/** 允许的最大俯仰角，默认 80 度，须小于 90 度。 */
	public var maxPitch:Float = 80;

	/** 指数趋近速率，单位为每秒；零表示直接应用目标。 */
	public var damping:Float = 12;

	/**
	 * 水平角单独的趋近速率，单位为每秒；为零时沿用 damping（damping 为零则直接应用）。
	 * 用于只对旋转做平滑，同时让平移、俯仰与缩放保持刚性跟手，例如第三人称跟随镜头。
	 */
	public var yawDamping:Float = 0;

	private var _ready:Bool = false;
	private var _currentTarget:Vector3D = new Vector3D();
	private var _currentYaw:Float = 0;
	private var _currentPitch:Float = 20;
	private var _currentDistance:Float = 6;

	/** 当前实际应用到相机上的水平角（度），平滑时会逐步追赶目标 yaw。 */
	public var currentYaw(get,never):Float;
	inline function get_currentYaw():Float return _currentYaw;

	private var _matrix:Matrix3D = new Matrix3D();
	private var _eye:Vector3D = new Vector3D();

	/** 借用相机并复制可选世界观察中心；不绑定输入或帧回调。 */
	public function new(camera:Camera3D, target:Vector3D = null) {
		if (camera == null)
			throw "相机控制器需要有效相机";
		this.camera = camera;
		this.target = target == null ? new Vector3D() : target.clone();
		readCamera();
	}

	/** 以角度增量调整目标水平角和俯仰角，由后续 update 应用平滑。 */
	public function rotate(deltaYaw:Float, deltaPitch:Float):Void {
		validateState();
		if (!Math.isFinite(deltaYaw) || !Math.isFinite(deltaPitch))
			throw "相机旋转增量必须是有限数值";
		yaw = wrapYaw(yaw + deltaYaw % 360);
		pitch = Math.max(minPitch, Math.min(maxPitch, pitch + deltaPitch));
	}

	/** 大于 1 拉远，小于 1 拉近，距离最终限制在配置范围内。 */
	public function zoomBy(factor:Float):Void {
		validateState();
		if (!Math.isFinite(factor) || factor <= 0)
			throw "相机缩放倍率必须是正有限数值";
		distance = factor >= maxDistance / distance ? maxDistance : Math.max(minDistance, distance * factor);
	}

	/** 从当前相机位置推导环绕参数，切换控制器时可显式同步。 */
	public function syncFromCamera():Void {
		readCamera();
	}

	private function readCamera():Void {
		validateState();
		camera.copyWorldTo(_matrix);
		var raw:Array<Float> = _matrix.rawData;
		var delta:Vector3D = new Vector3D(raw[12] - target.x, raw[13] - target.y, raw[14] - target.z);
		var length:Float = delta.length;
		if (!Math.isFinite(length))
			throw "相机距离超出有限范围";
		if (length < 1e-10) {
			_ready = false;
			return;
		}
		yaw = Math.atan2(delta.x, delta.z) * 180 / Math.PI;
		pitch = Math.max(minPitch, Math.min(maxPitch, Math.asin(Math.max(-1, Math.min(1, delta.y / length))) * 180 / Math.PI));
		distance = Math.max(minDistance, Math.min(maxDistance, length));
		copyTarget();
		_currentYaw = yaw;
		_currentPitch = pitch;
		_currentDistance = distance;
		_ready = true;
	}

	/** 直接对齐，不依赖 dt；也用于恢复或切换目标后的主动重置。 */
	public function snap():Void {
		validateState();
		clampSettings();
		copyTarget();
		_currentYaw = yaw;
		_currentPitch = pitch;
		_currentDistance = distance;
		_ready = true;
		applyCamera();
	}

	/** 按非负秒数推进相机平滑；目标固定时使用指数阻尼，禁用后不移动。 */
	public function update(dt:Float):Void {
		if (isDisposed)
			return;
		if (!Math.isFinite(dt) || dt < 0)
			throw "相机时间步长必须是非负有限数值";
		if (!enabled)
			return;
		validateState();
		clampSettings();
		if (!_ready) {
			snap();
			return;
		}
		if (dt == 0)
			return;
		var weight:Float = damping == 0 ? 1 : 1 - Math.exp(-damping * dt);
		// 水平角可以单独使用更快的阻尼：平移、俯仰与缩放仍按 damping 当帧生效。
		var yawWeight:Float = yawDamping > 0 ? 1 - Math.exp(-yawDamping * dt) : weight;
		_currentTarget.x = approach(_currentTarget.x, target.x, weight);
		_currentTarget.y = approach(_currentTarget.y, target.y, weight);
		_currentTarget.z = approach(_currentTarget.z, target.z, weight);
		var delta:Float = wrapYaw(yaw - _currentYaw + 180) - 180;
		_currentYaw = wrapYaw(_currentYaw + approach(0, delta, yawWeight));
		_currentPitch = approach(_currentPitch, pitch, weight);
		_currentDistance = approach(_currentDistance, distance, weight);
		applyCamera();
	}

	private function applyCamera():Void {
		var azimuth:Float = _currentYaw * Math.PI / 180;
		var elevation:Float = _currentPitch * Math.PI / 180;
		var horizontal:Float = Math.cos(elevation) * _currentDistance;
		_eye.setTo(_currentTarget.x + Math.sin(azimuth) * horizontal,
			_currentTarget.y + Math.sin(elevation) * _currentDistance,
			_currentTarget.z + Math.cos(azimuth) * horizontal);
		var aim:Vector3D = _currentTarget;
		if (camera.parent != null) {
			camera.parent.copyWorldTo(_matrix);
			if (!_matrix.invert()) throw "相机父节点矩阵不可逆";
			_eye.copyFrom(_matrix.transformVector(_eye));
			aim = _matrix.transformVector(aim);
		}
		camera.setPosition(_eye.x, _eye.y, _eye.z);
		camera.lookAt(aim);
	}

	private function copyTarget():Void {
		_currentTarget.setTo(target.x, target.y, target.z);
	}

	private function clampSettings():Void {
		yaw = wrapYaw(yaw);
		pitch = Math.max(minPitch, Math.min(maxPitch, pitch));
		distance = Math.max(minDistance, Math.min(maxDistance, distance));
	}

	private function validateState():Void {
		if (isDisposed || camera == null || target == null)
			throw "相机控制器已经失效";
		if (!(Math.isFinite(yaw) && Math.isFinite(pitch) && Math.isFinite(distance) && Math.isFinite(minDistance)
			&& Math.isFinite(maxDistance) && Math.isFinite(minPitch) && Math.isFinite(maxPitch) && Math.isFinite(damping)
			&& Math.isFinite(yawDamping)
			&& Math.isFinite(target.x) && Math.isFinite(target.y) && Math.isFinite(target.z)))
			throw "相机控制参数必须是有限数值";
		if (minDistance <= 0 || maxDistance < minDistance || distance <= 0 || minPitch <= -90 || maxPitch >= 90 || minPitch > maxPitch || damping < 0 || yawDamping < 0)
			throw "相机控制参数范围无效";
	}

	private static function wrapYaw(value:Float):Float {
		return (value % 360 + 360) % 360;
	}

	private static function approach(from:Float, to:Float, weight:Float):Float {
		return Math.abs(to - from) < 1e-7 ? to : from * (1 - weight) + to * weight;
	}

	/** 幂等停止控制并解除相机引用，不销毁相机。 */
	public function dispose():Void {
		if (isDisposed)
			return;
		isDisposed = true;
		enabled = false;
		camera = null;
	}
}
