package;

import haxe.io.Bytes;
import hx.geometry3d.Geometry3D;
import hx.light.EnvironmentIBL3D;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;

/**
 * 6.2 示例共用的程序化摄影棚环境、探针环境和法线贴图。
 * 全部数据只在首次请求时生成并静态缓存，不写入引擎；示例之间共享同一份六面源与法线图。
 */
class SampleIBL {
	public static inline var STUDIO_SIZE:Int = 128;
	public static inline var NORMAL_SIZE:Int = 256;
	public static inline var STUDIO_DIFFUSE:Int = 0x56606c;
	public static inline var PROBE_DIFFUSE:Int = 0x6a5744;
	private static var _studio:CubeTexture3D;
	private static var _probe:CubeTexture3D;
	private static var _normal:Texture3D;
	private static var _floor:Texture3D;
	public static inline var FLOOR_SIZE:Float = 20;
	public static inline var SPACING:Float = 2.38;
	public static inline var BACK_Z:Float = -2.10;
	public static inline var FRONT_Z:Float = 1.36;

	/** 摄影棚地布的柔光与接触暗部预先写到一张纹理，所有对照都使用同一份布局。 */
	public static function studioFloor():Texture3D {
		if (_floor != null) return _floor;
		var size:Int = 512;
		var data:Bytes = Bytes.alloc(size * size * 4);
		var i:Int = 0;
		for (row in 0...size) {
			var z:Float = ((row + 0.5) / size - 0.5) * FLOOR_SIZE;
			var dz:Float = z - (z < (FRONT_Z + BACK_Z) * 0.5 ? BACK_Z : FRONT_Z);
			for (col in 0...size) {
				var x:Float = ((col + 0.5) / size - 0.5) * FLOOR_SIZE;
				var dx:Float = x - (x > SPACING*0.5 ? SPACING : x < -SPACING*0.5 ? -SPACING : 0);
				var d2:Float = dx*dx + dz*dz;
				var bounce:Float = 1 - 0.68 / (1 + d2 * 8) - 0.24 / (1 + d2 * 1.4);
				var pool:Float = 1 / (1 + (x*x + (z + 1.0)*(z + 1.0)) * 0.065);
				data.set(i++, clampByte((28 + 97*pool)*bounce));
				data.set(i++, clampByte((39 + 103*pool)*bounce));
				data.set(i++, clampByte((56 + 112*pool)*bounce));
				data.set(i++, 255);
			}
		}
		_floor = new Texture3D(size, size, data, 33071, 33071, true, 9987);
		return _floor;
	}

	/** 中性摄影棚：左侧大面积冷白分格窗、右侧暖色竖向软箱、顶部条形灯与深色墙面。 */
	public static function studioCube():CubeTexture3D {
		if (_studio == null) _studio = buildCube(false);
		return _studio;
	}

	/** 局部探针环境：暖色主窗移到另一侧并换成青绿侧光，和全局环境形成明显可辨的反射差异。 */
	public static function probeCube():CubeTexture3D {
		if (_probe == null) _probe = buildCube(true);
		return _probe;
	}

	public static function studioIbl(size:Int = 128, samples:Int = 24):EnvironmentIBL3D {
		return EnvironmentIBL3D.shared(studioCube(), size, samples);
	}

	public static function probeIbl(size:Int = 128, samples:Int = 16):EnvironmentIBL3D {
		return EnvironmentIBL3D.shared(probeCube(), size, samples);
	}

	/** 平滑的等距柱状 UV 球。旧 Geometry3D.sphere 保持无 UV 布局不变，法线贴图示例使用此几何。 */
	public static function uvSphere(radius:Float, segments:Int = 48, rings:Int = 28):Geometry3D {
		if (!(radius > 0 && Math.isFinite(radius)) || segments < 3 || rings < 2) throw "示例 UV 球参数无效";
		var vertices:Array<Float> = [];
		var uvs:Array<Float> = [];
		var normals:Array<Float> = [];
		var indices:Array<Int> = [];
		var stride:Int = segments + 1;
		for (row in 0...rings + 1) {
			var v:Float = row / rings;
			var lat:Float = Math.PI * (v - 0.5);
			var cy:Float = Math.cos(lat), sy:Float = Math.sin(lat);
			for (col in 0...segments + 1) {
				var u:Float = col / segments;
				var angle:Float = 2 * Math.PI * u;
				var nx:Float = cy * Math.cos(angle), ny:Float = sy, nz:Float = cy * Math.sin(angle);
				vertices.push(nx * radius);
				vertices.push(ny * radius);
				vertices.push(nz * radius);
				vertices.push(0.38 + 0.62 * Math.max(0, -0.36 * nx + 0.8 * ny + 0.48 * nz));
				normals.push(nx); normals.push(ny); normals.push(nz);
				uvs.push(u); uvs.push(v);
			}
		}
		for (row in 0...rings) {
			for (col in 0...segments) {
				var a:Int = row * stride + col;
				var b:Int = a + 1;
				var c:Int = a + stride;
				var d:Int = c + 1;
				indices.push(a); indices.push(c); indices.push(b);
				indices.push(b); indices.push(c); indices.push(d);
			}
		}
		return new Geometry3D(vertices, uvs, null, normals, indices);
	}

	/** 圆角菱格/锤纹切线空间法线贴图，周期可平铺；RGBA8 保存线性向量，不进行 sRGB 处理。 */
	public static function normalTexture():Texture3D {
		if (_normal != null) return _normal;
		var size:Int = NORMAL_SIZE;
		var bytes:Bytes = Bytes.alloc(size * size * 4);
		var offset:Int = 0;
		var cells:Float = 16.0;
		var eps:Float = 1.0 / size;
		var slope:Float = 0.008;
		for (y in 0...size) {
			var v:Float = (y + 0.5) / size;
			for (x in 0...size) {
				var u:Float = (x + 0.5) / size;
				var e:Float = eps * 0.75;
				var hx:Float = patternHeight(u + e, v, cells) - patternHeight(u - e, v, cells);
				var hy:Float = patternHeight(u, v + e, cells) - patternHeight(u, v - e, cells);
				var dx:Float = hx / (2 * e);
				var dy:Float = hy / (2 * e);
				var nx:Float = -dx * slope;
				var ny:Float = -dy * slope;
				var nz:Float = 1.0;
				var len:Float = Math.sqrt(nx * nx + ny * ny + nz * nz);
				nx /= len; ny /= len; nz /= len;
				bytes.set(offset++, clampByte((nx * 0.5 + 0.5) * 255));
				bytes.set(offset++, clampByte((ny * 0.5 + 0.5) * 255));
				bytes.set(offset++, clampByte((nz * 0.5 + 0.5) * 255));
				bytes.set(offset++, 255);
			}
		}
		// 平铺纹理使用重复采样与三线性过滤。
		_normal = new Texture3D(size, size, bytes, 10497, 10497, true, 9987);
		return _normal;
	}

	private static function patternHeight(u:Float, v:Float, cells:Float):Float {
		// 两轴斜向的压纹在经线上闭合，中央平缓，边缘圆滑。
		var a:Float = Math.cos(2 * Math.PI * cells * (u + 0.5 * v));
		var b:Float = Math.cos(2 * Math.PI * cells * (u - 0.5 * v));
		return 0.5 * smoothstep(-1, -0.1, a) * smoothstep(-1, -0.1, b) + 0.08 * (a + b);
	}

	private static inline function clampByte(value:Float):Int {
		var v:Int = Std.int(value + 0.5);
		return v < 0 ? 0 : v > 255 ? 255 : v;
	}

	private static function buildCube(probe:Bool):CubeTexture3D {
		var faces:Array<Texture3D> = [];
		for (index in 0...6) faces.push(buildFace(index, probe));
		return new CubeTexture3D(faces[0], faces[1], faces[2], faces[3], faces[4], faces[5], true);
	}

	private static function buildFace(index:Int, probe:Bool):Texture3D {
		var size:Int = STUDIO_SIZE;
		var bytes:Bytes = Bytes.alloc(size * size * 4);
		var offset:Int = 0;
		for (row in 0...size) {
			var v:Float = (row + 0.5) * 2 / size - 1;
			for (col in 0...size) {
				var u:Float = (col + 0.5) * 2 / size - 1;
				var x:Float = 0, y:Float = 0, z:Float = 0;
				switch (index) {
					case 0: x = 1; y = -v; z = -u;
					case 1: x = -1; y = -v; z = u;
					case 2: x = u; y = 1; z = v;
					case 3: x = u; y = -1; z = -v;
					case 4: x = u; y = -v; z = 1;
					case 5: x = -u; y = -v; z = -1;
				}
				var inv:Float = 1 / Math.sqrt(x * x + y * y + z * z);
				x *= inv; y *= inv; z *= inv;
				if (probe) evaluateProbe(x, y, z); else evaluateStudio(x, y, z);
				bytes.set(offset++, clampByte(_lastR));
				bytes.set(offset++, clampByte(_lastG));
				bytes.set(offset++, clampByte(_lastB));
				bytes.set(offset++, 255);
			}
		}
		return new Texture3D(size, size, bytes);
	}

	/** 摄影棚基础墙面色调：偏冷灰墙、较暗天花与暖灰地面，保留足够暗部衬出亮窗。 */
	private static function evaluateStudio(x:Float, y:Float, z:Float):Void {
		var up:Float = Math.max(0, y);
		var down:Float = Math.max(0, -y);
		var wall:Float = 0.68 + 1.12 * smoothstep(0.01, 0.32, down) + 0.48 * up;
		_lastR = 42 * wall + 22 * up + 18 * down;
		_lastG = 46 * wall + 25 * up + 19 * down;
		_lastB = 53 * wall + 29 * up + 21 * down;
		// 左侧轻微冷色环境补光，右侧偏暖，形成明暗和冷暖侧光。
		var left:Float = Math.max(0, -x) * (1 - Math.abs(y) * 0.5);
		var right:Float = Math.max(0, x) * (1 - Math.abs(y) * 0.5);
		_lastR += left * 8 + right * 17;
		_lastG += left * 12 + right * 9;
		_lastB += left * 19 + right * 4;
		// 大窗：左侧偏上，三列两行分格，冷白高亮。
		addPanel(x, y, z, -0.55, 0.34, 0.76, 0.50, 0.62, 0.028, 241, 247, 255, 3, 2, 0.035, true, 0.90);
		// 竖向暖色条形软箱：右后方。
		addPanel(x, y, z, 0.70, 0.26, -0.66, 0.18, 0.65, 0.054, 255, 232, 202, 1, 1, 0.0, false, 0.92);
		// 顶部横向冷白条形灯。
		addPanel(x, y, z, 0.06, 0.90, 0.42, 0.52, 0.085, 0.018, 232, 241, 255, 1, 1, 0.0, false, 0.85);
		// 左侧窄冷蓝补光板。
		addPanel(x, y, z, -0.88, 0.10, -0.46, 0.10, 0.42, 0.016, 130, 176, 255, 1, 1, 0.0, false, 0.78);
		// 镜头侧低强度暖色反射条，避免背侧全黑。
		addPanel(x, y, z, 0.18, -0.02, 0.98, 0.28, 0.06, 0.035, 210, 180, 150, 1, 1, 0.0, false, 0.40);
		addPanel(x, y, z, 0.87, 0.25, 0.20, 0.14, 0.71, 0.055, 202, 222, 255, 1, 1, 0, false, 0.82);
	}

	/** 探针环境：左侧换成大面积暖色窗，右侧为青绿竖条，顶部保留冷白灯带。 */
	private static function evaluateProbe(x:Float, y:Float, z:Float):Void {
		var up:Float = Math.max(0, y);
		var down:Float = Math.max(0, -y);
		var wall:Float = 1 - up * 0.45 - down * 0.35;
		_lastR = 49 * wall + 27 * up + 25 * down;
		_lastG = 43 * wall + 22 * up + 20 * down;
		_lastB = 38 * wall + 20 * up + 17 * down;
		var left:Float = Math.max(0, -x);
		_lastR += left * 24; _lastG += left * 11; _lastB += left * 5;
		// 暖色主窗：位置与全局窗不同，分格较少但色温明显偏暖。
		addPanel(x, y, z, -0.58, 0.32, 0.74, 0.46, 0.58, 0.028, 255, 211, 148, 2, 2, 0.035, true, 0.95);
		// 青绿色竖条软箱。
		addPanel(x, y, z, 0.72, 0.20, -0.60, 0.15, 0.56, 0.022, 108, 231, 217, 1, 1, 0.0, false, 0.88);
		// 顶部冷白条灯略偏右。
		addPanel(x, y, z, -0.15, 0.91, 0.30, 0.44, 0.07, 0.018, 214, 232, 255, 1, 1, 0.0, false, 0.80);
		// 右侧低强度紫红补光。
		addPanel(x, y, z, 0.95, -0.06, 0.28, 0.08, 0.36, 0.016, 200, 126, 176, 1, 1, 0.0, false, 0.62);
	}

	private static function addPanel(dx:Float, dy:Float, dz:Float, cx:Float, cy:Float, cz:Float, halfW:Float, halfH:Float,
			edge:Float, red:Float, green:Float, blue:Float, columns:Int, rows:Int, barWidth:Float, panes:Bool, gain:Float):Void {
		var len:Float = Math.sqrt(cx * cx + cy * cy + cz * cz);
		var ax:Float = cx / len, ay:Float = cy / len, az:Float = cz / len;
		var denom:Float = dx * ax + dy * ay + dz * az;
		if (denom <= 0.08) return;
		// 面板切线基：右方向大致水平，上方向由轴与右方向叉乘得到。
		var rx:Float = 0, ry:Float = 0, rz:Float = 0;
		if (Math.abs(ay) < 0.94) {
			// cross(up, axis) = (az, 0, -ax)
			rx = az; ry = 0; rz = -ax;
			var rl:Float = Math.sqrt(rx * rx + rz * rz);
			rx /= rl; rz /= rl;
		} else {
			rx = 1; ry = 0; rz = 0;
		}
		var ux:Float = ay * rz - az * ry;
		var uy:Float = az * rx - ax * rz;
		var uz:Float = ax * ry - ay * rx;
		var a:Float = (dx * rx + dy * ry + dz * rz) / denom;
		var b:Float = (dx * ux + dy * uy + dz * uz) / denom;
		var aa:Float = Math.abs(a) / halfW;
		var bb:Float = Math.abs(b) / halfH;
		var maskX:Float = 1 - smoothstep(1 - edge / Math.max(halfW, 0.001), 1 + edge / Math.max(halfW, 0.001), aa);
		var maskY:Float = 1 - smoothstep(1 - edge / Math.max(halfH, 0.001), 1 + edge / Math.max(halfH, 0.001), bb);
		var mask:Float = maskX * maskY;
		if (mask <= 0.0001) return;
		if (panes && columns > 1 && rows > 1 && barWidth > 0) {
			var gx:Float = (a / halfW * 0.5 + 0.5) * columns;
			var gy:Float = (b / halfH * 0.5 + 0.5) * rows;
			var fx:Float = gx - Math.floor(gx);
			var fy:Float = gy - Math.floor(gy);
			var barX:Float = Math.min(fx, 1 - fx) / Math.max(0.001, barWidth);
			var barY:Float = Math.min(fy, 1 - fy) / Math.max(0.001, barWidth);
			var mullion:Float = smoothstep(0.0, 1.0, Math.min(barX, barY));
			mask *= 0.18 + 0.82 * mullion;
		}
		// 窗心轻微提亮，边缘保持柔和过渡，避免低分辨率环境在镜面球上出现硬锯齿。
		var core:Float = 1 - 0.12 * Math.max(aa, bb);
		var amount:Float = mask * gain * core;
		_lastR += red * amount;
		_lastG += green * amount;
		_lastB += blue * amount;
	}

	private static var _lastR:Float = 0;
	private static var _lastG:Float = 0;
	private static var _lastB:Float = 0;

	private static inline function smoothstep(edge0:Float, edge1:Float, value:Float):Float {
		if (edge1 <= edge0) return value >= edge1 ? 1 : 0;
		var t:Float = (value - edge0) / (edge1 - edge0);
		if (t <= 0) return 0;
		if (t >= 1) return 1;
		return t * t * (3 - 2 * t);
	}
}
