package hx.geom;

/** 轴对齐包围盒。用中心和半长表示，以便直接做平面投影。 */
@:allow(hx.render3d.SpatialIndex3D)
class Bounds3D {
	public var x(default, null):Float;
	public var y(default, null):Float;
	public var z(default, null):Float;
	public var halfX(default, null):Float;
	public var halfY(default, null):Float;
	public var halfZ(default, null):Float;

	public function new(minX:Float = 0, minY:Float = 0, minZ:Float = 0, maxX:Float = 0, maxY:Float = 0, maxZ:Float = 0) {
		if (!(minX <= maxX && minY <= maxY && minZ <= maxZ)) throw "包围盒范围无效";
		x = (minX + maxX) * 0.5;
		y = (minY + maxY) * 0.5;
		z = (minZ + maxZ) * 0.5;
		halfX = (maxX - minX) * 0.5;
		halfY = (maxY - minY) * 0.5;
		halfZ = (maxZ - minZ) * 0.5;
	}

	@:allow(hx.display3d.InstanceData3D)
	private inline function copyFrom(other:Bounds3D):Void {
		x = other.x;
		y = other.y;
		z = other.z;
		halfX = other.halfX;
		halfY = other.halfY;
		halfZ = other.halfZ;
	}

	@:allow(hx.display3d.Mesh3D)
	private inline function expand(radius:Float):Void {
		halfX += radius;
		halfY += radius;
		halfZ += radius;
	}

	/** 取线性部分的绝对值变换半长，兼容负缩放以及父子变换产生的剪切。 */
	@:allow(hx.display3d.Mesh3D)
	@:allow(hx.animation3d.SkinBinding3D)
	@:allow(hx.display3d.InstanceData3D)
	@:allow(hx.render3d.Raycaster3D)
	@:allow(hx.collision3d.BoxCollider3D)
	private function transformFrom(local:Bounds3D, world:Matrix3D):Void {
		var m:Array<Float> = world.rawData;
		x = local.x * m[0] + local.y * m[4] + local.z * m[8] + m[12];
		y = local.x * m[1] + local.y * m[5] + local.z * m[9] + m[13];
		z = local.x * m[2] + local.y * m[6] + local.z * m[10] + m[14];
		halfX = local.halfX * Math.abs(m[0]) + local.halfY * Math.abs(m[4]) + local.halfZ * Math.abs(m[8]);
		halfY = local.halfX * Math.abs(m[1]) + local.halfY * Math.abs(m[5]) + local.halfZ * Math.abs(m[9]);
		halfZ = local.halfX * Math.abs(m[2]) + local.halfY * Math.abs(m[6]) + local.halfZ * Math.abs(m[10]);
	}

	@:allow(hx.animation3d.SkinBinding3D)
	@:allow(hx.display3d.InstanceData3D)
	@:allow(hx.render3d.Raycaster3D)
	private function include(other:Bounds3D):Void {
		var left:Float = Math.min(x - halfX, other.x - other.halfX);
		var bottom:Float = Math.min(y - halfY, other.y - other.halfY);
		var back:Float = Math.min(z - halfZ, other.z - other.halfZ);
		halfX = (Math.max(x + halfX, other.x + other.halfX) - left) * 0.5;
		halfY = (Math.max(y + halfY, other.y + other.halfY) - bottom) * 0.5;
		halfZ = (Math.max(z + halfZ, other.z + other.halfZ) - back) * 0.5;
		x = left + halfX;
		y = bottom + halfY;
		z = back + halfZ;
	}
}
