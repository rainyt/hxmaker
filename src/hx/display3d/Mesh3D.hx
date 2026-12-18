package hx.display3d;

import hx.geometry3d.Geometry3D;

/** 共用静态几何数据的不透明网格，颜色为 0xRRGGBB。 */
class Mesh3D extends Node3D {
	public var geometry(default, null):Geometry3D;
	public var color:Int;

	public function new(geometry:Geometry3D, color:Int = 0xffffff) {
		super();
		if (geometry == null) throw "三维网格缺少几何数据";
		this.geometry = geometry;
		this.color = color;
	}
}
