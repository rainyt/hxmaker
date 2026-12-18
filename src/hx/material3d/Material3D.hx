package hx.material3d;

/** 可在网格之间共享的基础材质。关闭顶点亮度时使用纯色。 */
class Material3D {
	public var color:Int;
	public var alpha(default, set):Float = 1;
	public var vertexLighting:Bool;
	public var texture:Texture3D;
	public var blendTextureAlpha:Bool = false;
	public var alphaCutoff:Float = -1;
	public var maskFactor:Float = 1;

	public function new(color:Int = 0xffffff, alpha:Float = 1, vertexLighting:Bool = true) {
		this.color = color;
		this.alpha = alpha;
		this.vertexLighting = vertexLighting;
	}

	private function set_alpha(value:Float):Float {
		if (!(value >= 0 && value <= 1)) throw "三维材质透明度必须在 0 到 1 之间";
		return alpha = value;
	}

	public inline function clone():Material3D {
		var copy:Material3D = new Material3D(color, alpha, vertexLighting);
		copy.texture = texture;
		copy.blendTextureAlpha = blendTextureAlpha;
		copy.alphaCutoff = alphaCutoff;
		copy.maskFactor = maskFactor;
		return copy;
	}
}
