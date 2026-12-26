package;

import haxe.io.Bytes;
import hx.geometry3d.Geometry3D;
import hx.material3d.Material3D;
import hx.material3d.MaterialShader3D;
import hx.material3d.MaterialShader3D.MaterialParamKind3D;
import hx.material3d.MaterialShader3D.MaterialShaderParam3D;
import hx.material3d.Texture3D;

/** 6.3 示例共用的原创展示素材：Toon 色板、第二 UV 烘焙光图、顶点色几何与自定义着色器。 */
class SampleToon {
	public static inline var FLOOR_WIDTH:Float = 12.0;
	public static inline var FLOOR_HEIGHT:Float = 9.0;
	public static inline var CONTACT_LEFT_X:Float = -2.38;
	public static inline var CONTACT_LEFT_Z:Float = 0.45;
	public static inline var CONTACT_RIGHT_X:Float = 2.38;
	public static inline var CONTACT_RIGHT_Z:Float = 0.25;
	private static var _warm:Array<Float> = linearColor(0xff9f6c);
	private static var _cool:Array<Float> = linearColor(0x54e1fc);
	private static var _shader:MaterialShader3D;
	private static var _lightmap:Texture3D;

	/** 自定义着色器：UV 环纹/射线图案，修改表面与最终线性颜色，最多 4 个 vec4 参数槽。 */
	public static function shader():MaterialShader3D {
		if (_shader != null) return _shader;
		var surface:String = "
			void customSurface(inout vec3 albedo, inout float metallic, inout float roughness, inout vec3 emission,
					vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv, vec4 p0, vec4 p1, vec4 p2, vec4 p3) {
				albedo *= mix(p1.rgb, p2.rgb, uv.y);
				roughness = 0.75;
			}";
		var shade:String = "
			vec3 customShade(vec3 color, vec3 worldPos, vec3 normal, vec3 viewDir, vec2 uv, vec3 albedo,
					vec4 p0, vec4 p1, vec4 p2, vec4 p3) {
				vec2 q = uv * 2.0 - 1.0;
				float radius = length(q);
				float phase = p3.x * 6.2831853;
				float a = (radius > 0.0001 ? atan(q.y, q.x) : 0.0) + phase;
				float marks = smoothstep(0.86, 0.96, cos(a * 48.0));
				float border = 1.0 - smoothstep(0.005, 0.012, abs(radius - 0.96));
				float dashes = 1.0 - smoothstep(0.014, 0.020, abs(radius - 0.89));
				float inner = 1.0 - smoothstep(0.006, 0.012, abs(radius - 0.79));
				vec3 light = mix(p1.rgb, p2.rgb, smoothstep(-0.55, 0.6, q.x + 0.2 * q.y));
				vec3 field = mix(vec3(0.014,0.033,0.070), light * 0.34, 1.0 - smoothstep(0.30,0.93,radius));
				float arc = smoothstep(0.03,0.09,cos(a * p0.x)) * dashes;
				float accent = (1.0 - smoothstep(0.012, 0.019, abs(radius - 0.70))) * smoothstep(0.85,0.95,cos(a * p0.y));
				float lines = border * 0.6 + arc + 0.3 * inner + marks * smoothstep(0.94,0.96,radius) + accent;
				return field + light * lines * p0.z + color * 0.045;
			}";
		_shader = new MaterialShader3D(surface, shade, [
			new MaterialShaderParam3D("Pattern", VECTOR, [3.0, 4.0, 0.9]),
			new MaterialShaderParam3D("Coral", COLOR, linearColor(0xff7a4d)),
			new MaterialShaderParam3D("Teal", COLOR, linearColor(0x35c7d6)),
			new MaterialShaderParam3D("Phase", SCALAR, [0.12])
		]);
		return _shader;
	}

	public static function applyCustom(material:Material3D, phase:Float):Void {
		material.shader = shader();
		material.setShaderVector(0, 3.0, 4.0, 0.9);
		material.setShaderColor(1, 0xff7a4d, 1.0);
		material.setShaderColor(2, 0x35c7d6, 1.0);
		material.setShaderScalar(3, clampPositive(phase, 0, 1));
	}

	/** RGBA8 Lightmap：RGB 为 sRGB 编码的烘焙辐照度，A 为覆盖权重；世界 XZ 与 UV1 直接对齐。 */
	public static function lightmapTexture():Texture3D {
		if (_lightmap != null) return _lightmap;
		var size:Int = 256;
		var data:Bytes = Bytes.alloc(size * size * 4);
		var offset:Int = 0;
		for (row in 0...size) {
			var v:Float = (row + 0.5) / size;
			var z:Float = (v - 0.5) * FLOOR_HEIGHT;
			for (col in 0...size) {
				var u:Float = (col + 0.5) / size;
				var x:Float = (u - 0.5) * FLOOR_WIDTH;
				// 基底冷色环境 + 暖/青两处柔和光池。
				var r:Float = 0.025 + 0.04 * (0.5 - z / FLOOR_HEIGHT);
				var g:Float = 0.052 + 0.032 * (0.5 - z / FLOOR_HEIGHT);
				var b:Float = 0.12 + 0.05 * (0.5 + x / FLOOR_WIDTH);
				var warm:Float = Math.exp(-((x + 2.4) * (x + 2.4) + (z - 1.5) * (z - 1.5)) / 3.8);
				var cool:Float = Math.exp(-((x - 2.2) * (x - 2.2) + (z + 1.3) * (z + 1.3)) / 4.2);
				r += warm * 0.72 + cool * 0.03;
				g += warm * 0.34 + cool * 0.46;
				b += warm * 0.17 + cool * 0.55;
				// 接触阴影：主体与两侧装饰球；同时写入平台顶面使其与地面连续。
				var radius:Float = Math.sqrt(x*x + z*z);
				var contact:Float = 0.22 + 0.78 * smoothstep(1.43, 2.04, radius);
				// 光图上的同心细线让第二套 UV 的对齐与光照强度更容易辨认。
				var halo:Float = 1.0 - smoothstep(0.012, 0.056, Math.abs(radius - 1.80));
				r += halo*0.08; g += halo*0.35; b += halo*0.42;
				var lx:Float = x - CONTACT_LEFT_X, lz:Float = z - CONTACT_LEFT_Z;
				var rx:Float = x - CONTACT_RIGHT_X, rz:Float = z - CONTACT_RIGHT_Z;
				contact *= 1.0 - 0.99 * Math.exp(-(lx * lx + lz * lz) / 0.16);
				contact *= 1.0 - 0.99 * Math.exp(-(rx * rx + rz * rz) / 0.16);
				r *= contact; g *= contact; b *= contact;
				// 着色器按 sRGB 近似平方解码，因此写入 sqrt(线性值)。
				data.set(offset++, encodeSrgb(r));
				data.set(offset++, encodeSrgb(g));
				data.set(offset++, encodeSrgb(b));
				data.set(offset++, 255);
			}
		}
		_lightmap = new Texture3D(size, size, data, 33071, 33071, true, 9987);
		return _lightmap;
	}

	public static inline function atlasU(x:Float):Float return 0.5 + x / FLOOR_WIDTH;
	public static inline function atlasV(z:Float):Float return 0.5 + z / FLOOR_HEIGHT;

	/** 地面：UV0 使用重复坐标，UV1 为对齐世界接触阴影的第二套坐标，顶点色线性渐变。 */
	public static function floorGeometry(width:Float = FLOOR_WIDTH, height:Float = FLOOR_HEIGHT):Geometry3D {
		var x:Float = width * 0.5, y:Float = height * 0.5;
		var positions:Array<Float> = [-x, -y, 0, x, -y, 0, x, y, 0, -x, y, 0];
		var uvs:Array<Float> = [];
		var uvs1:Array<Float> = [];
		var colors:Array<Float> = [];
		var normals:Array<Float> = [];
		var vertices:Array<Float> = [];
		for (i in 0...4) {
			var px:Float = positions[i * 3], py:Float = positions[i * 3 + 1];
			var wz:Float = -py;
			vertices.push(px); vertices.push(py); vertices.push(0); vertices.push(0.5);
			normals.push(0); normals.push(0); normals.push(1);
			uvs.push(px / 3.0 + 0.5); uvs.push(wz / 3.0 + 0.5);
			uvs1.push(atlasU(px)); uvs1.push(atlasV(wz));
			pushGradient(colors, px, wz, 0.68);
		}
		return new Geometry3D(vertices, uvs, null, normals, [0, 1, 2, 0, 2, 3], null, colors, uvs1);
	}

	/** 展台的倒角、灯带和台面共用一个索引网格。每圈的明暗由顶点色表达。 */
	public static function platformGeometry(radius:Float = 1.52, height:Float = 0.22, segments:Int = 80):Geometry3D {
		var vertices:Array<Float> = [], normals:Array<Float> = [], uvs:Array<Float> = [], uvs1:Array<Float> = [], colors:Array<Float> = [];
		var indices:Array<Int> = [];
		var radii:Array<Float> = [0.0, 0.80, 0.81, 0.84, 0.85, 0.955, 0.987, 1, 1, 1, 1, 1, 1, 0.965];
		var heights:Array<Float> = [1, 1, 1, 1, 1, 1, 0.93, 0.80, 0.68, 0.60, 0.44, 0.36, 0.17, 0];
		var tint:Array<Float> = [0.22, 0.30, 1, 1, 0.09, 0.095, 0.19, 0.08, 0.05, 1, 1, 0.04, 0.04, 0.015];
		for (j in 0...radii.length) {
			var vertical:Float = j < 6 ? 1.0 : j == 6 ? 0.7071 : j == 13 ? -0.7071 : 0.0;
			var radial:Float = Math.sqrt(Math.max(0,1 - vertical*vertical));
			for (i in 0...segments) {
				var angle:Float = i * 2 * Math.PI / segments;
				var nx:Float = Math.cos(angle), nz:Float = Math.sin(angle);
				var x:Float = nx * radii[j] * radius, z:Float = nz * radii[j] * radius;
				vertices.push(x); vertices.push(height * heights[j]); vertices.push(z); vertices.push(1);
				normals.push(nx*radial); normals.push(vertical); normals.push(nz*radial);
				uvs.push(0.5 + x/(2*radius)); uvs.push(0.5 + z/(2*radius));
				uvs1.push(atlasU(x)); uvs1.push(atlasV(z));
				pushGradient(colors, x * 2, z, tint[j]);
				if (j > 0) {
					var a:Int = (j-1)*segments + i, b:Int = (j-1)*segments + (i+1)%segments;
					if (j > 1) { indices.push(a); indices.push(b); indices.push(a+segments); }
					indices.push(b); indices.push(b+segments); indices.push(a+segments);
				}
			}
		}
		return new Geometry3D(vertices, uvs, null, normals, indices, null, colors, uvs1);
	}

	/** 圆形背板，UV0 以圆心为中心用于自定义环形图案；顶点色作为关闭自定义时的备选色。 */
	public static function discGeometry(radius:Float = 1.62, segments:Int = 64):Geometry3D {
		var vertices:Array<Float> = [0, 0, 0, 0.55];
		var normals:Array<Float> = [0, 0, 1];
		var uvs:Array<Float> = [0.5, 0.5];
		var uvs1:Array<Float> = [0.5, 0.5];
		var colors:Array<Float> = [];
		var indices:Array<Int> = [];
		pushDiscColor(colors, 0, 0, radius);
		for (i in 0...segments + 1) {
			var a:Float = 2 * Math.PI * i / segments;
			var x:Float = Math.cos(a) * radius, y:Float = Math.sin(a) * radius;
			vertices.push(x); vertices.push(y); vertices.push(0); vertices.push(0.5);
			normals.push(0); normals.push(0); normals.push(1);
			uvs.push(0.5 + x / (2 * radius)); uvs.push(0.5 + y / (2 * radius));
			uvs1.push(0.5 + x / (4 * radius)); uvs1.push(0.5 + y / (4 * radius));
			pushDiscColor(colors, x, y, radius);
			if (i < segments) {
				indices.push(0); indices.push(i + 1); indices.push(i + 2);
			}
		}
		return new Geometry3D(vertices, uvs, null, normals, indices, null, colors, uvs1);
	}

	/** 带线性顶点色和第二套 UV 的平滑球，用于两侧暖橙/青蓝装饰与描边。 */
	public static function coloredSphere(radius:Float, centerX:Float, centerZ:Float):Geometry3D {
		var base:Geometry3D = SampleIBL.uvSphere(radius, 48, 28);
		var colors:Array<Float> = [];
		var uvs1:Array<Float> = [];
		var data:Array<Float> = base.getVertexData();
		for (i in 0...base.vertexCount) {
			var x:Float = data[i * 4], y:Float = data[i * 4 + 1], z:Float = data[i * 4 + 2];
			pushGradient(colors, x, z, 0.82 + 0.18 * Math.max(0, y / radius));
			uvs1.push(atlasU(centerX + x * 0.8));
			uvs1.push(atlasV(centerZ + z * 0.8));
		}
		var indices:Array<Int> = null;
		if (base.indexed) {
			indices = [];
			for (i in 0...base.elementCount) indices.push(base.indexAt(i));
		}
		return new Geometry3D(data.copy(), base.uvs, null, base.normals(), indices, null, colors, uvs1);
	}

	private static function pushGradient(out:Array<Float>, x:Float, z:Float, gain:Float):Void {
		// 珊瑚暖橙到青蓝的线性顶点色；两端均降低过曝，中心保留较亮过渡。
		var t:Float = clampPositive(0.5 + (x * 0.9 - z * 0.55) / 4.8, 0.0, 1.0);
		var coral:Array<Float> = _warm;
		var teal:Array<Float> = _cool;
		for (i in 0...3) out.push((coral[i] * (1.0 - t) + teal[i] * t) * gain);
		out.push(1.0);
	}

	private static function pushDiscColor(out:Array<Float>, x:Float, y:Float, radius:Float):Void {
		var r:Float = clampPositive(Math.sqrt(x * x + y * y) / radius, 0.0, 1.0);
		var coral:Array<Float> = _warm;
		var teal:Array<Float> = _cool;
		for (i in 0...3) out.push((coral[i] * (1.0 - r) + teal[i] * r) * (0.72 + 0.28 * r));
		out.push(1.0);
	}

	private static function linearColor(hex:Int):Array<Float> {
		return [
			srgbToLinear(((hex >> 16) & 255) / 255.0),
			srgbToLinear(((hex >> 8) & 255) / 255.0),
			srgbToLinear((hex & 255) / 255.0)
		];
	}

	private static inline function srgbToLinear(value:Float):Float {
		return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
	}

	private static inline function clampPositive(value:Float, min:Float, max:Float):Float {
		if (!Math.isFinite(value)) return min;
		return value < min ? min : value > max ? max : value;
	}

	private static inline function smoothstep(a:Float, b:Float, value:Float):Float {
		var x:Float = Math.max(0, Math.min(1, (value - a) / (b - a)));
		return x * x * (3 - 2 * x);
	}

	private static function encodeSrgb(linear:Float):Int {
		// 着色器用 c*c 近似 sRGB 解码，因此这里写入 sqrt(linear)。
		var value:Float = Math.sqrt(clampPositive(linear, 0.0, 1.0)) * 255.0;
		var i:Int = Std.int(value + 0.5);
		return i < 0 ? 0 : i > 255 ? 255 : i;
	}
}
