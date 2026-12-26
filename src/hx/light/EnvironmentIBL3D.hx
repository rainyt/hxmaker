package hx.light;

import haxe.Timer;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import haxe.io.Bytes;
import haxe.io.Float32Array;
import hx.material3d.CubeTexture3D;
import hx.material3d.Texture3D;

/**
 * 与 GL 无关、可跨场景共享的环境 IBL 预滤资源。
 * 输入为现有 CubeTexture3D RGBA8，显式调用 bake() 才执行 CPU 预滤；
 * 输出一张 2D 图集：第 0 带为余弦加权漫射辐照度，第 1..4 带为确定性的 GGX 镜面预滤。
 * 漫射每像素 1 次纹理读取，镜面在相邻粗糙度带间插值共 2 次读取，共用单个纹理槽。
 */
class EnvironmentIBL3D {
	public static inline var BANDS:Int = 5;
	public static inline var IRRADIANCE_BAND:Int = 0;
	public static inline var SPECULAR_BANDS:Int = 4;
	public static inline var MIN_SIZE:Int = 32;
	public static inline var MAX_SIZE:Int = 256;
	public static inline var MIN_SAMPLES:Int = 4;
	public static inline var MAX_SAMPLES:Int = 32;
	/** 四档预滤粗糙度，与着色器的线性带索引一致。 */
	public static var roughnessLevels:Array<Float> = [0.04, 0.36, 0.68, 1.0];
	private static var _shared:ObjectMap<CubeTexture3D, StringMap<EnvironmentIBL3D>> = new ObjectMap();

	public var source(default, null):CubeTexture3D;
	/** 图集线性颜色按 radianceScale 归一化存储，着色器采样后乘回该值。 */
	public var atlas(default, null):Texture3D;
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var bandHeight(default, null):Int;
	/** 预滤精度参数，控制六面源的分区密度。 */
	public var samples(default, null):Int;
	public var radianceScale(default, null):Float = 1;
	/** CPU 图集 RGBA8 字节数；GPU 上传后同时计入 TextureCache3D 的纹理驻留。 */
	public var atlasBytes(default, null):Float = 0;
	public var bakeMs(default, null):Float = 0;
	public var bakeCount(default, null):Int = 0;
	/** 单像素纹理读取预算（实际启用 IBL 且对应强度大于 0 时生效）。 */
	public var diffuseReads(default, null):Int = 1;
	public var specularReads(default, null):Int = 2;
	public var version(default, null):Int = 0;

	private static var _linear:Array<Float>;
	private var _rgb:Float32Array = new Float32Array(3);
	private var _cubeSize:Int = 0;
	private var _dirX:Float = 0;
	private var _dirY:Float = 0;
	private var _dirZ:Float = 0;
	private var _sharedKey:String;

	public function new(source:CubeTexture3D, size:Int = 128, samples:Int = 24) {
		if (source == null) throw "环境 IBL 缺少输入六面贴图";
		this.source = source;
		this.size = clampSize(size);
		this.samples = clampSamples(samples);
		width = this.size;
		bandHeight = width >> 1;
		height = bandHeight * BANDS;
		atlasBytes = width * 4.0 * height;
	}

	public var size(default, null):Int;

	private static function clampSize(value:Int):Int {
		if (value < MIN_SIZE) return MIN_SIZE;
		if (value > MAX_SIZE) return MAX_SIZE;
		return value;
	}

	private static function clampSamples(value:Int):Int {
		if (value < MIN_SAMPLES) return MIN_SAMPLES;
		if (value > MAX_SAMPLES) return MAX_SAMPLES;
		return value;
	}

	/** 同一六面源、尺寸与精度共享图集。refresh 为真时原地更新已有共享图集。 */
	public static function shared(source:CubeTexture3D, size:Int = 128, samples:Int = 24, refresh:Bool = false):EnvironmentIBL3D {
		if (source == null) throw "环境 IBL 缺少输入六面贴图";
		size = clampSize(size);
		samples = clampSamples(samples);
		var entries:StringMap<EnvironmentIBL3D> = _shared.get(source);
		if (entries == null) {
			entries = new StringMap();
			_shared.set(source, entries);
		}
		var key:String = size + "x" + samples;
		var value:EnvironmentIBL3D = entries.get(key);
		if (value == null || value.atlas == null) {
			value = new EnvironmentIBL3D(source, size, samples);
			value.bake();
			entries.set(key, value);
			value._sharedKey = key;
		} else if (refresh) value.bake();
		return value;
	}

	/** 移除共享缓存条目；已有引用继续持有 CPU 图集，GPU 纹理由 TextureCache3D 按帧回收。 */
	public static function releaseShared(source:CubeTexture3D = null):Void {
		if (source == null) {
			_shared = new ObjectMap();
			return;
		}
		_shared.remove(source);
	}

	/** 更换六面输入并立即显式重建图集。 */
	public function update(cube:CubeTexture3D, newSize:Int = -1, newSamples:Int = -1):Void {
		if (cube == null) throw "环境 IBL 缺少输入六面贴图";
		detachShared();
		source = cube;
		if (newSize > 0) {
			size = clampSize(newSize);
			width = size;
			bandHeight = width >> 1;
			height = bandHeight * BANDS;
			atlasBytes = width * 4.0 * height;
		}
		if (newSamples > 0) samples = clampSamples(newSamples);
		bake();
	}

	/** 修改或释放共享实例时摘除旧键，避免下一次按原资源取得已替换的图集。 */
	private function detachShared():Void {
		if (_sharedKey == null) return;
		var entries:StringMap<EnvironmentIBL3D> = _shared.get(source);
		if (entries != null && entries.get(_sharedKey) == this) {
			entries.remove(_sharedKey);
			if (!entries.iterator().hasNext()) _shared.remove(source);
		}
		_sharedKey = null;
	}

	/** 只在显式调用时构建。高频镜面带直接采样，低频带先在较小的球面网格卷积。 */
	public function bake():Void {
		if (source == null) throw "环境 IBL 缺少输入六面贴图";
		var start:Float = Timer.stamp();
		if (_linear == null) _linear = [for (i in 0...256) srgbToLinear(i / 255.0)];
		_cubeSize = source.size;
		atlasBytes = width * 4.0 * height;
		var pixels:Bytes = Bytes.alloc(width * height * 4);
		var cells:Int = Std.int(Math.min(_cubeSize, 4 + (samples >> 1)));
		var kernel:Float32Array = buildKernel(cells);
		var diffuse:Float32Array = convolve(kernel, 24, 1);
		writeBand(pixels, IRRADIANCE_BAND, diffuse, 24);
		writeBand(pixels, 1, null, width);
		writeBand(pixels, 2, convolve(kernel, 64, roughnessLevels[1]), 64);
		writeBand(pixels, 3, convolve(kernel, 36, roughnessLevels[2]), 36);
		// 粗糙度为 1 时 GGX 分布为常数，归一化后的核与余弦漫射相同。
		pixels.blit(4 * bandHeight * width * 4, pixels, 0, bandHeight * width * 4);
		atlas = new Texture3D(width, height, pixels);
		bakeCount++;
		version++;
		bakeMs = (Timer.stamp() - start) * 1000;
	}

	public function dispose():Void {
		detachShared();
		atlas = null;
		source = null;
		atlasBytes = 0;
		version++;
	}

	private static inline function srgbToLinear(value:Float):Float {
		return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
	}

	/** 预先将六面图分区，并按立体角保存光源方向和线性辐亮度。内存需求与输入贴图大小无关。 */
	private function buildKernel(cells:Int):Float32Array {
		var result:Float32Array = new Float32Array(cells * cells * 6 * 7);
		var p:Int = 0;
		var n:Int = Std.int(Math.min(4, Math.ceil(_cubeSize / cells)));
		for (face in 0...6) {
			var bytes:Bytes = source.getFace(face).pixels;
			for (row in 0...cells) for (col in 0...cells) {
				var u:Float = (col + 0.5) * 2 / cells - 1;
				var v:Float = (row + 0.5) * 2 / cells - 1;
				var dx:Float, dy:Float, dz:Float;
				switch (face) {
					case 0: dx = 1; dy = -v; dz = -u;
					case 1: dx = -1; dy = -v; dz = u;
					case 2: dx = u; dy = 1; dz = v;
					case 3: dx = u; dy = -1; dz = -v;
					case 4: dx = u; dy = -v; dz = 1;
					default: dx = -u; dy = -v; dz = -1;
				}
				var inv:Float = 1 / Math.sqrt(1 + u*u + v*v);
				result[p++] = dx * inv;
				result[p++] = dy * inv;
				result[p++] = dz * inv;
				result[p++] = inv * inv * inv;
				// 每格最多取 4×4 个分层样本，避免大图首次预滤出现无界开销。
				var r:Float = 0, g:Float = 0, b:Float = 0;
				for (j in 0...n) for (i in 0...n) {
					var x:Int = Std.int((col + (i + 0.5) / n) * _cubeSize / cells);
					var y:Int = Std.int((row + (j + 0.5) / n) * _cubeSize / cells);
					var k:Int = (y * _cubeSize + x) * 4;
					r += _linear[bytes.get(k)];
					g += _linear[bytes.get(k + 1)];
					b += _linear[bytes.get(k + 2)];
				}
				result[p++] = r / (n*n);
				result[p++] = g / (n*n);
				result[p++] = b / (n*n);
			}
		}
		return result;
	}

	/** 取视向与法向重合，N·H 的平方为 (1+N·L)/2，GGX 核的常数在归一化时抵消。 */
	private function convolve(kernel:Float32Array, w:Int, roughness:Float):Float32Array {
		var h:Int = w >> 1;
		var data:Float32Array = new Float32Array(w * h * 3);
		var alpha:Float = roughness * roughness;
		var factor:Float = (alpha * alpha - 1) * 0.5;
		var p:Int = 0;
		for (y in 0...h) for (x in 0...w) {
			direction(x / (w - 1), y / (h - 1));
			var r:Float = 0, g:Float = 0, b:Float = 0, total:Float = 0;
			var i:Int = 0;
			while (i < kernel.length) {
				var nl:Float = _dirX * kernel[i] + _dirY * kernel[i+1] + _dirZ * kernel[i+2];
				if (nl > 0) {
					var d:Float = Math.max(0.0001, 1 + factor * (1 + nl));
					var weight:Float = kernel[i+3] * nl / (d*d);
					total += weight;
					r += kernel[i+4] * weight;
					g += kernel[i+5] * weight;
					b += kernel[i+6] * weight;
				}
				i += 7;
			}
			data[p++] = r / total;
			data[p++] = g / total;
			data[p++] = b / total;
		}
		return data;
	}

	/** 首末列同向，南北极各占一行。着色器只在各带首末纹素中心之间插值。 */
	private function writeBand(output:Bytes, band:Int, data:Float32Array, w:Int):Void {
		var p:Int = band * width * bandHeight * 4;
		var h:Int = w >> 1;
		for (y in 0...bandHeight) {
			var v:Float = y / (bandHeight - 1);
			for (x in 0...width) {
				var u:Float = x / (width - 1);
				if (data == null) {
					direction(u, v);
					sampleCube(_dirX, _dirY, _dirZ);
				} else {
					var sx:Float = u * (w-1), sy:Float = v * (h-1);
					var i:Int = Std.int(Math.min(w-2, Std.int(sx)));
					var j:Int = Std.int(Math.min(h-2, Std.int(sy)));
					var a:Int = (j*w + i) * 3;
					var b:Int = a + w*3;
					var fx:Float = sx - i, fy:Float = sy - j;
					for (k in 0...3) {
						var lo:Float = data[a+k] + (data[a+3+k]-data[a+k]) * fx;
						var hi:Float = data[b+k] + (data[b+3+k]-data[b+k]) * fx;
						_rgb[k] = lo + (hi-lo) * fy;
					}
				}
				for (k in 0...3) output.set(p++, Std.int(Math.min(255, _rgb[k] * 255 + 0.5)));
				output.set(p++, 255);
			}
		}
	}

	private function direction(u:Float, v:Float):Void {
		var phi:Float = ((u == 1 ? 0 : u) - 0.5) * 2 * Math.PI;
		var theta:Float = (0.5 - v) * Math.PI;
		var cosT:Float = v == 0 || v == 1 ? 0 : Math.cos(theta);
		_dirX = cosT * Math.sin(phi);
		_dirY = Math.sin(theta);
		_dirZ = cosT * Math.cos(phi);
	}

	/** 按 OpenGL/GLSL 立方体采样约定做双线性采样，结果写入 _r/_g/_b，避免热路径分配。 */
	private function sampleCube(dx:Float, dy:Float, dz:Float):Void {
		var ax:Float = Math.abs(dx), ay:Float = Math.abs(dy), az:Float = Math.abs(dz);
		var face:Int;
		var sc:Float, tc:Float, ma:Float;
		if (ax >= ay && ax >= az) {
			face = dx > 0 ? 0 : 1;
			sc = dx > 0 ? -dz : dz;
			tc = -dy;
			ma = ax;
		} else if (ay >= az) {
			face = dy > 0 ? 2 : 3;
			sc = dx;
			tc = dy > 0 ? dz : -dz;
			ma = ay;
		} else {
			face = dz > 0 ? 4 : 5;
			sc = dz > 0 ? dx : -dx;
			tc = -dy;
			ma = az;
		}
		if (!(ma > 1e-12)) ma = 1;
		var u:Float = (sc / ma + 1) * 0.5;
		var v:Float = (tc / ma + 1) * 0.5;
		if (u < 0) u = 0; else if (u > 1) u = 1;
		if (v < 0) v = 0; else if (v > 1) v = 1;
		var n:Int = _cubeSize;
		var px:Float = u * n - 0.5;
		var py:Float = v * n - 0.5;
		var x0:Int = Std.int(Math.floor(px));
		var y0:Int = Std.int(Math.floor(py));
		var fx:Float = px - x0;
		var fy:Float = py - y0;
		var x1:Int = x0 + 1;
		var y1:Int = y0 + 1;
		if (x0 < 0) x0 = 0; else if (x0 >= n) x0 = n - 1;
		if (x1 < 0) x1 = 0; else if (x1 >= n) x1 = n - 1;
		if (y0 < 0) y0 = 0; else if (y0 >= n) y0 = n - 1;
		if (y1 < 0) y1 = 0; else if (y1 >= n) y1 = n - 1;
		var pixels:Bytes = source.getFace(face).pixels;
		var i00:Int = (y0 * n + x0) * 4, i10:Int = (y0 * n + x1) * 4;
		var i01:Int = (y1 * n + x0) * 4, i11:Int = (y1 * n + x1) * 4;
		for (k in 0...3) {
			var lo:Float = _linear[pixels.get(i00+k)] * (1-fx) + _linear[pixels.get(i10+k)] * fx;
			var hi:Float = _linear[pixels.get(i01+k)] * (1-fx) + _linear[pixels.get(i11+k)] * fx;
			_rgb[k] = lo + (hi - lo) * fy;
		}
	}
}
