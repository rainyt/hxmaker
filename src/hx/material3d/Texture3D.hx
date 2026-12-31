package hx.material3d;

import haxe.io.Bytes;

typedef TextureRegion3D = {x:Int, y:Int, width:Int, height:Int};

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

	public var revision(default, null):Int = 0;
	private var _region:TextureRegion3D;

	/** 供渲染纹理子类初始化版本号。 */
	@:allow(hx.material3d.RenderTexture3D)
	private function setRevision(value:Int):Void {
		revision = value;
	}

	/** 供渲染纹理子类递增版本号。 */
	@:allow(hx.material3d.RenderTexture3D)
	private function bumpRevision():Void {
		revision++;
	}

	/** 调用方写完 CPU 像素后，通知渲染器上传这段区域。 */
	public function invalidateRegion(x:Int, y:Int, width:Int, height:Int):Void {
		if (pixels == null || x < 0 || y < 0 || width < 1 || height < 1
			|| width > this.width - x || height > this.height - y) throw "贴图更新区域无效";
		_region = {x:x, y:y, width:width, height:height};
		revision++;
	}

	/** 跳过多个版本的渲染设备需要重新上传整张图。 */
	public function regionSince(previous:Int):TextureRegion3D {
		return previous == revision - 1 ? _region : null;
	}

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
