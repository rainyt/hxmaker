package hx.geometry3d;

/** 静态三角形列表。每个顶点依次存储局部坐标 x、y、z 和亮度。 */
class Geometry3D {
	private var _data:Array<Float>;
	public var vertexCount(default, null):Int;

	public function new(vertices:Array<Float>) {
		if (vertices == null || vertices.length == 0 || vertices.length % 12 != 0)
			throw "几何数据必须由完整三角形组成";
		for (value in vertices)
			if (!Math.isFinite(value)) throw "三维顶点必须使用有限数值";
		_data = vertices.copy();
		vertexCount = Std.int(vertices.length / 4);
	}

	/** 仅供上传时按索引读取，避免将可变数据暴露给调用者。 */
	public inline function getValue(index:Int):Float {
		return _data[index];
	}

	/** 创建以原点为中心、边长为一的立方体，六面使用不同亮度。 */
	public static function box():Geometry3D {
		var vertices:Array<Float> = [];
		function face(a:Int, b:Int, c:Int, d:Int, light:Float):Void {
			for (corner in [a, b, c, a, c, d]) {
				vertices.push((corner & 1) - 0.5);
				vertices.push(((corner >> 1) & 1) - 0.5);
				vertices.push(((corner >> 2) & 1) - 0.5);
				vertices.push(light);
			}
		}
		face(4, 5, 7, 6, 0.9);
		face(1, 0, 2, 3, 0.65);
		face(0, 4, 6, 2, 0.76);
		face(5, 1, 3, 7, 0.55);
		face(6, 7, 3, 2, 1);
		face(0, 1, 5, 4, 0.42);
		return new Geometry3D(vertices);
	}
}
