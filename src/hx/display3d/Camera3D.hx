package hx.display3d;

import hx.geom.Matrix3D;

/** 透视相机，沿局部负 Z 轴观察，视场角为垂直方向的度数。 */
class Camera3D extends Node3D {
	public var fieldOfView:Float = 60;
	public var near:Float = 0.1;
	public var far:Float = 1000;

	private var _projection:Matrix3D = new Matrix3D();

	public function new() {
		super();
	}

	/** 将投影与视图的乘积写入已有矩阵。横屏锁定时同步旋转裁剪坐标。 */
	public function copyViewProjectionTo(out:Matrix3D, aspect:Float, clockwise:Bool = false):Void {
		if (!(aspect > 0 && Math.isFinite(aspect) && near > 0 && far > near && Math.isFinite(far)
			&& fieldOfView > 0 && fieldOfView < 180))
			throw "三维相机的宽高比、视场角或裁剪距离无效";
		copyWorldTo(out);
		if (!out.invert()) throw "三维相机世界矩阵不可逆";
		var f:Float = 1 / Math.tan(fieldOfView * Math.PI / 360);
		var p:Array<Float> = _projection.rawData;
		p[0] = clockwise ? 0 : f / aspect;
		p[1] = clockwise ? -f / aspect : 0;
		p[4] = clockwise ? f : 0;
		p[5] = clockwise ? 0 : f;
		p[10] = (far + near) / (near - far);
		p[11] = -1;
		p[14] = 2 * far * near / (near - far);
		p[15] = 0;
		out.append(_projection);
	}
}
