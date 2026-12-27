package hx.material3d;

import haxe.io.Bytes;

/** 可跨实例共享的 RGBA8 纹理。像素从左上角排列，使用非预乘 Alpha。 */
class Texture3D {
	/** 普通纹理保留 CPU 像素，RenderTexture3D 由设备写入，此处为 null。 */
	public var pixels(default, null):Bytes;
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var wrapU(default, null):Int;
	public var wrapV(default, null):Int;
	public var linear(default, null):Bool;
	public var minFilter(default, null):Int;

	@:allow(hx.material3d.RenderTexture3D)
	private function setTargetSize(w:Int, h:Int):Void {
		width = w;
		height = h;
	}

	public function new(width:Int, height:Int, pixels:Bytes, wrapU:Int = 33071, wrapV:Int = 33071, linear:Bool = true, minFilter:Int = 9729) {
		if (width <= 0 || height <= 0 || (pixels == null ? !(this is RenderTexture3D) : width * 4.0 * height != pixels.length)) throw "三维贴图尺寸无效";
		this.width = width;
		this.height = height;
		this.pixels = pixels;
		this.wrapU = wrapU;
		this.wrapV = wrapV;
		this.linear = linear;
		this.minFilter = minFilter;
	}
}
