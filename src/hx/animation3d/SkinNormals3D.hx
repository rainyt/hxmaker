package hx.animation3d;

import hx.geometry3d.Geometry3D;

/** CPU 蒙皮的法线按混合矩阵逆转置变换，与顶点着色器共用相同约定。 */
class SkinNormals3D {
	private var _data:Array<Float> = [];
	private var _version:Int = -1;

	public function new() {}

	public function update(geometry:Geometry3D, skin:Skin3D):Array<Float> {
		if (_version == skin.version) return _data;
		var normals:Array<Float> = geometry.normals();
		var weights:Array<Float> = geometry.influences;
		for (i in 0...geometry.vertexCount) {
			var a:Float = 0, b:Float = 0, c:Float = 0;
			var d:Float = 0, e:Float = 0, f:Float = 0;
			var g:Float = 0, h:Float = 0, k:Float = 0;
			for (j in 0...4) {
				var index:Int = i * 8 + j;
				var w:Float = weights[index + 4];
				if (w == 0) continue;
				var m:Array<Float> = skin.matrices[Std.int(weights[index])].rawData;
				a += w * m[0]; b += w * m[1]; c += w * m[2];
				d += w * m[4]; e += w * m[5]; f += w * m[6];
				g += w * m[8]; h += w * m[9]; k += w * m[10];
			}
			var p:Int = i * 3;
			var x:Float = normals[p], y:Float = normals[p + 1], z:Float = normals[p + 2];
			var sign:Float = a * (e*k-f*h) + b * (f*g-d*k) + c * (d*h-e*g) < 0 ? -1 : 1;
			_data[p] = sign * ((e*k-f*h)*x + (h*c-k*b)*y + (b*f-c*e)*z);
			_data[p + 1] = sign * ((f*g-d*k)*x + (k*a-g*c)*y + (c*d-a*f)*z);
			_data[p + 2] = sign * ((d*h-e*g)*x + (g*b-h*a)*y + (a*e-b*d)*z);
		}
		_version = skin.version;
		return _data;
	}
}
