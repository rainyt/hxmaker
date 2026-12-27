package hx.display3d;

import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;

/** 可独立替换几何的静态网格区块。区块坐标用于定位，节点变换决定显示位置。 */
class MeshChunk3D extends Mesh3D {
	public var column(default, null):Int;
	public var row(default, null):Int;
	public var revision(default, null):Int = 0;

	public function new(column:Int, row:Int, geometry:Geometry3D, material:Material3D = null) {
		super(geometry, 0xffffff, material);
		if (geometry.influences != null) throw "网格区块需要静态几何";
		this.column = column;
		this.row = row;
	}

	/** 保留节点、材质及其外部引用，只使这个区块的包围盒和空间索引叶失效。 */
	public function replaceGeometry(value:Geometry3D):Void {
		if (value == null || value.influences != null) throw "网格区块需要静态几何";
		if (value == geometry) return;
		if (lod != null) throw "更换区块几何前需要解除原 LOD";
		geometry = drawGeometry = value;
		_boundsVersion = -1;
		revision++;
		notifyBoundsChanged();
	}
}
