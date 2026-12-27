package hx.geometry3d;

import hx.geom.Bounds3D;

/** 可共享的几何细节层次。按投影尺寸从大到小添加阈值，当前档位由各网格独立持有。 */
@:allow(hx.scene3d.SceneWriter3D)
class GeometryLod3D {
	private var _levels:Array<Geometry3D>;
	private var _limits:Array<Float> = [];
	private var _margin:Float;

	public function new(base:Geometry3D, hysteresis:Float = 0.1) {
		if (base == null || base.influences != null) throw "几何 LOD 需要普通静态几何";
		if (!(hysteresis >= 0 && hysteresis < 1)) throw "LOD 防抖比例必须在 0 到 1 之间";
		_levels = [base];
		_margin = hysteresis;
	}

	/** 低模必须在原始包围盒内，防止切换时裁剪与拾取漏项。 */
	public function add(belowPixels:Float, geometry:Geometry3D):GeometryLod3D {
		if (!(belowPixels > 0 && Math.isFinite(belowPixels)) || (_limits.length > 0 && belowPixels >= _limits[_limits.length - 1]))
			throw "LOD 像素阈值必须为正，并按降序添加";
		if (geometry == null || geometry.influences != null || (_levels[0].uvs == null) != (geometry.uvs == null))
			throw "LOD 几何或 UV 布局不兼容";
		if (geometry.elementCount >= _levels[_levels.length - 1].elementCount)
			throw "LOD 需要逐档减少三角形数量";
		var a:Bounds3D = _levels[0].bounds, b:Bounds3D = geometry.bounds;
		if (Math.abs(a.x - b.x) + b.halfX > a.halfX + 1e-6 || Math.abs(a.y - b.y) + b.halfY > a.halfY + 1e-6
			|| Math.abs(a.z - b.z) + b.halfZ > a.halfZ + 1e-6) throw "低模超出基础几何的包围盒";
		_limits.push(belowPixels);
		_levels.push(geometry);
		return this;
	}

	public inline function geometryAt(level:Int):Geometry3D return _levels[level];

	@:noCompletion public function select(pixels:Float, previous:Int):Int {
		var level:Int = previous < 0 ? 0 : previous;
		var margin:Float = previous < 0 ? 0 : _margin;
		while (level < _limits.length && pixels < _limits[level] * (1 - margin)) level++;
		while (level > 0 && pixels > _limits[level - 1] * (1 + margin)) level--;
		return level;
	}
}
