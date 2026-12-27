package hx.collision3d;

import hx.geom.Bounds3D;
import hx.geom.Vector3D;

/** 竖直胶囊对世界 AABB 的解析距离；不读取渲染网格。 */
class CollisionMath3D {
	/** 校验向量非空且 X/Y/Z 均为有限值。 */
	public static function vector(value:Vector3D):Void {
		if (value == null || !Math.isFinite(value.x) || !Math.isFinite(value.y) || !Math.isFinite(value.z))
			throw "碰撞向量必须为有限数值";
	}

	/** 校验世界竖直胶囊：半径为正，总高度不小于两倍半径。 */
	public static function capsule(center:Vector3D, radius:Float, height:Float):Void {
		vector(center);
		if (!Math.isFinite(radius) || !Math.isFinite(height) || radius <= 0 || height < radius * 2)
			throw "胶囊半径必须为正，总高度至少为直径";
	}

	/** 将标量限制到给定闭区间。 */
	public static inline function clamp(value:Float, lo:Float, hi:Float):Float {
		return Math.max(lo, Math.min(hi, value));
	}

	/** 胶囊中心线沿 Y 延展，等价于球心对沿 Y 扩展后的箱体求距。 */
	public static function sample(center:Vector3D, radius:Float, height:Float, box:Bounds3D):CapsuleBoxSample3D {
		var minX:Float = box.x - box.halfX, maxX:Float = box.x + box.halfX;
		var minY:Float = box.y - box.halfY, maxY:Float = box.y + box.halfY;
		var minZ:Float = box.z - box.halfZ, maxZ:Float = box.z + box.halfZ;
		var half:Float = height / 2 - radius,
			low:Float = minY - half,
			high:Float = maxY + half;
		var dx:Float = center.x - clamp(center.x, minX, maxX),
			dy:Float = center.y - clamp(center.y, low, high),
			dz:Float = center.z - clamp(center.z, minZ, maxZ);
		var distance:Float = Math.sqrt(dx * dx + dy * dy + dz * dz),
			normal:Vector3D = new Vector3D();
		if (!Math.isFinite(distance) || !Math.isFinite(low) || !Math.isFinite(high))
			throw "碰撞计算超出有限范围";
		var separation:Float;
		if (distance > 1e-12) {
			normal.setTo(dx / distance, dy / distance, dz / distance);
			separation = distance - radius;
		} else {
			var distances:Array<Float> = [
				center.x - minX,
				maxX - center.x,
				center.y - low,
				high - center.y,
				center.z - minZ,
				maxZ - center.z
			];
			var side:Int = 0;
			for (i in 1...6)
				if (distances[i] < distances[side])
					side = i;
			switch (side) {
				case 0:
					normal.x = -1;
				case 1:
					normal.x = 1;
				case 2:
					normal.y = -1;
				case 3:
					normal.y = 1;
				case 4:
					normal.z = -1;
				case 5:
					normal.z = 1;
			}
			separation = -radius - distances[side];
		}
		var point:Vector3D = new Vector3D(clamp(center.x, minX, maxX), clamp(center.y, minY, maxY), clamp(center.z, minZ, maxZ));
		// 箱内退化情况选择推出方向对应的真实箱体表面。
		if (distance <= 1e-12) {
			if (normal.x != 0)
				point.x = normal.x < 0 ? minX : maxX;
			if (normal.y != 0)
				point.y = normal.y < 0 ? minY : maxY;
			if (normal.z != 0)
				point.z = normal.z < 0 ? minZ : maxZ;
		}
		return {separation: separation, normal: normal, point: point};
	}
}

/** 胶囊与箱体距离采样，沿用通用碰撞采样契约。 */
typedef CapsuleBoxSample3D = CollisionSample3D;
