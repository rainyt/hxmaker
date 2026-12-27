package hx.controls3d;

import hx.display3d.Camera3D;
import hx.display3d.Node3D;
import hx.geom.Vector3D;
import hx.geom.Matrix3D;

/** 以目标世界位置和世界偏移为环绕中心，沿用父类的旋转、缩放和平滑。 */
class FollowCameraController3D extends OrbitCameraController3D {
	/** 借用的跟随节点；不能是受控相机或其子孙节点，以免跟随形成循环。 */
	public var targetNode(get, set):Node3D;

	/** 叠加在目标世界位置上的偏移，默认 (0,1.5,0)，不随目标旋转。 */
	public var targetOffset:Vector3D = new Vector3D(0, 1.5, 0);

	private var _node:Node3D;
	private var _targetMatrix:Matrix3D = new Matrix3D();

	private function get_targetNode():Node3D {
		return _node;
	}

	private function set_targetNode(value:Node3D):Node3D {
		if (isDisposed)
			throw "跟随控制器已经销毁";
		if (value != null)
			validateTarget(value);
		_node = value;
		return value;
	}

	/** 借用相机和可选目标节点，继承环绕、缩放与平滑参数。 */
	public function new(camera:Camera3D, target:Node3D = null) {
		super(camera);
		targetNode = target;
	}

	/** 先刷新目标世界中心，再从当前相机姿态同步环绕参数。 */
	override public function syncFromCamera():Void {
		if (_node != null)
			updateTarget();
		super.syncFromCamera();
	}

	/** 先读取目标世界位置，再按非负秒数推进环绕。 */
	override public function update(dt:Float):Void {
		if (!Math.isFinite(dt) || dt < 0)
			throw "相机时间步长必须是非负有限数值";
		if (isDisposed || !enabled || _node == null)
			return;
		updateTarget();
		super.update(dt);
	}

	/** 立即对齐当前目标与环绕参数，清除平滑追赶过程。 */
	override public function snap():Void {
		if (isDisposed || _node == null)
			return;
		updateTarget();
		super.snap();
	}

	private function validateTarget(value:Node3D):Void {
		var current:Node3D = value;
		while (current != null) {
			if (current == camera)
				throw "相机不能跟随自身或自身子节点";
			current = current.parent;
		}
	}

	private function updateTarget():Void {
		validateTarget(_node);
		if (targetOffset == null || target == null)
			throw "跟随偏移与观察点不能为空";
		if (!(Math.isFinite(targetOffset.x) && Math.isFinite(targetOffset.y) && Math.isFinite(targetOffset.z)))
			throw "跟随偏移必须是有限数值";
		_node.copyWorldTo(_targetMatrix);
		var raw:Array<Float> = _targetMatrix.rawData;
		target.setTo(raw[12] + targetOffset.x, raw[13] + targetOffset.y, raw[14] + targetOffset.z);
	}

	/** 解除目标引用并释放控制器状态，不销毁目标或相机。 */
	override public function dispose():Void {
		_node = null;
		super.dispose();
	}
}
