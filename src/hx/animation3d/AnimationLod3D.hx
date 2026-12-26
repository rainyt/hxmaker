package hx.animation3d;

import hx.display3d.Camera3D;
import hx.display3d.Model3D;
import hx.geom.Matrix3D;

/** 一组角色共享距离阈值。每个逻辑帧先读取一次相机位置，再逐角色选择采样频率。 */
class AnimationLod3D {
	private var _camera:Matrix3D = new Matrix3D();
	private var _model:Matrix3D = new Matrix3D();
	private var _mid2:Float;
	private var _far2:Float;
	private var _midRate:Float;
	private var _farRate:Float;

	public function new(midDistance:Float, farDistance:Float, midRate:Float = 30, farRate:Float = 15) {
		if (!(midDistance >= 0 && farDistance > midDistance && Math.isFinite(farDistance)
			&& midRate > 0 && farRate > 0 && Math.isFinite(midRate) && farRate <= midRate))
			throw "动画距离层次或采样频率无效";
		_mid2 = midDistance * midDistance;
		_far2 = farDistance * farDistance;
		_midRate = midRate;
		_farRate = farRate;
	}

	public inline function beginFrame(camera:Camera3D):Void {
		camera.copyWorldTo(_camera);
	}

	public function update(model:Model3D, dt:Float):Void {
		if (model.isDisposed) return;
		model.copyWorldTo(_model);
		var m:Array<Float> = _model.rawData, eye:Array<Float> = _camera.rawData;
		var x:Float = m[12] - eye[12], y:Float = m[13] - eye[13], z:Float = m[14] - eye[14];
		var d:Float = x*x + y*y + z*z;
		var rate:Float = d >= _far2 ? _farRate : d >= _mid2 ? _midRate : 0;
		if (model.animation.poseRate != rate) model.animation.poseRate = rate;
		model.update(dt);
	}
}
