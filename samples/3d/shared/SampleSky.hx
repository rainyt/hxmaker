package;

import haxe.io.Bytes;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;

/** 示例专用的六面测试图。按同一条世界方向着色，跨面观察时可以检查朝向和接缝。 */
class SampleSky {
	private static inline var SIZE:Int = 256;

	public static function create():CubeTexture3D {
		return new CubeTexture3D(face(0), face(1), face(2), face(3), face(4), face(5), true);
	}

	private static function face(index:Int):Texture3D {
		var bytes:Bytes = Bytes.alloc(SIZE * SIZE * 4);
		var offset:Int = 0;
		for (row in 0...SIZE) {
			var v:Float = (row + 0.5) * 2 / SIZE - 1;
			for (col in 0...SIZE) {
				var u:Float = (col + 0.5) * 2 / SIZE - 1;
				var x:Float = 0, y:Float = 0, z:Float = 0;
				switch (index) {
					case 0: x = 1; y = -v; z = -u;
					case 1: x = -1; y = -v; z = u;
					case 2: x = u; y = 1; z = v;
					case 3: x = u; y = -1; z = -v;
					case 4: x = u; y = -v; z = 1;
					case 5: x = -u; y = -v; z = -1;
				}
				var inv:Float = 1 / Math.sqrt(1 + u*u + v*v);
				x *= inv; y *= inv; z *= inv;
				var a:Float = Math.atan2(x, -z);
				var glow:Float = Math.exp(-Math.max(y, 0) * 9);
				var disc:Float = Math.max(0, 1 - (x * 0.34 + y * 0.062 - z * 0.93837945));
				var sun:Float = Math.exp(-disc * 120) + 1.9 * Math.min(1, Math.max(0, (0.00055 - disc) / 0.00032));
				var r:Float = 10 + glow * 222 + 110 * sun;
				var g:Float = 24 + glow * 111 + 90 * sun;
				var b:Float = 56 + glow * 78 + 54 * sun;
				// 在边界两侧混合约一个纹素，降低低分辨率天空旋转时的闪烁。
				var distant:Float = 0.032 + 0.035 * Math.cos(13*a) + 0.015 * Math.sin(29*a) + 0.007 * Math.cos(51*a);
				var near:Float = -0.012 + 0.042 * Math.sin(9*a) + 0.011 * Math.sin(21*a);
				var blend:Float = Math.max(0, Math.min(1, 0.5 + (distant - y) * 76));
				r += (69 - r) * blend;
				g += (68 - g) * blend;
				b += (107 - b) * blend;
				blend = Math.max(0, Math.min(1, 0.5 + (near - y) * 76));
				r += (26 - r) * blend;
				g += (42 - g) * blend;
				b += (79 - b) * blend;
				bytes.set(offset++, Std.int(Math.min(255, r)));
				bytes.set(offset++, Std.int(Math.min(255, g)));
				bytes.set(offset++, Std.int(Math.min(255, b)));
				bytes.set(offset++, 255);
			}
		}
		return new Texture3D(SIZE, SIZE, bytes);
	}
}
