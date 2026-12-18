package hx.render3d;

import hx.display3d.Mesh3D;
import hx.geom.Vector3D;

/** 最近命中。距离自射线起点算起，三角形编号从零开始。 */
class PickResult3D {
	public var mesh(default, null):Mesh3D;
	public var point(default, null):Vector3D;
	public var distance(default, null):Float;
	public var triangle(default, null):Int;

	public function new(mesh:Mesh3D, point:Vector3D, distance:Float, triangle:Int) {
		this.mesh = mesh;
		this.point = point;
		this.distance = distance;
		this.triangle = triangle;
	}
}
