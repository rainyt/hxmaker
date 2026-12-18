package hx.core;

import hx.display3d.Camera3D;
import hx.display3d.Scene3D;

/** 可选的三维主场景能力。二维后端无需实现此接口。 */
interface IEngine3D {
	/** 传入空场景时解绑主场景并释放对应的设备资源。 */
	public function setScene3D(scene:Scene3D, camera:Camera3D):Void;
}
