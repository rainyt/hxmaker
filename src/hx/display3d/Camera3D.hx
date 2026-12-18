package hx.display3d;

import hx.geom.Matrix3D;
import hx.geom.Ray3D;
import hx.geom.Vector3D;

/** 沿局部负 Z 轴观察，视场角为垂直方向的度数。 */
class Camera3D extends Node3D {
	public var fieldOfView:Float = 60;
	public var near:Float = 0.1;
	public var far:Float = 1000;
	/** 零表示透视投影，正值为正交投影的可见高度。 */
	public var orthographicHeight:Float = 0;

	private var _projection:Matrix3D = new Matrix3D();
	private var _rayMatrix:Matrix3D = new Matrix3D();

	public function new() {
		super();
	}

	/** 朝向父节点坐标系中的目标，保持水平滚转角。 */
	public function lookAt(target:Vector3D):Void {
		var dx:Float = target.x - x, dy:Float = target.y - y, dz:Float = target.z - z;
		var horizontal:Float = Math.sqrt(dx * dx + dz * dz);
		if (!Math.isFinite(horizontal) || !Math.isFinite(dy) || (horizontal == 0 && dy == 0))
			throw "相机目标必须有限且不能与相机重合";
		rotationX = Math.atan2(dy, horizontal) * 180 / Math.PI;
		if (horizontal > 0) rotationY = Math.atan2(-dx, -dz) * 180 / Math.PI;
		rotationZ = 0;
	}

	private function projectionScale(aspect:Float):Float {
		if (!(aspect > 0 && Math.isFinite(aspect) && near > 0 && far > near && Math.isFinite(far)
			&& orthographicHeight >= 0 && Math.isFinite(orthographicHeight))) throw "三维相机投影范围无效";
		if (orthographicHeight > 0) return 2 / orthographicHeight;
		if (!(fieldOfView > 0 && fieldOfView < 180)) throw "三维相机视场角无效";
		return 1 / Math.tan(fieldOfView * Math.PI / 360);
	}

	/** 使用左上角为原点的逻辑舞台坐标，从近裁剪面发射到远裁剪面。 */
	public function screenRay(stageX:Float, stageY:Float, width:Float, height:Float):Ray3D {
		if (!(width > 0 && height > 0)) throw "拾取区域尺寸无效";
		var scale:Float = projectionScale(width / height);
		var u:Float = (2 * stageX - width) / (height * scale);
		var v:Float = (height - 2 * stageY) / (height * scale);
		var start:Float = orthographicHeight > 0 ? 1 : near;
		var end:Float = orthographicHeight > 0 ? 1 : far;
		copyWorldTo(_rayMatrix);
		var origin:Vector3D = _rayMatrix.transformVector(new Vector3D(u * start, v * start, -near));
		var delta:Vector3D = _rayMatrix.deltaTransformVector(new Vector3D(u * (end - start), v * (end - start), near - far));
		return new Ray3D(origin, delta, delta.length);
	}

	/** 将投影与视图的乘积写入已有矩阵。横屏锁定时同步旋转裁剪坐标。 */
	public function copyViewProjectionTo(out:Matrix3D, aspect:Float, clockwise:Bool = false):Void {
		var f:Float = projectionScale(aspect);
		copyWorldTo(out);
		if (!out.invert()) throw "三维相机世界矩阵不可逆";
		var p:Array<Float> = _projection.rawData;
		p[0] = clockwise ? 0 : f / aspect;
		p[1] = clockwise ? -f / aspect : 0;
		p[4] = clockwise ? f : 0;
		p[5] = clockwise ? 0 : f;
		var orthographic:Bool = orthographicHeight > 0;
		p[10] = (orthographic ? 2 : far + near) / (near - far);
		p[11] = orthographic ? 0 : -1;
		p[14] = (orthographic ? far + near : 2 * far * near) / (near - far);
		p[15] = orthographic ? 1 : 0;
		out.append(_projection);
	}
}
