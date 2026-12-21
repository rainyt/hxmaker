package hx.render3d;

import hx.display3d.Mesh3D;
import hx.geom.Vector3D;

/** 最近命中。距离自射线起点算起，三角形编号从零开始。 */
class PickResult3D {
	public var mesh(default, null):Mesh3D;
	public var point(default, null):Vector3D;
	public var distance(default, null):Float;
	public var triangle(default, null):Int;
	/** 实例编号或静态合并前的部件编号，普通网格为 -1。 */
	public var instanceIndex(default, null):Int;
	public var partIndex(default, null):Int;

	public function new(mesh:Mesh3D, point:Vector3D, distance:Float, triangle:Int, instanceIndex:Int = -1, partIndex:Int = -1) {
		this.mesh = mesh;
		this.point = point;
		this.distance = distance;
		this.triangle = triangle;
		this.instanceIndex = instanceIndex;
		this.partIndex = partIndex;
	}
}
