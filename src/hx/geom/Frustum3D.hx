package hx.geom;

/** 从 OpenGL 视图投影矩阵的第四行加减前三行提取六个朝内的平面。 */
class Frustum3D {
	private var _planes:Array<Float> = [];

	public function new() {}

	public function update(viewProjection:Matrix3D):Void {
		var m:Array<Float> = viewProjection.rawData;
		for (axis in 0...3) {
			var i:Int = axis * 8;
			for (col in 0...4) {
				var w:Float = m[col * 4 + 3];
				var v:Float = m[col * 4 + axis];
				_planes[i + col] = w + v;
				_planes[i + col + 4] = w - v;
			}
		}
	}

	/** 用于整组都在视锥内时跳过包围盒树的细分查询。 */
	public function contains(box:Bounds3D):Bool {
		var i:Int = 0;
		while (i < 24) {
			var a:Float = _planes[i++], b:Float = _planes[i++], c:Float = _planes[i++];
			var distance:Float = a * box.x + b * box.y + c * box.z + _planes[i++];
			if (distance < Math.abs(a) * box.halfX + Math.abs(b) * box.halfY + Math.abs(c) * box.halfZ) return false;
		}
		return true;
	}

	/** 只有整个包围盒落在同一平面外侧时才剔除。 */
	public function intersects(box:Bounds3D):Bool {
		var i:Int = 0;
		while (i < 24) {
			var a:Float = _planes[i++], b:Float = _planes[i++], c:Float = _planes[i++];
			var distance:Float = a * box.x + b * box.y + c * box.z + _planes[i++];
			var radius:Float = Math.abs(a) * box.halfX + Math.abs(b) * box.halfY + Math.abs(c) * box.halfZ;
			if (distance + radius < -1e-7) return false;
		}
		return true;
	}
}
